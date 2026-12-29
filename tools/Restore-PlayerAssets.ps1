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
function Get-AddonEntry {
    param($Package)
    $fonts = @($Package.files | Where-Object path -Like 'fonts/*')
    $license = @($Package.files | Where-Object path -CEQ 'LICENSE')
    $separate = $Package.fontDelivery -ceq 'separate'
    if ($Package.name -ne '@trackd/rewind-addon' -or $Package.version -ne $lock.addon.version -or
        $Package.officialPlayerVersion -ne $lock.officialPlayerVersion -or
        $Package.files.Count -ne $expectedAddonFiles.Count + $fonts.Count + $license.Count -or
        @($Package.files.path | Sort-Object -Unique).Count -ne $Package.files.Count -or
        @($expectedAddonFiles | Where-Object { $_ -cnotin $Package.files.path }).Count -ne 0 -or
        ($separate -and $fonts.Count -eq 0) -or (-not $separate -and $fonts.Count -ne 0) -or
        ($Package.fontDelivery -and $Package.fontDelivery -cnotin @('embedded', 'separate'))) {
        throw 'Addon package identity mismatch.'
    }
    foreach ($file in $Package.files) {
        if ($file.path -cne 'LICENSE' -and $file.path -cnotin $expectedAddonFiles -and $file.path -cnotmatch '^fonts/[A-Za-z0-9_-]+\.(?:ttf|woff2)$') {
            throw 'Unexpected addon asset path.'
        }
    }
    @('package.json') + @($Package.files.path)
}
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
    $expected = @(Get-AddonEntry -Package $package)
    foreach ($file in $package.files) {
        if ((Get-FileHash -LiteralPath (Join-Path $Path "addon/$($file.path)") -Algorithm SHA256).Hash -ine $file.sha256) {
            throw "Addon package checksum mismatch: $($file.path)"
        }
    }
    $actual = @(Get-ChildItem -LiteralPath (Join-Path $Path addon) -File -Recurse | ForEach-Object {
            [IO.Path]::GetRelativePath((Join-Path $Path addon), $_.FullName).Replace('\', '/')
        })
    if ($actual.Count -ne $expected.Count -or @($actual | Where-Object { $_ -cnotin $expected }).Count -ne 0) {
        throw 'Unexpected cached addon files.'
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
    if ($lock.addon.path) {
        if ($lock.addon.path -cne "tools/recording/rewind-addon-$($lock.addon.version).zip") {
            throw 'Unexpected local addon archive path.'
        }
        Copy-Item -LiteralPath (Join-Path $ContentRoot $lock.addon.path) -Destination $archivePath
    }
    else {
        Invoke-WebRequest -Uri $lock.addon.url -OutFile $archivePath
    }
    if ((Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash -ine $lock.addon.sha256) {
        throw 'Addon release archive checksum mismatch.'
    }
    $addonPath = Join-Path $staging 'addon'
    $null = New-Item -ItemType Directory -Path $addonPath
    $archive = [IO.Compression.ZipFile]::OpenRead($archivePath)
    try {
        $names = @($archive.Entries.FullName)
        if (@($names | Sort-Object -Unique).Count -ne $names.Count -or 'package.json' -cnotin $names) {
            throw 'Unexpected addon archive layout.'
        }
        $manifestPath = Join-Path $addonPath package.json
        [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry('package.json'), $manifestPath)
        if ((Get-FileHash $manifestPath).Hash -ine $lock.addon.manifestSha256) {
            throw 'Addon manifest checksum mismatch.'
        }
        $expected = @(Get-AddonEntry -Package (Get-Content $manifestPath -Raw | ConvertFrom-Json))
        if ($names.Count -ne $expected.Count -or @($names | Where-Object { $_ -cnotin $expected }).Count -ne 0) {
            throw 'Unexpected addon archive layout.'
        }
        foreach ($entry in $archive.Entries) {
            if ($entry.FullName -ceq 'package.json') {
                continue
            }
            $destination = Join-Path $addonPath $entry.FullName
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destination)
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
