param(
  [switch]$SkipTests,   # skip EOS-Reimagined's own test suite
  [switch]$SkipEosr,    # reuse the last EOS-Reimagined build (handler-only changes)
  [string]$GbeFrom      # a steam_api64.dll you already have; see tools\fetch-gbe.ps1
)
# Builds everything the handler needs and stages it in build\stage, laid out like Nucleus' handlers folder:
#   build\stage\Dumpster Gang.js
#   build\stage\Dumpster Gang\   steam_api64.dll, EOSSDK-Win64-Shipping.dll, licenses, BUILD-INFO.txt
# Then use tools\deploy.ps1 (copy into Nucleus) or tools\package.ps1 (zip for publishing).
# Needs: Git, and Visual Studio 2022 (or Build Tools) with the "Desktop development with C++" workload.
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
$eosrSrc = "$repo\external\eos-reimagined"
$eosrBuild = "$repo\build\eosr"
$stage = "$repo\build\stage"
$name = "Dumpster Gang"

function Invoke-Checked { param([string]$exe) $a = $args; & $exe @a; if ($LASTEXITCODE -ne 0) { throw "$exe $($a -join ' ') failed ($LASTEXITCODE)" } }

function Find-CMake {
  $c = Get-Command cmake -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
  if (Test-Path $vswhere) {
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($vs) {
      $p = "$vs\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
      if (Test-Path $p) { return $p }
    }
  }
  throw "CMake / MSVC not found. Install Visual Studio 2022 with the 'Desktop development with C++' workload."
}

# --- EOS-Reimagined, from the submodule ---
if (-not (Test-Path "$eosrSrc\CMakeLists.txt")) { Invoke-Checked git -C $repo submodule update --init }
$eosrDll = "$eosrBuild\Release\EOSSDK-Win64-Shipping.dll"
if (-not $SkipEosr -or -not (Test-Path $eosrDll)) {
  $cmake = Find-CMake
  $ctest = Join-Path (Split-Path $cmake) "ctest.exe"
  # Static MSVC runtime: the DLL then needs no Visual C++ Redistributable on players' PCs.
  Invoke-Checked $cmake -S $eosrSrc -B $eosrBuild -A x64 -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded
  Invoke-Checked $cmake --build $eosrBuild --config Release --parallel
  if (-not $SkipTests) { Invoke-Checked $ctest --test-dir $eosrBuild -C Release --output-on-failure }
}

# --- gbe_fork, pinned prebuilt ---
$gbeDll = & "$PSScriptRoot\fetch-gbe.ps1" -From $GbeFrom

# --- Stage ---
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force "$stage\$name" | Out-Null
Copy-Item "$repo\handler\$name.js" "$stage\$name.js"
if (Test-Path "$repo\handler\$name") { Copy-Item "$repo\handler\$name\*" "$stage\$name\" -Recurse }  # extra static files, if any
Copy-Item $eosrDll "$stage\$name\EOSSDK-Win64-Shipping.dll"
Copy-Item $gbeDll "$stage\$name\steam_api64.dll"
Copy-Item "$eosrSrc\LICENSE" "$stage\$name\EOS-Reimagined-LICENSE.txt"
Copy-Item "$repo\third_party\gbe_fork\LICENSE" "$stage\$name\gbe_fork-LICENSE.txt"
Copy-Item "$repo\LICENSE" "$stage\$name\LICENSE.txt"

# git output for BUILD-INFO; never fatal (e.g. a fresh repo with no commits yet)
function Get-Git { $ErrorActionPreference = "Continue"; $o = & git @args 2>$null; if ($LASTEXITCODE -eq 0 -and $o) { "$o".Trim() } else { "(none)" } }
$dep = Get-Content "$repo\deps\gbe_fork.json" -Raw | ConvertFrom-Json
$sha = { param($p) (Get-FileHash $p -Algorithm SHA256).Hash.ToLowerInvariant() }
$eosrUrl = Get-Git -C $eosrSrc remote get-url origin
@(
  "Dumpster Gang Nucleus Co-op handler $((Get-Content "$repo\VERSION").Trim())"
  "Handler source: $(Get-Git -C $repo describe --always --dirty --abbrev=12)"
  "Built: $((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm')) UTC"
  ""
  "EOSSDK-Win64-Shipping.dll - EOS-Reimagined (GPL-3.0), built from source with MSVC"
  "  source: $eosrUrl"
  "  commit: $(Get-Git -C $eosrSrc rev-parse HEAD) ($(Get-Git -C $eosrSrc describe --tags --always --dirty))"
  "  sha256: $(& $sha "$stage\$name\EOSSDK-Win64-Shipping.dll")"
  ""
  "steam_api64.dll - gbe_fork (LGPL-3.0), prebuilt"
  "  source: https://github.com/Detanup01/gbe_fork $($dep.release), $($dep.dll_path)"
  "  sha256: $(& $sha "$stage\$name\steam_api64.dll")"
) | Set-Content "$stage\$name\BUILD-INFO.txt" -Encoding ascii

Write-Host "Staged in $stage"
Get-Content "$stage\$name\BUILD-INFO.txt"
