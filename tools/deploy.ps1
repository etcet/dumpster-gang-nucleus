param([string]$NucleusDir = "D:\nucleus")
# Copies the staged handler (tools\build.ps1) into Nucleus' handlers folder.
# The handler folder is mirrored: files not in the build are removed, except the handler's *.log files.
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
$stage = "$repo\build\stage"
$name = "Dumpster Gang"
if (-not (Test-Path "$stage\$name.js")) { throw "Nothing staged. Run tools\build.ps1 first." }
$handlers = "$NucleusDir\handlers"
if (-not (Test-Path $handlers)) { throw "Nucleus handlers folder not found: $handlers" }

Copy-Item "$stage\$name.js" "$handlers\$name.js" -Force
robocopy "$stage\$name" "$handlers\$name" /MIR /XF *.log /NJH /NJS /NDL /NP | Out-Host
if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE)" }   # 0-7 mean success
Write-Host "Deployed to $handlers. Nucleus picks up the new handler file the next time it starts a game."
exit 0
