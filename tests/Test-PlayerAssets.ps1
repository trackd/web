<#
.SYNOPSIS
Checks restored release assets and rejects a corrupted local cache.
.PARAMETER AdditionalArchivePath
Optional local addon archives to test through mocked downloads, including separate fonts.
.EXAMPLE
pwsh -NoProfile -File ./tests/Test-PlayerAssets.ps1
#>
[CmdletBinding()]
param([string[]]$AdditionalArchivePath)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$restore = Join-Path $root 'tools/Restore-PlayerAssets.ps1'
$assets = & $restore -ContentRoot $root
$fixture = Join-Path $root ('.local/player-test-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $fixture
try {
    Copy-Item (Join-Path $root 'player-assets.lock.json') $fixture
    $key = Split-Path $assets -Leaf
    $fixtureCache = Join-Path $fixture ".local/player/$key"
    $null = New-Item -ItemType Directory -Path (Split-Path $fixtureCache) -Force
    Copy-Item -LiteralPath $assets -Destination $fixtureCache -Recurse
    $verified = & $restore -ContentRoot $fixture
    if ($verified -ne $fixtureCache) {
        throw 'Restored cache path mismatch.'
    }
    $scriptPath = Join-Path $fixtureCache 'addon/rewind-addon.min.js'
    Add-Content -LiteralPath $scriptPath -Value '// corrupted cache'
    $rejected = $false
    try {
        $null = & $restore -ContentRoot $fixture
    }
    catch {
        if ($_.Exception.Message -notlike '*checksum mismatch*') {
            throw
        }
        $rejected = $true
    }
    if (-not $rejected) {
        throw 'A modified cached addon was accepted.'
    }
    $manifestPath = Join-Path $fixtureCache 'addon/package.json'
    $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
    ($manifest.files | Where-Object path -EQ 'rewind-addon.min.js').sha256 = (Get-FileHash $scriptPath).Hash.ToLowerInvariant()
    $manifest | ConvertTo-Json -Depth 6 | Set-Content $manifestPath
    $rejected = $false
    try {
        $null = & $restore -ContentRoot $fixture
    }
    catch {
        if ($_.Exception.Message -notlike '*manifest checksum mismatch*') {
            throw
        }
        $rejected = $true
    }
    if (-not $rejected) {
        throw 'A modified cached manifest was accepted.'
    }
    $sources = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    $requests = [Collections.Generic.List[string]]::new()
    function Invoke-WebRequest {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Local archive checks must not contact the network.')]
        [CmdletBinding()]
        param([Alias('Uri')][string]$RequestUri, [Alias('OutFile')][string]$OutputPath)
        if (-not $sources.ContainsKey($RequestUri)) {
            throw "Unexpected test download: $RequestUri"
        }
        $requests.Add($RequestUri)
        [IO.File]::Copy($sources[$RequestUri], $OutputPath)
    }
    foreach ($archiveInput in $AdditionalArchivePath) {
        $archiveInput = (Resolve-Path -LiteralPath $archiveInput).Path
        $variant = Join-Path $fixture ([Guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($variant)
        $manifestPath = Join-Path $variant addon-manifest.json
        $archive = [IO.Compression.ZipFile]::OpenRead($archiveInput)
        try {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry('package.json'), $manifestPath)
        }
        finally {
            $archive.Dispose()
        }
        $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
        $testLock = Get-Content (Join-Path $root player-assets.lock.json) -Raw | ConvertFrom-Json
        $testLock.addon.version = $manifest.version
        $testLock.addon.sha256 = (Get-FileHash $archiveInput).Hash.ToLowerInvariant()
        $testLock.addon.manifestSha256 = (Get-FileHash $manifestPath).Hash.ToLowerInvariant()
        $testLock.addon.PSObject.Properties.Remove('path')
        $testLock.addon | Add-Member -NotePropertyName url -NotePropertyValue 'https://player-test.invalid/addon.zip' -Force
        $sources.Clear()
        $requests.Clear()
        foreach ($asset in $testLock.official) {
            $sources.Add($asset.url, (Join-Path $assets $asset.path))
        }
        $sources.Add($testLock.addon.url, $archiveInput)
        $lockPath = Join-Path $variant player-assets.lock.json
        $testLock | ConvertTo-Json -Depth 10 | Set-Content $lockPath
        $restored = & $restore -ContentRoot $variant
        if ($requests.Count -ne 4 -or -not (Test-Path (Join-Path $restored addon/rewind-addon.min.js))) {
            throw 'The local archive did not pass fresh restoration.'
        }
        $null = & $restore -ContentRoot $variant
        if ($requests.Count -ne 4) {
            throw 'A verified cached archive was downloaded again.'
        }
        $font = $manifest.files | Where-Object path -Like 'fonts/*' | Select-Object -First 1
        $changed = $font.path ?? 'rewind-addon.min.js'
        Add-Content -LiteralPath (Join-Path $restored "addon/$changed") -Value 'corrupted bytes'
        $rejected = $false
        try {
            $null = & $restore -ContentRoot $variant
        }
        catch {
            if ($_.Exception.Message -notlike '*checksum mismatch*') {
                throw
            }
            $rejected = $true
        }
        if (-not $rejected) {
            throw 'An altered restored font/script was accepted.'
        }
        $badArchive = Join-Path $variant bad.zip
        Copy-Item -LiteralPath $archiveInput -Destination $badArchive
        $archive = [IO.Compression.ZipFile]::Open($badArchive, [IO.Compression.ZipArchiveMode]::Update)
        try {
            $writer = [IO.StreamWriter]::new($archive.CreateEntry('fonts/../../outside.txt').Open())
            try {
                $writer.Write('Unindexed resource')
            }
            finally {
                $writer.Dispose()
            }
        }
        finally {
            $archive.Dispose()
        }
        $badRoot = Join-Path $variant bad
        [void][IO.Directory]::CreateDirectory($badRoot)
        $testLock.addon.sha256 = (Get-FileHash $badArchive).Hash.ToLowerInvariant()
        $sources[$testLock.addon.url] = $badArchive
        $testLock | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $badRoot player-assets.lock.json)
        $rejected = $false
        try {
            $null = & $restore -ContentRoot $badRoot
        }
        catch {
            if ($_.Exception.Message -notlike '*archive layout*') {
                throw
            }
            $rejected = $true
        }
        if (-not $rejected -or @(Get-ChildItem (Join-Path $badRoot .local/player) -Directory -Filter '.restore-*').Count) {
            throw 'Unexpected archive contents were accepted or staging was left behind.'
        }
    }
}
finally {
    $expectedParent = [IO.Path]::GetFullPath((Join-Path $root '.local'))
    if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($fixture)) -ne $expectedParent -or -not (Split-Path $fixture -Leaf).StartsWith('player-test-')) {
        throw 'Unexpected test fixture path.'
    }
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
'Pinned player restoration and cache integrity checks passed.'
