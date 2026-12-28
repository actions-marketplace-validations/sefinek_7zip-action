#Requires -Version 7.6

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3.0

function Get-Lines([string] $Text) {
	return $Text -split '\r?\n' | ForEach-Object Trim | Where-Object { $_ }
}

$format = ([string] $env:INPUT_FORMAT).Trim().ToLowerInvariant()
if ($format -notin 'zip', '7z') { throw "Unsupported format: '$format'. Use zip or 7z." }

$create7z = ([string] $env:INPUT_CREATE_7Z).Trim()
if ($create7z -notin 'true', 'false') { throw "Invalid create-7z input: '$create7z'. Use true or false." }
$create7z = $create7z -eq 'true'

$level = ([string] $env:INPUT_LEVEL).Trim()
if ($level -notmatch '^[0-9]$') { throw "Invalid compression level: '$level'. Use a number from 0 to 9." }

if ([string]::IsNullOrWhiteSpace($env:INPUT_DESTINATION)) { throw 'The destination input is required.' }
$destination = [IO.Path]::GetFullPath($env:INPUT_DESTINATION.Trim(), $env:GITHUB_WORKSPACE)
if ($destination -match '[\r\n]') { throw 'The destination input must be a single path.' }
$source = [IO.Path]::GetFullPath(([string] $env:INPUT_SOURCE).Trim(), $env:GITHUB_WORKSPACE)
if (-not (Test-Path -LiteralPath $source -PathType Container)) { throw "The source folder does not exist: $source" }
if ([IO.Path]::EndsInDirectorySeparator($destination)) { throw "The destination is a folder: $destination" }

$files = @(Get-Lines $env:INPUT_FILES)
if ($files.Count -eq 0) { throw 'The files input is empty.' }

$password = [string] $env:INPUT_PASSWORD
if ($password) {
	Write-Host "::add-mask::$($password.Replace('%', '%25').Replace("`r", '%0D').Replace("`n", '%0A'))"
	if ($password -notmatch '\A[\x20-\x7E]+\z') { throw 'The password can contain only printable ASCII characters, without line breaks.' }
}

$arguments = @(Get-Lines $env:INPUT_ARGS)
foreach ($argument in $arguments) {
	if ($argument -notmatch '^-[a-z]') { throw "Invalid switch in args: '$argument'. Use one 7-Zip switch per line." }
	if ($argument -match '^-p') { throw 'Use the password input instead of the -p switch.' }
	if ($argument -match '^-sdel') { throw 'The -sdel switch is not supported, because it deletes the source files before the archive is tested.' }
	if ($argument -match '^-(t|v|u|a[inx]|s(a|i|o|fx|eml))') { throw "The '$argument' switch is not supported, because it changes the archive path, format or number of files." }
}

$exclusions = @(Get-Lines $env:INPUT_EXCLUDE | ForEach-Object { "-xr!$_" })
$sevenZip = & (Join-Path $PSScriptRoot 'Get-SevenZipPath.ps1')

function Save-Archive([string] $Type, [string] $Path) {
	$options = @("-t$Type", "-mx=$level", '-bb0', '-bsp0', '-y')
	if ($Type -eq 'zip') { $options += '-mcu=on' }
	if ($password) { $options += '-p', ($Type -eq 'zip' ? '-mem=AES256' : '-mhe=on') }
	$options += $exclusions + $arguments

	$password | & $sevenZip a @options '--' $Path @files | Out-Host
	if ($LASTEXITCODE -ne 0) { throw "7-Zip failed to create the $Type archive, exit code $LASTEXITCODE." }

	$password | & $sevenZip t -bso0 -bsp0 '--' $Path | Out-Host
	if ($LASTEXITCODE -ne 0) { throw "The created $Type archive is damaged, exit code $LASTEXITCODE." }

	$isFilled = $password | & $sevenZip l -ba -slt '--' $Path | Select-String '^Path = ' -Quiet
	if (-not $isFilled) { throw "The $Type archive is empty. Check the files and exclude inputs." }
}

$archives = @([pscustomobject] @{ Type = $format; Path = $destination; Suffix = '' })
if ($format -eq 'zip' -and $create7z) {
	$archives += [pscustomobject] @{ Type = '7z'; Path = ($destination -replace '\.zip$') + '.7z'; Suffix = '-7z' }
}
foreach ($archive in $archives) {
	if (Test-Path -LiteralPath $archive.Path -PathType Container) { throw "The destination is a folder: $($archive.Path)" }
}

New-Item -ItemType Directory -Path (Split-Path $destination) -Force | Out-Null
$archives | Where-Object { Test-Path -LiteralPath $_.Path } | ForEach-Object { Remove-Item -LiteralPath $_.Path }

$temporary = Join-Path $env:RUNNER_TEMP "7zip-$([Guid]::NewGuid())"
New-Item -ItemType Directory -Path $temporary | Out-Null
Push-Location -LiteralPath $source
try {
	foreach ($archive in $archives) { Save-Archive $archive.Type (Join-Path $temporary "archive.$($archive.Type)") }
	foreach ($archive in $archives) { Move-Item -LiteralPath (Join-Path $temporary "archive.$($archive.Type)") -Destination $archive.Path }
}
finally {
	Pop-Location
	Remove-Item -LiteralPath $temporary -Recurse -Force
}

foreach ($archive in $archives) {
	$size = (Get-Item -LiteralPath $archive.Path).Length
	$sha256 = (Get-FileHash -LiteralPath $archive.Path -Algorithm SHA256).Hash.ToLowerInvariant()
	"path$($archive.Suffix)=$($archive.Path)", "size$($archive.Suffix)=$size", "sha256$($archive.Suffix)=$sha256" | Add-Content -LiteralPath $env:GITHUB_OUTPUT
	Write-Host "Created $($archive.Path) ($size bytes, $($password ? 'encrypted' : 'not encrypted'), SHA-256 $sha256)"
}
