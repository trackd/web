<#
.SYNOPSIS
Restores the checksum-pinned browser player and Rewind addon.
.DESCRIPTION
Downloads release assets into an ignored local cache. Cached files are verified
on every call. Nothing is written to the source assets directory.
.PARAMETER ContentRoot
Website checkout containing player-assets.lock.json.
.EXAMPLE
pwsh -NoProfile -File ./tools/Restore-PlayerAssets.ps1
.OUTPUTS
The verified player asset directory.
.NOTES
Requires HTTPS access on the first restore. Public URLs do not contain cache keys.
#>
[CmdletBinding()]
param([string]$ContentRoot = (Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference = 'Stop'
$lockPath = Join-Path $ContentRoot 'player-assets.lock.json'
$lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json
if ($lock.schemaVersion -ne 1 -or $lock.officialPlayerVersion -notmatch '^\d+\.\d+\.\d+$' -or $lock.addon.version -notmatch '^\d+\.\d+\.\d+$') {
    throw 'Unsupported player lock file.'
}
$key = (Get-FileHash -LiteralPath $lockPath -Algorithm SHA256).Hash.ToLowerInvariant()
$cache = Join-Path $ContentRoot ".local/player/$key"
$expectedAddonFiles = @('rewind-addon.min.js', 'rewind-addon.min.css', 'THIRD-PARTY-NOTICES.txt')
function Test-Package {
    param([string]$Path)
    foreach ($asset in $lock.official) {
        if ($asset.path -notin @("$($lock.officialPlayerVersion)/asciinema-player.min.js", "$($lock.officialPlayerVersion)/asciinema-player.css", "$($lock.officialPlayerVersion)/LICENSE") -or
            (Get-FileHash -LiteralPath (Join-Path $Path $asset.path) -Algorithm SHA256).Hash -ine $asset.sha256) {
            throw 'Official player checksum mismatch.'
        }
    }
    if ($lock.official.Count -ne 3) {
        throw 'Incomplete official player lock.'
    }
    $manifestPath = Join-Path $Path 'addon/package.json'
    if ((Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash -ine $lock.addon.manifestSha256) {
        throw 'Addon manifest checksum mismatch.'
    }
    $package = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    if ($package.name -ne '@trackd/rewind-addon' -or $package.version -ne $lock.addon.version -or
        $package.officialPlayerVersion -ne $lock.officialPlayerVersion -or $package.files.Count -ne 3) {
        throw 'Addon package identity mismatch.'
    }
    foreach ($name in $expectedAddonFiles) {
        $record = @($package.files | Where-Object path -EQ $name)
        if ($record.Count -ne 1 -or (Get-FileHash -LiteralPath (Join-Path $Path "addon/$name") -Algorithm SHA256).Hash -ine $record[0].sha256) {
            throw "Addon package checksum mismatch: $name"
        }
    }
}
if (Test-Path -LiteralPath $cache) {
    Test-Package -Path $cache
    $cache
    return
}
$parent = Split-Path $cache -Parent
$null = New-Item -ItemType Directory -Path $parent -Force
$staging = Join-Path $parent ('.restore-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $staging
try {
    foreach ($asset in $lock.official) {
        if ($asset.path -notin @("$($lock.officialPlayerVersion)/asciinema-player.min.js", "$($lock.officialPlayerVersion)/asciinema-player.css", "$($lock.officialPlayerVersion)/LICENSE")) {
            throw 'Unexpected player asset path.'
        }
        $destination = Join-Path $staging $asset.path
        $null = New-Item -ItemType Directory -Path (Split-Path $destination) -Force
        Invoke-WebRequest -Uri $asset.url -OutFile $destination
    }
    $archivePath = Join-Path $staging 'addon.zip'
    Invoke-WebRequest -Uri $lock.addon.url -OutFile $archivePath
    if ((Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash -ine $lock.addon.sha256) {
        throw 'Addon release archive checksum mismatch.'
    }
    $addonPath = Join-Path $staging 'addon'
    $null = New-Item -ItemType Directory -Path $addonPath
    $archive = [IO.Compression.ZipFile]::OpenRead($archivePath)
    try {
        $names = @($archive.Entries.FullName)
        if ($names.Count -ne 4 -or @($names | Sort-Object -Unique).Count -ne 4) {
            throw 'Unexpected addon archive layout.'
        }
        foreach ($entry in $archive.Entries) {
            if ($entry.FullName -notin ($expectedAddonFiles + 'package.json')) {
                throw 'Unexpected addon archive entry.'
            }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $addonPath $entry.FullName))
        }
    }
    finally {
        $archive.Dispose()
    }
    Test-Package -Path $staging
    Remove-Item -LiteralPath $archivePath
    [IO.Directory]::Move($staging, $cache)
    $cache
}
finally {
    # Only remove the unique temporary directory inside this checkout's cache.
    if ((Test-Path -LiteralPath $staging) -and [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($staging)) -eq [IO.Path]::GetFullPath($parent) -and (Split-Path $staging -Leaf).StartsWith('.restore-')) {
        Remove-Item -LiteralPath $staging -Recurse -Force
    }
}
