<#
.SYNOPSIS
Checks shared and module-specific recording dispatch without HTTP requests.
.EXAMPLE
./tests/Test-RecordingDispatch.ps1
.OUTPUTS
A success message.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$dispatcher = Join-Path $siteRoot tools/Start-ModuleRecording.ps1
$config = & (Join-Path $siteRoot tools/Get-SiteConfiguration.ps1)
$expected = @($config.modules | ForEach-Object { $_.documentationId ?? $_.slug })
$requests = [Collections.Generic.List[string]]::new()
$releaseRequests = [Collections.Generic.List[string]]::new()
$selectedCommands = [Collections.Generic.List[string]]::new()
$galleryVersions = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
[void]$galleryVersions.Add('TextMate 9.0.1')
[void]$galleryVersions.Add('Sixel 9.0.0')
$recordingRuns = @(
    @{ display_title = 'Record Sixel / ConvertTo-Sixel'; status = 'queued' }
    @{ display_title = 'Record TextMate @ 9.0.0'; status = 'completed'; id = 100 }
)
function Find-PSResource {
    param([string]$Name, [string]$Repository, [string]$Version)

    if ($Repository -cne 'PSGallery' -or $Version -notmatch '^\[([\d.]+)\]$') { throw 'Expected an exact version from Gallery.' }
    $exactVersion = $Matches[1]
    if ("$Name $exactVersion" -in $galleryVersions) {
        [pscustomobject]@{ Version = [version]$exactVersion }
    }
}
$throttle = @{ Attempts = 0; Limit = 1 }
$changedPaths = @()
function git {
    $global:LASTEXITCODE = 0
    $changedPaths
}
function Invoke-RestMethod {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Local substitute prevents HTTP requests during dispatch tests.')]
    [CmdletBinding()]
    param(
        [Alias('Method')]$RequestMethod,
        [Alias('Uri')]$RequestUri,
        [Alias('Headers')]$RequestHeaders,
        $ContentType,
        $TimeoutSec,
        [Alias('Body')]$RequestBody
    )
    if ($RequestUri -match '^https://api.github.com/repos/trackd/([A-Za-z0-9_-]+)/releases\?per_page=100&page=1$') {
        if ($Matches[1] -eq 'TextMate') {
            $throttle.Attempts++
            if ($throttle.Attempts -le $throttle.Limit) {
                $response = [Net.Http.HttpResponseMessage]::new([Net.HttpStatusCode]::TooManyRequests)
                $response.Headers.RetryAfter = [Net.Http.Headers.RetryConditionHeaderValue]::new([TimeSpan]::FromMilliseconds(10))
                throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('Throttled', $response)
            }
        }
        $tags = switch ($Matches[1]) {
            'Diagramma' { 'v0.0.9'; 'v0.1.0' }
            'TextMate' { 'v9.0.1'; 'v9.0.0' }
            'Sixel' { 'v9.0.0' }
        }
        foreach ($tag in $tags) {
            @{ tag_name = $tag; published_at = '2026-01-01T00:00:00Z'; draft = $false; prerelease = $false }
        }
        return
    }
    if ($RequestUri -eq 'https://api.github.com/repos/trackd/web/actions/workflows/record-module.yml/runs?branch=main&per_page=100') {
        return @{ workflow_runs = $recordingRuns }
    }
    if ($RequestMethod -ne 'Post' -or $RequestHeaders.Authorization -ne 'Bearer local-test-only' -or $ContentType -ne 'application/json') {
        throw 'Unexpected dispatch request.'
    }
    if ($RequestUri -eq 'https://api.github.com/repos/trackd/web/dispatches') {
        if (($RequestBody | ConvertFrom-Json).event_type -ne 'documentation-recorded') {
            throw 'Unexpected publication event.'
        }
        $requests.Add('publication')
        return
    }
    if ($RequestUri -ne 'https://api.github.com/repos/trackd/web/actions/workflows/record-module.yml/dispatches') {
        throw 'Unexpected recording endpoint.'
    }
    $requestInputs = ($RequestBody | ConvertFrom-Json).inputs
    $requests.Add($requestInputs.module)
    if ($requestInputs.command) { $selectedCommands.Add($requestInputs.command) }
    if ($requestInputs.version) {
        $releaseRequests.Add("$($requestInputs.module) $($requestInputs.version)")
    }
}
$previous = @{}
foreach ($name in @('GH_TOKEN', 'GITHUB_REPOSITORY', 'GITHUB_REF_NAME')) {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name)
}
try {
    $env:GH_TOKEN = 'local-test-only'
    $env:GITHUB_REPOSITORY = 'trackd/web'
    $env:GITHUB_REF_NAME = 'main'
    foreach ($case in @(
        @{ Paths = @('input/shared-presentation/Initialize.ps1'); Expected = $expected }
        @{ Paths = @('input/shared-presentation/theme.json'); Expected = $expected }
        @{ Paths = @('input/TextMate/examples/Out-Page.json'); Expected = @('TextMate') }
        @{ Paths = @('input/fullscreen/examples/Out-Chart.json', 'input/TextMate/examples/Out-Page.json'); Expected = @('fullscreen', 'TextMate') }
        @{ Paths = @('tools/recording/Rewind.zip', 'input/runtime.lock.json', 'output/modules/TextMate/0.4.1/rewind-docs.json', 'player-assets.lock.json'); Expected = @() }
        @{ Paths = @('README.md', 'src/lib/catalog.mjs', 'tools/Get-RecordingPlan.ps1'); Expected = @() }
        @{ Paths = @('input/TextMate/README.md', 'input/TextMate/examples/old.example.json'); Expected = @() }
        @{ Paths = @('input/TextMate/examples/Out-Page.json', 'tools/recording/Rewind.zip', 'src/lib/catalog.mjs'); Expected = @('TextMate') }
        @{ Paths = @('input/defaults.json', 'README.md'); Expected = $expected }
    )) {
        $changedPaths = $case.Paths
        $requests.Clear()
        $null = & $dispatcher -Module all -BeforeCommit ('a' * 40)
        if ((($case.Expected | Sort-Object) -join ',') -cne (($requests | Sort-Object) -join ',')) {
            throw "Incorrect recording dispatch for $($changedPaths -join ', ')"
        }
    }
    $requests.Clear()
    $selectedCommands.Clear()
    $changedPaths = @('input/fullscreen/examples/Show-SystemMonitor.json')
    $null = & $dispatcher -Module all -BeforeCommit ('a' * 40)
    if ($selectedCommands.Count -ne 1 -or $selectedCommands[0] -cne 'Show-SystemMonitor') {
        throw 'A single existing primary playbook should refresh its command only.'
    }
    $requests.Clear()
    $null = & $dispatcher -Module all
    if ((($expected | Sort-Object) -join ',') -cne (($requests | Sort-Object) -join ',')) {
        throw 'Manual refresh no longer dispatches all modules.'
    }
    $requests.Clear()
    $null = & $dispatcher -Module TextMate -Version '0.4.1'
    if ($requests.Count -ne 1 -or $requests[0] -cne 'TextMate') {
        throw 'Release refresh no longer dispatches the requested module.'
    }
    $requests.Clear()
    $releaseRequests.Clear()
    & (Join-Path $siteRoot tools/Find-ModuleRelease.ps1) | Out-Null
    if ($releaseRequests.Count -ne 1 -or $releaseRequests[0] -cne 'TextMate 9.0.1' -or $requests.Count -ne 1) {
        throw 'Release polling must use exact available GitHub releases and skip active recording runs.'
    }
    if ($throttle.Attempts -ne 2) { throw 'A short Retry-After should cause one retry.' }
    # Gallery catches up between checks. A failed earlier run must not suppress a retry.
    [void]$galleryVersions.Add('TextMate 9.0.0')
    $recordingRuns += @{ display_title = 'Record TextMate @ 9.0.1'; status = 'completed'; id = 101 }
    $requests.Clear()
    $releaseRequests.Clear()
    & (Join-Path $siteRoot tools/Find-ModuleRelease.ps1) | Out-Null
    if ($releaseRequests.Count -ne 1 -or $releaseRequests[0] -cne 'TextMate 9.0.0') {
        throw 'A previously unavailable GitHub release was not retried.'
    }
    if (!(Test-Path -LiteralPath (Join-Path $siteRoot input/Diagramma/module.lock.json))) {
        [void]$galleryVersions.Add('Diagramma 0.0.9')
        [void]$galleryVersions.Add('Diagramma 0.1.0')
        $releaseRequests.Clear()
        & (Join-Path $siteRoot tools/Find-ModuleRelease.ps1) | Out-Null
        $selected = @($releaseRequests | Where-Object { $_ -like 'Diagramma *' })
        if ($selected.Count -ne 1 -or $selected[0] -cne 'Diagramma 0.1.0') { throw 'First release discovery failed.' }
    }
    $publisher = Join-Path $siteRoot tools/Publish-RecordedDocumentation.ps1
    $requests.Clear()
    & $publisher
    if ($requests.Count -ne 1 -or $requests[0] -ne 'publication') {
        throw 'Publication was not explicitly dispatched.'
    }
    $requests.Clear()
    & $publisher -WhatIf
    if ($requests.Count -ne 0) {
        throw 'WhatIf dispatched a publication.'
    }
}
finally {
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name])
    }
}
'PASS shared and module-specific recording dispatch; no HTTP requests.'
