<#
.SYNOPSIS
Requests a release-note refresh in trackd/web.
.DESCRIPTION
Sends a release-notes repository dispatch for a configured module repository.
This refreshes published notes without requesting new recordings.
.PARAMETER SourceRepository
Repository that owns the release, for example trackd/TextMate.
.PARAMETER Tag
The affected release tag. Optional for a manual refresh.
.PARAMETER Action
Release activity or manual refresh.
.EXAMPLE
./tools/Send-ReleaseNotification.ps1 -SourceRepository trackd/TextMate -Tag v0.4.1 -Action edited -WhatIf
.EXAMPLE
./tools/Send-ReleaseNotification.ps1 -SourceRepository trackd/fullscreen -Tag v0.5.0 -Action published
.OUTPUTS
None.
.NOTES
Requires DOCS_UPDATE_TOKEN scoped to trackd/web with Contents write.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$SourceRepository,
    [string]$Tag,
    [ValidateSet('published', 'edited', 'deleted', 'unpublished', 'manual')]
    [string]$Action = 'manual'
)
$ErrorActionPreference = 'Stop'
$config = Get-Content -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) site.json) -Raw | ConvertFrom-Json
$knownRepositories = @($config.modules | ForEach-Object { ([uri]$_.repository).AbsolutePath.Trim('/') })
if ($SourceRepository -notin $knownRepositories) {
    throw 'The source repository is not a configured documentation module.'
}
if ($PSCmdlet.ShouldProcess('trackd/web', "Refresh release notes for $SourceRepository ($Action)")) {
    if (-not $env:DOCS_UPDATE_TOKEN) {
        throw 'Configure DOCS_UPDATE_TOKEN with Contents write for trackd/web.'
    }
    $payload = @{
        event_type = 'release-notes'
        client_payload = @{
            repository = $SourceRepository
            tag = $Tag
            action = $Action
        }
    } | ConvertTo-Json -Depth 4
    Invoke-RestMethod -Method Post -Uri https://api.github.com/repos/trackd/web/dispatches -Headers @{
        Authorization = "Bearer $env:DOCS_UPDATE_TOKEN"
        Accept = 'application/vnd.github+json'
    } -ContentType application/json -Body $payload | Out-Null
}
