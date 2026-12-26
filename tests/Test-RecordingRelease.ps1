<#
.SYNOPSIS
Checks release locking without network access or module execution.
.DESCRIPTION
Uses a local NuGet fixture to test identity rejection, WhatIf and digest updates.
.EXAMPLE
./tests/Test-RecordingRelease.ps1
.EXAMPLE
Get-Help ./tests/Test-RecordingRelease.ps1 -Full
.OUTPUTS
A success message or a terminating failure.
.NOTES
Evidence is retained in the site's ignored .local directory.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$testRoot = Join-Path $siteRoot ('.local/release-test-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory((Join-Path $testRoot content))
& (Join-Path $PSScriptRoot Set-TestRegistration.ps1) -Root $testRoot -Module @(@{ slug = 'demo'; documentationId = 'Demo'; package = 'Demo'; version = '1.0.0' })
$bySlug = (& (Join-Path $siteRoot tools/Get-SiteConfiguration.ps1) -SiteRoot $testRoot -Module demo).modules
if ($bySlug.Count -ne 1 -or $bySlug[0].documentationId -cne 'Demo') {
    throw 'The public slug did not resolve the registered documentation identity.'
}
$packageRoot = Join-Path $testRoot package
[void][IO.Directory]::CreateDirectory($packageRoot)
$releaseState = @{ Fixture = (Join-Path $testRoot package.zip); Downloads = 0 }
function Invoke-WebRequest {
    param([string]$Uri, [string]$OutFile)
    if ($Uri -cne 'https://www.powershellgallery.com/api/v2/package/Demo/1.1.0') {
        throw 'Unexpected release URL.'
    }
    $releaseState.Downloads++
    [IO.File]::Copy($releaseState.Fixture, $OutFile)
}
$update = Join-Path $siteRoot tools/Update-RecordingModule.ps1
$before = Get-FileHash (Join-Path $testRoot site.json),(Join-Path $testRoot input/Demo/module.lock.json)
& $update -Module demo -Version 1.1.0 -SiteRoot $testRoot -WhatIf
if ($releaseState.Downloads -ne 0) {
    throw 'WhatIf downloaded a package.'
}
'<package><metadata><id>Wrong</id><version>1.1.0</version></metadata></package>' |
    Set-Content (Join-Path $packageRoot Demo.nuspec)
[IO.Compression.ZipFile]::CreateFromDirectory($packageRoot, $releaseState.Fixture)
$rejected = $false
try {
    & $update -Module demo -Version 1.1.0 -SiteRoot $testRoot
}
catch {
    $rejected = $_.Exception.Message -like '*identity differs*'
    if (-not $rejected) {
        throw
    }
}
if (-not $rejected) {
    throw 'Mismatched package identity was not rejected.'
}
foreach ($file in $before) {
    if ((Get-FileHash $file.Path).Hash -cne $file.Hash) {
        throw 'Rejected release changed inputs.'
    }
}
[IO.File]::Delete($releaseState.Fixture)
'<package><metadata><id>Demo</id><version>1.1.0</version></metadata></package>' |
    Set-Content (Join-Path $packageRoot Demo.nuspec)
[IO.Compression.ZipFile]::CreateFromDirectory($packageRoot, $releaseState.Fixture)
$fixtureTools = Join-Path $testRoot tools
[void][IO.Directory]::CreateDirectory($fixtureTools)
foreach ($scriptName in 'Record-Module', 'Get-RecordingPlan', 'Get-SiteConfiguration', 'Update-RecordingModule', 'Initialize-RecordingInput', 'Get-RecordingLock') {
    Copy-Item -LiteralPath (Join-Path $siteRoot "tools/$scriptName.ps1") -Destination $fixtureTools
}
$runPath = Join-Path $testRoot failed-recording
# Restoration deliberately stops at the runtime download, after reading the staged lock.
@{
    version = 1
    runtime = @{ url = 'https://fixture.invalid/runtime.zip'; sha256 = '0' * 64 }
    linuxRuntime = @{ url = 'https://fixture.invalid/runtime.zip'; sha256 = '0' * 64 }
} | ConvertTo-Json | Set-Content (Join-Path $testRoot input/runtime.lock.json)
try {
    & (Join-Path $fixtureTools Record-Module.ps1) -Module demo -Version 1.1.0 -RunPath $runPath
    throw 'The test unexpectedly restored the runtime.'
}
catch {
    if ($_.Exception.Message -cne 'Unexpected release URL.') { throw }
}
$stagedLock = Get-Content -LiteralPath (Join-Path $runPath module.lock.json) -Raw | ConvertFrom-Json
if ($stagedLock.packages[0].version -cne '1.1.0') { throw 'The requested release was not staged.' }
if ((Get-FileHash $before[1].Path).Hash -cne $before[1].Hash) { throw 'Failed recording updated the checkout lock.' }

$result = & $update -Module demo -Version 1.1.0 -SiteRoot $testRoot
if ($result.sha256 -ine (Get-FileHash $releaseState.Fixture).Hash) {
    throw 'Release digest differs from the downloaded bytes.'
}
$config = & (Join-Path $siteRoot tools/Get-SiteConfiguration.ps1) -SiteRoot $testRoot

if ($config.modules[0].version -cne '1.1.0') {
    throw 'Release metadata was not updated.'
}
Write-Host 'PASS release WhatIf, rejected identity, unchanged failed inputs, digest and metadata'
