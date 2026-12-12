<#
.SYNOPSIS
Checks restored release assets and rejects a corrupted local cache.
.EXAMPLE
pwsh -NoProfile -File ./tests/Test-PlayerAssets.ps1
#>
[CmdletBinding()]
param()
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
    try { $null = & $restore -ContentRoot $fixture }
    catch {
        if ($_.Exception.Message -notlike '*checksum mismatch*') { throw }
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
    try { $null = & $restore -ContentRoot $fixture }
    catch {
        if ($_.Exception.Message -notlike '*manifest checksum mismatch*') { throw }
        $rejected = $true
    }
    if (-not $rejected) {
        throw 'A modified cached manifest was accepted.'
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
