# Zips the staged handler (tools\build.ps1) for publishing: dist\DumpsterGang-Nucleus-<version>.zip, holding
# "Dumpster Gang.js" and the "Dumpster Gang" folder, ready to extract into Nucleus' handlers folder.
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
$stage = "$repo\build\stage"
$name = "Dumpster Gang"
if (-not (Test-Path "$stage\$name.js")) { throw "Nothing staged. Run tools\build.ps1 first." }
$info = Get-Content "$stage\$name\BUILD-INFO.txt" -Raw
if ($info -match "-dirty") { Write-Warning "Built from uncommitted changes: commit, then rebuild before publishing." }

$version = (Get-Content "$repo\VERSION").Trim()
$dist = "$repo\dist"
New-Item -ItemType Directory -Force $dist | Out-Null
$zip = "$dist\DumpsterGang-Nucleus-$version.zip"
if (Test-Path $zip) { Remove-Item $zip }
$items = @(Get-Item "$stage\$name.js") + @(Get-Item "$stage\$name")
Get-ChildItem "$stage\$name" -Filter *.log | Remove-Item   # logs from local test runs
Compress-Archive -Path $items.FullName -DestinationPath $zip
Write-Host "Packaged $zip"
Write-Host ("SHA-256 " + (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant())
