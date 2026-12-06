param(
  [string]$From   # a steam_api64.dll you already have (or the release .7z); used if its SHA-256 matches the pin
)
# Provides the pinned gbe_fork steam_api64.dll (deps/gbe_fork.json) and prints its path. The verified DLL is
# cached in build\cache\gbe_fork-<release>\, so this normally runs once per clone.
#
# Microsoft Defender usually quarantines gbe_fork's release archive (it bundles helper tools it flags), so the
# download often fails. Then download the archive in a browser, extract release/regular/x64/steam_api64.dll,
# and pass it with -From (or to tools\build.ps1 -GbeFrom). Only a DLL matching the pinned SHA-256 is accepted.
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
$dep = Get-Content "$repo\deps\gbe_fork.json" -Raw | ConvertFrom-Json
$cache = "$repo\build\cache"
$outDir = "$cache\gbe_fork-$($dep.release)"
$dll = "$outDir\steam_api64.dll"
New-Item -ItemType Directory -Force $outDir | Out-Null

function Get-Sha256($path) { (Get-FileHash $path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Test-Dll($path) { (Test-Path $path) -and (Get-Sha256 $path) -eq $dep.dll_sha256 }
function Expand-Dll($archive) {
  $got = Get-Sha256 $archive
  if ($got -ne $dep.sha256) { throw "gbe_fork archive hash mismatch: got $got, expected $($dep.sha256)" }
  $tmp = "$cache\gbe-extract"
  if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
  New-Item -ItemType Directory -Force $tmp | Out-Null
  tar -xf $archive -C $tmp $dep.dll_path   # Windows' tar (libarchive) reads .7z
  if ($LASTEXITCODE -ne 0) { throw "could not extract $($dep.dll_path) from $archive" }
  Copy-Item (Join-Path $tmp ($dep.dll_path -replace '/', '\')) $dll -Force
  Remove-Item $tmp -Recurse -Force
}

if (Test-Dll $dll) { return $dll }

if ($From) {
  if (-not (Test-Path $From)) { throw "-From file not found: $From" }
  if ($From -like "*.7z") { Expand-Dll $From } else { Copy-Item $From $dll -Force }
} else {
  $archive = Join-Path $cache (Split-Path $dep.url -Leaf)
  Write-Host "Downloading $($dep.url)"
  $ProgressPreference = "SilentlyContinue"
  Invoke-WebRequest $dep.url -OutFile $archive -UseBasicParsing
  try { Expand-Dll $archive }
  catch {
    if ($_.Exception.Message -match "virus|potentially unwanted" -or -not (Test-Path $archive)) {
      throw ("Microsoft Defender blocked the gbe_fork archive. Get release/regular/x64/steam_api64.dll from " +
        "$($dep.url) another way and run again with -From <path to steam_api64.dll>. Only the pinned SHA-256 is accepted.")
    }
    throw
  }
  finally { if (Test-Path $archive) { Remove-Item $archive -Force } }
}

if (-not (Test-Dll $dll)) {
  $got = if (Test-Path $dll) { Get-Sha256 $dll } else { "(missing)" }
  if (Test-Path $dll) { Remove-Item $dll -Force }
  throw "steam_api64.dll hash mismatch: got $got, expected $($dep.dll_sha256) (deps/gbe_fork.json)"
}
return $dll
