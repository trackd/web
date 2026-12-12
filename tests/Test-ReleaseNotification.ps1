<#
.SYNOPSIS
Checks release-note notifications without sending HTTP requests.
.DESCRIPTION
Exercises release events, repository validation, missing credentials and WhatIf.
.EXAMPLE
./tests/Test-ReleaseNotification.ps1
.OUTPUTS
A success message.
.NOTES
Uses a local HTTP-command substitute and a dummy credential.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$notificationCalls = [Collections.Generic.List[object]]::new()
$previousToken = $env:DOCS_UPDATE_TOKEN
$notifier = Join-Path (Split-Path $PSScriptRoot -Parent) tools/Send-ReleaseNotification.ps1
$restStub = {
    [CmdletBinding()]
    param(
        [Alias('Uri')][string]$RequestUri,
        [Alias('Method')][string]$RequestMethod,
        [Alias('Headers')][hashtable]$RequestHeaders,
        [Alias('Body')][string]$RequestBody,
        [string]$ContentType
    )
    if ($RequestUri -ne 'https://api.github.com/repos/trackd/web/dispatches' -or $RequestMethod -ne 'Post') {
        throw 'Unexpected notification destination.'
    }
    if ($RequestHeaders.Authorization -ne 'Bearer dummy-for-test' -or $ContentType -ne 'application/json') {
        throw 'Unexpected notification headers.'
    }
    $notificationCalls.Add(($RequestBody | ConvertFrom-Json))
}.GetNewClosure()
Set-Item Function:Invoke-RestMethod -Value $restStub
try {
    $env:DOCS_UPDATE_TOKEN = 'dummy-for-test'
    & $notifier -SourceRepository trackd/TextMate -Tag v0.4.1 -Action edited -WhatIf
    if ($notificationCalls.Count -ne 0) { throw 'WhatIf sent a notification.' }
    foreach ($activity in 'published', 'edited', 'deleted', 'unpublished', 'manual') {
        & $notifier -SourceRepository trackd/TextMate -Tag v0.4.1 -Action $activity
        $sent = $notificationCalls[-1]
        if ($sent.event_type -ne 'release-notes' -or $sent.client_payload.action -ne $activity -or $sent.client_payload.repository -ne 'trackd/TextMate') {
            throw 'Wrong notification payload.'
        }
    }
    $rejected = $false
    try { & $notifier -SourceRepository unrelated/project -Action edited }
    catch { $rejected = $_.Exception.Message -like '*not a configured*' }
    if (-not $rejected) { throw 'Unknown repository was accepted.' }
    $env:DOCS_UPDATE_TOKEN = $null
    $rejected = $false
    try { & $notifier -SourceRepository trackd/TextMate -Action edited }
    catch { $rejected = $_.Exception.Message -like '*Configure DOCS_UPDATE_TOKEN*' }
    if (-not $rejected -or $notificationCalls.Count -ne 5) { throw 'Missing credentials were not handled.' }
    Write-Output 'PASS release notifications: publish, edit, delete, unpublish, manual, WhatIf, unknown repository and missing credential.'
}
finally {
    $env:DOCS_UPDATE_TOKEN = $previousToken
    Remove-Item Function:Invoke-RestMethod
}
