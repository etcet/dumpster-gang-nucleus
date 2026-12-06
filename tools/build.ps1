param(
  [switch]$HandlerOnly,     # reuse the last builds of both emulators (handler-only changes)
  [switch]$SkipEosr,        # reuse the last EOS-Reimagined build
  [switch]$SkipGbe,         # reuse the last gbe_fork build
  [switch]$RebuildGbeDeps,  # rebuild gbe_fork's third-party libraries even if they look current
  [switch]$SkipTests        # skip EOS-Reimagined's own test suite
)
# Builds both emulators from their submodules and stages everything in build\stage, laid out like Nucleus'
# handlers folder:
#   build\stage\Dumpster Gang.js
#   build\stage\Dumpster Gang\   steam_api64.dll, EOSSDK-Win64-Shipping.dll, licenses, BUILD-INFO.txt
# Then use tools\deploy.ps1 (copy into Nucleus) or tools\package.ps1 (zip for publishing).
# Needs: Git, and Visual Studio 2022 (or Build Tools) with the "Desktop development with C++" workload.
# The first gbe_fork build also compiles its third-party libraries (curl, protobuf, mbedtls, ...): slow once.
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
$eosrSrc = "$repo\external\eos-reimagined"
$eosrBuild = "$repo\build\eosr"
$gbeSrc = "$repo\external\gbe_fork"
# gbe_fork keeps its build tools and library sources as submodules (branches of its own repo). Only the
# Windows ones are needed.
$gbeParts = "third-party/common/win", "third-party/deps/win", "third-party/deps/common", "third-party/build/win"
$stage = "$repo\build\stage"
$name = "Dumpster Gang"
if ($HandlerOnly) { $SkipEosr = $true; $SkipGbe = $true }

# Runs a program and fails on a non-zero exit code. Its stderr output (warnings) is not an error by itself:
# Windows PowerShell would otherwise stop on it when the output is redirected.
function Invoke-Checked {
  param([string]$exe)
  $a = $args
  $ErrorActionPreference = "Continue"
  & $exe @a 2>&1 | ForEach-Object { "$_" }
  if ($LASTEXITCODE -ne 0) { throw "$exe $($a -join ' ') failed ($LASTEXITCODE)" }
}
# git output for BUILD-INFO and stamps; never fatal (e.g. a fresh repo with no commits yet)
function Get-Git { $ErrorActionPreference = "Continue"; $o = & git @args 2>$null; if ($LASTEXITCODE -eq 0 -and $o) { "$o".Trim() } else { "(none)" } }

function Find-VsTool([string]$relative) {
  $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
  if (Test-Path $vswhere) {
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($vs -and (Test-Path "$vs\$relative")) { return "$vs\$relative" }
  }
  throw "Visual Studio C++ tools not found. Install Visual Studio 2022 with the 'Desktop development with C++' workload."
}

# --- EOS-Reimagined ---
$eosrDll = "$eosrBuild\Release\EOSSDK-Win64-Shipping.dll"
if (-not $SkipEosr -or -not (Test-Path $eosrDll)) {
  if (-not (Test-Path "$eosrSrc\CMakeLists.txt")) { Invoke-Checked git -C $repo submodule update --init external/eos-reimagined }
  $cmake = Find-VsTool "Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
  $ctest = Join-Path (Split-Path $cmake) "ctest.exe"
  # Static MSVC runtime: the DLL then needs no Visual C++ Redistributable on players' PCs.
  Invoke-Checked $cmake -S $eosrSrc -B $eosrBuild -A x64 -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded
  Invoke-Checked $cmake --build $eosrBuild --config Release --parallel
  if (-not $SkipTests) { Invoke-Checked $ctest --test-dir $eosrBuild -C Release --output-on-failure }
}

