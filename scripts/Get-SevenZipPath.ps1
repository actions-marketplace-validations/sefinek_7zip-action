#Requires -Version 7.6

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3.0

$architecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
if ($IsWindows) { $name = "windows-$architecture/7za.exe" }
elseif ($IsMacOS) { $name = "macos-$architecture/7zz" }
else { $name = "linux-$architecture/7zzs" }

$path = Join-Path (Split-Path $PSScriptRoot) 'bin' $name
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Unsupported system: $name is not included." }
return $path
