param(
  [ValidateSet("links", "missing", "junction", "plain")][string]$Scenario = "missing",
  [string]$ButtonPrompts = "",            # value for the "Button prompts" option; empty = no choice made
  [string[]]$Probe,                       # Jint expressions to evaluate instead of running the handler
  [string]$GameRoot = "C:\Program Files (x86)\Steam\steamapps\common\Dumpster Gang",
  [string]$NucleusDir = "D:\nucleus",
  [switch]$Keep                           # keep the fake instance afterwards for inspection
)
# Runs the staged handler's Game.Play() (build\stage, from tools\build.ps1) in Nucleus' script engine against a
# fake instance folder in %TEMP%, then checks what it produced. Scenarios for the instance's
# RaccoonGame\Content\Paks folder before the run:
#   missing  - no Paks folder (the handler must create the junction)
#   junction - already a working junction (must be left alone)
#   plain    - size-0 plain files, not links (must be left alone: never delete real files)
#   links    - real file symlinks like Nucleus makes; needs symlink rights (admin or Developer Mode)
# The handler's logs (handler-player1.log, junction-player1.log) land in build\stage\Dumpster Gang.
$ErrorActionPreference = "Stop"
$dev = $PSScriptRoot
$repo = Split-Path $dev
$handler = "$repo\build\stage\Dumpster Gang.js"
if (-not (Test-Path $handler)) { throw "Nothing staged. Run tools\build.ps1 first (or tools\build.ps1 -SkipEosr)." }
$hostExe = "$dev\bin\JintHost.exe"
if (-not (Test-Path $hostExe)) { & "$dev\build.ps1" -NucleusDir $NucleusDir | Out-Null }
$env:NUCLEUS_DIR = $NucleusDir

$work = Join-Path $env:TEMP "dg-handler-test"
$inst = "$work\Instance0"
$pk = "$inst\RaccoonGame\Content\Paks"
$realPaks = "$GameRoot\RaccoonGame\Content\Paks"

function Remove-TestInstance {
  # Remove a Paks junction WITHOUT following it, before deleting anything recursively.
  if (Test-Path $pk) { $pi = Get-Item $pk -Force; if ($pi.LinkType -eq "Junction") { [IO.Directory]::Delete($pi.FullName, $false) } }
  if (Test-Path $work) { Remove-Item $work -Recurse -Force -Confirm:$false }
}

Remove-TestInstance
$sd = "$inst\Engine\Binaries\ThirdParty\Steamworks\Steamv164\Win64"
New-Item -ItemType Directory -Force "$inst\RaccoonGame\Binaries\Win64", "$inst\RaccoonGame\Content", $sd,
  "$inst\Engine\Binaries\Win64", "$work\env" | Out-Null
[IO.File]::WriteAllBytes("$sd\steam_api64.dll", [byte[]]@())
[IO.File]::WriteAllBytes("$inst\Engine\Binaries\Win64\EOSSDK-Win64-Shipping.dll", [byte[]]@())
switch ($Scenario) {
  "plain"    { New-Item -ItemType Directory -Force $pk | Out-Null
               Get-ChildItem $realPaks -File | ForEach-Object { [IO.File]::WriteAllBytes("$pk\$($_.Name)", [byte[]]@()) } }
  "links"    { New-Item -ItemType Directory -Force $pk | Out-Null
               Get-ChildItem $realPaks -File | ForEach-Object { New-Item -ItemType SymbolicLink -Path "$pk\$($_.Name)" -Target $_.FullName | Out-Null } }
  "junction" { cmd /c mklink /J "$pk" "$realPaks" | Out-Null }
  "missing"  { }
}
"== scenario: $Scenario  | button prompts option: '$ButtonPrompts'"

$env:DG_OPTION_PROMPTS = $ButtonPrompts
& $hostExe $handler $inst "$work\env\" "$GameRoot\RaccoonGame\Binaries\Win64" @($Probe | Where-Object { $_ })
$code = $LASTEXITCODE
$env:DG_OPTION_PROMPTS = $null

if (-not $Probe) {
  "== results"
  $p = Get-Item $pk -Force -ErrorAction SilentlyContinue
  "Paks: " + $(if ($p) { "$($p.LinkType) " } else { "missing " }) +
    "| files with real size: " + @(Get-ChildItem $pk -ErrorAction SilentlyContinue | Where-Object { $_.Length -gt 0 }).Count
  "steam_api64.dll: " + (Get-Item "$sd\steam_api64.dll").Length + " bytes"
  "EOSSDK-Win64-Shipping.dll: " + (Get-Item "$inst\Engine\Binaries\Win64\EOSSDK-Win64-Shipping.dll").Length + " bytes"
  "configs.user.ini:"; Get-Content "$sd\steam_settings\configs.user.ini" -ErrorAction SilentlyContinue | ForEach-Object { "  $_" }
  "Engine.ini:"; Get-Content "$work\env\AppData\Local\RaccoonGame\Saved\Config\Windows\Engine.ini" -ErrorAction SilentlyContinue | ForEach-Object { "  $_" }
  "real Paks intact: " + @(Get-ChildItem $realPaks | Where-Object { $_.Length -gt 0 }).Count + " files"
}
if ($Keep) { "kept: $inst" } else { Remove-TestInstance }
exit $code