# --- gbe_fork ---
$gbeDll = "$gbeSrc\build\win\vs2022\release\regular\x64\steam_api64.dll"
if (-not $SkipGbe -or -not (Test-Path $gbeDll)) {
  # gbe_fork's scripts and patches expect LF line endings (its CI turns autocrlf off), so check out without
  # conversion and keep it off in these repos.
  if (-not (Test-Path "$gbeSrc\premake5.lua")) { Invoke-Checked git -C $repo -c core.autocrlf=false submodule update --init external/gbe_fork }
  Invoke-Checked git -C $gbeSrc config core.autocrlf false
  foreach ($p in $gbeParts) {
    if (-not (Test-Path "$gbeSrc\$p\.git")) { Invoke-Checked git -C $gbeSrc -c core.autocrlf=false submodule update --init -- $p }
    Invoke-Checked git -C "$gbeSrc\$p" config core.autocrlf false
  }
  if ([IO.File]::ReadAllText("$gbeSrc\premake5.lua").Contains("`r`n")) {
    throw ("external\gbe_fork has CRLF line endings. Fix with: git -C external/gbe_fork rm -rq --cached . ; " +
      "git -C external/gbe_fork reset -q --hard (and the same in each of its third-party folders)")
  }

  $premake = "$gbeSrc\third-party\common\win\premake\premake5.exe"
  $jobs = [Environment]::ProcessorCount
  Push-Location $gbeSrc
  try {
    # Third-party libraries: rebuilt only when their pinned sources change.
    $stampFile = "$repo\build\gbe-deps.stamp"
    $stamp = ($gbeParts | ForEach-Object { "$_ " + (Get-Git -C "$gbeSrc\$_" rev-parse HEAD) }) -join "`n"
    $haveDeps = (Test-Path "$gbeSrc\build\deps\win\vs2022") -and (Test-Path $stampFile) -and ((Get-Content $stampFile -Raw).Trim() -eq $stamp)
    if ($RebuildGbeDeps -or -not $haveDeps) {
      $env:CMAKE_GENERATOR = "Visual Studio 17 2022"
      Invoke-Checked $premake --file=premake5-deps.lua --64-build --all-ext --all-build "--j=$jobs" --clean --os=windows vs2022
      New-Item -ItemType Directory -Force (Split-Path $stampFile) | Out-Null
      Set-Content $stampFile $stamp -Encoding ascii
    }
    # The emulator itself. Same options as gbe_fork's release CI, minus --winsign (a throwaway fake certificate).
    $rev = Get-Git -C $gbeSrc rev-parse HEAD
    Invoke-Checked $premake --file=premake5.lua --genproto "--emubuild=$rev" --dosstub --winrsrc --os=windows vs2022
    $msbuild = Find-VsTool "MSBuild\Current\Bin\MSBuild.exe"
    Invoke-Checked $msbuild "$gbeSrc\build\project\vs2022\win\gbe.sln" /nologo /verbosity:minimal /m "-p:CL_MPCount=$jobs" `
      /target:api_regular /p:Configuration=release /p:Platform=x64
  }
  finally { Pop-Location }
  if (-not (Test-Path $gbeDll)) { throw "gbe_fork build finished but $gbeDll is missing" }
}

# --- Stage ---
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force "$stage\$name" | Out-Null
Copy-Item "$repo\handler\$name.js" "$stage\$name.js"
if (Test-Path "$repo\handler\$name") { Copy-Item "$repo\handler\$name\*" "$stage\$name\" -Recurse }  # extra static files, if any
Copy-Item $eosrDll "$stage\$name\EOSSDK-Win64-Shipping.dll"
Copy-Item $gbeDll "$stage\$name\steam_api64.dll"
Copy-Item "$repo\LICENSE" "$stage\$name\LICENSE.txt"
Copy-Item "$eosrSrc\LICENSE" "$stage\$name\EOS-Reimagined-LICENSE.txt"
Copy-Item "$gbeSrc\LICENSE" "$stage\$name\gbe_fork-LICENSE.txt"
# gbe_fork links curl, mbedtls, protobuf, zlib and others statically; CREDITS.md carries their licenses.
Copy-Item "$gbeSrc\CREDITS.md" "$stage\$name\gbe_fork-CREDITS.md"

$sha = { param($p) (Get-FileHash $p -Algorithm SHA256).Hash.ToLowerInvariant() }
@(
  "Dumpster Gang Nucleus Co-op handler $((Get-Content "$repo\VERSION").Trim())"
  "Handler source: $(Get-Git -C $repo describe --always --dirty --abbrev=12)"
  "Built: $((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm')) UTC"
  ""
  "EOSSDK-Win64-Shipping.dll - EOS-Reimagined (GPL-3.0), built from source with MSVC"
  "  source: $(Get-Git -C $eosrSrc remote get-url origin)"
  "  commit: $(Get-Git -C $eosrSrc rev-parse HEAD) ($(Get-Git -C $eosrSrc describe --tags --always --dirty))"
  "  sha256: $(& $sha "$stage\$name\EOSSDK-Win64-Shipping.dll")"
  ""
  "steam_api64.dll - gbe_fork (LGPL-3.0), built from source with MSVC (api_regular, release, x64)"
  "  source: $(Get-Git -C $gbeSrc remote get-url origin)"
  "  commit: $(Get-Git -C $gbeSrc rev-parse HEAD) ($(Get-Git -C $gbeSrc describe --tags --always --dirty))"
  "  sha256: $(& $sha "$stage\$name\steam_api64.dll")"
) | Set-Content "$stage\$name\BUILD-INFO.txt" -Encoding ascii

Write-Host "Staged in $stage"
Get-Content "$stage\$name\BUILD-INFO.txt"
