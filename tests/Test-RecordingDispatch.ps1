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
        [Alias('Body')]$RequestBody
    )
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
    $requests.Add(($RequestBody | ConvertFrom-Json).inputs.module)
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
        @{ Paths = @('input/Fullscreen/examples/Out-Chart.json', 'input/TextMate/examples/Out-Page.json'); Expected = @('Fullscreen', 'TextMate') }
    )) {
        $changedPaths = $case.Paths
        $requests.Clear()
        $null = & $dispatcher -Module all -BeforeCommit ('a' * 40)
        if (@(Compare-Object @($case.Expected | Sort-Object) @($requests | Sort-Object)).Count) {
            throw "Incorrect recording dispatch for $($changedPaths -join ', ')"
        }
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
