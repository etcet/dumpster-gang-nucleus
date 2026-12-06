param([string]$NucleusDir = "D:\nucleus")
# Compiles JintHost.cs into dev\bin\JintHost.exe with the .NET Framework compiler that ships with Windows.
# It references Nucleus' own Jint.dll and Nucleus.Gaming.dll, so Nucleus must be installed.
$here = $PSScriptRoot
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
New-Item -ItemType Directory -Force "$here\bin" | Out-Null
& $csc /nologo /target:exe /platform:x64 /out:"$here\bin\JintHost.exe" `
  /reference:"$NucleusDir\Jint.dll" /reference:"$NucleusDir\Nucleus.Gaming.dll" "$here\JintHost.cs"
if ($LASTEXITCODE -ne 0) { throw "build failed" }
"built $here\bin\JintHost.exe"
