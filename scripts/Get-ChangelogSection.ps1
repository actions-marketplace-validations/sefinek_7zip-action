#Requires -Version 7.6

param(
	[Parameter(Mandatory)] [string] $Path,
	[string] $Tag
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3.0

function Get-Version([string] $Text) {
	$date = '\d{2}\.\d{2}\.20\d{2}(?!\d)'
	return [regex]::Match($Text, "(?<![\w.])(?!$date)v?(\d+(\.\d+)+(-[0-9a-z.-]+)?(\+[0-9a-z.-]+)?)", 'IgnoreCase').Groups[1].Value
}

$content = @(Get-Content -LiteralPath $Path)
if ($Tag) {
	$version = Get-Version $Tag
	if (-not $version) { throw "The $Tag tag does not contain a version number." }
}
else {
	$version = $content | Where-Object { $_.StartsWith('## ') } | ForEach-Object { Get-Version $_ } | Where-Object { $_ } | Select-Object -First 1
	if (-not $version) { throw "$Path does not contain a heading with a version number." }
}

$inSection = $false
$lines = foreach ($line in $content) {
	if ($line.StartsWith('## ')) { $inSection = (Get-Version $line) -eq $version }
	elseif ($inSection) { $line }
}

$notes = ($lines -join "`n").Trim()
if (-not $notes) { throw "$Path does not contain notes for version $version." }
return [pscustomobject] @{ Version = $version; Notes = $notes }
