#Requires -Version 7.6

param(
	[int] $MinimumAgeDays = 7,
	[switch] $Verify
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Set-StrictMode -Version 3.0

$Root = [IO.Path]::GetFullPath('../..', $PSScriptRoot)
$VersionPath = Join-Path $Root 'bin/version.txt'
$Packages = [ordered] @{
	'linux-x64.tar.xz'   = @{ '7zzs' = 'bin/linux-x64/7zzs'; 'License.txt' = 'licenses/7-Zip.txt' }
	'linux-arm64.tar.xz' = @{ '7zzs' = 'bin/linux-arm64/7zzs' }
	'mac-x64.tar.xz'     = @{ '7zz' = 'bin/macos-x64/7zz' }
	'mac.tar.xz'         = @{ '7zz' = 'bin/macos-arm64/7zz' }
	'extra.7z'           = @{
		'x64/7za.exe'   = 'bin/windows-x64/7za.exe'
		'arm64/7za.exe' = 'bin/windows-arm64/7za.exe'
		'License.txt'   = 'licenses/7-Zip-Extra.txt'
	}
}

function Get-Release([string] $Name) {
	$json = gh api "repos/ip7z/7zip/releases/$Name"
	if ($LASTEXITCODE -ne 0) { throw "Failed to get the 7-Zip release: $Name." }
	return $json | ConvertFrom-Json
}

function Expand-Package([string] $Path, [string] $Directory) {
	# The bundled 7-Zip must not be used here, because it would verify itself
	& 7z x $Path "-o$Directory" -y -bso0 -bsp0
	if ($LASTEXITCODE -ne 0) { throw "Failed to unpack $Path, exit code $LASTEXITCODE." }
}

function Get-OfficialFiles($Release, [string] $Directory) {
	$files = @{}
	foreach ($suffix in $Packages.Keys) {
		$name = "7z$($Release.tag_name.Replace('.', ''))-$suffix"
		$asset = $Release.assets | Where-Object name -EQ $name
		if (-not $asset) { throw "7-Zip $($Release.tag_name) does not contain $name." }
		if ($asset.digest -notmatch '^sha256:([0-9a-f]{64})$') { throw "GitHub did not provide a SHA-256 checksum for $name." }
		$expected = $Matches[1]

		$package = Join-Path $Directory $name
		Invoke-WebRequest $asset.browser_download_url -OutFile $package -MaximumRetryCount 3 -RetryIntervalSec 5
		$actual = (Get-FileHash -LiteralPath $package -Algorithm SHA256).Hash
		if ($actual -ne $expected) { throw "Checksum mismatch for ${name}: expected $expected, got $actual." }

		$unpacked = Join-Path $Directory $suffix
		Expand-Package $package $unpacked
		if ($name.EndsWith('.tar.xz')) { Expand-Package (Join-Path $unpacked $name.Replace('.xz', '')) $unpacked }

		foreach ($file in $Packages[$suffix].GetEnumerator()) {
			$path = Join-Path $unpacked $file.Key
			if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "$name does not contain $($file.Key)." }
			$files[$file.Value] = $path
		}
	}

	return $files
}

$current = (Get-Content -LiteralPath $VersionPath -Raw).Trim()
if ($Verify) {
	$release = Get-Release "tags/$current"
}
else {
	$release = Get-Release 'latest'
	$version = $release.tag_name
	if ($version -notmatch '^\d+\.\d+$') { throw "Unexpected 7-Zip version: '$version'." }
	if ([version] $version -le [version] $current) {
		Write-Host "7-Zip $current is up to date."
		return
	}

	$age = [DateTime]::UtcNow - ([DateTime] $release.published_at).ToUniversalTime()
	if ($age.TotalDays -lt $MinimumAgeDays) {
		Write-Host "7-Zip $version is less than $MinimumAgeDays days old, waiting."
		return
	}
}

$directory = Join-Path ([IO.Path]::GetTempPath()) "7zip-$([Guid]::NewGuid())"
New-Item -ItemType Directory -Path $directory | Out-Null
try {
	$files = Get-OfficialFiles $release $directory

	if ($Verify) {
		$expected = @($files.Keys) + 'bin/version.txt'
		$included = Get-ChildItem -LiteralPath (Join-Path $Root 'bin') -Recurse -File -Force | ForEach-Object { [IO.Path]::GetRelativePath($Root, $_.FullName).Replace('\', '/') }
		$unknown = @($included | Where-Object { $_ -cnotin $expected })
		if ($unknown.Count -gt 0) { throw "Unexpected files: $($unknown -join ', ')." }

		foreach ($file in $files.GetEnumerator()) {
			$path = Join-Path $Root $file.Key
			if ((Get-FileHash -LiteralPath $path).Hash -ne (Get-FileHash -LiteralPath $file.Value).Hash) { throw "$($file.Key) differs from the official 7-Zip $current release." }
		}
		Write-Host "All files match the official 7-Zip $current release."
		return
	}

	# Copy-Item would also copy file permissions and could remove the executable bit
	foreach ($file in $files.GetEnumerator()) { [IO.File]::WriteAllBytes((Join-Path $Root $file.Key), [IO.File]::ReadAllBytes($file.Value)) }
	Set-Content -LiteralPath $VersionPath -Value $version
	Write-Host "Updated 7-Zip from $current to $version."
	if ($env:GITHUB_OUTPUT) { "version=$version" | Add-Content -LiteralPath $env:GITHUB_OUTPUT }
}
finally {
	Remove-Item -LiteralPath $directory -Recurse -Force
}
