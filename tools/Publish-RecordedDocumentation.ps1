<#
.SYNOPSIS
Starts publication after validated recordings have been persisted.
.DESCRIPTION
Sends the documentation-recorded repository event. Explicit dispatch supports
recording jobs started with GITHUB_TOKEN without relying on implicit chaining.
It does not record examples or change credentials and permissions.
.PARAMETER RepositoryName
GitHub owner/repository. Defaults to the current Actions repository.
.EXAMPLE
./tools/Publish-RecordedDocumentation.ps1 -RepositoryName trackd/web -WhatIf
.EXAMPLE
./tools/Publish-RecordedDocumentation.ps1
.OUTPUTS
None. Throws when dispatch fails.
.NOTES
Uses GH_TOKEN from the environment; never puts credentials in arguments or output.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidatePattern('\A[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\z')]
    [string]$RepositoryName = $env:GITHUB_REPOSITORY
)
$ErrorActionPreference = 'Stop'
if (-not $RepositoryName) {
    throw 'Supply RepositoryName or GITHUB_REPOSITORY.'
}
if ($PSCmdlet.ShouldProcess($RepositoryName, 'Publish persisted documentation')) {
    if (-not $env:GH_TOKEN) {
        throw 'Publication dispatch requires GH_TOKEN.'
    }
    $requestBody = @{ event_type = 'documentation-recorded' } | ConvertTo-Json -Compress
    $null = Invoke-RestMethod -Method Post -Uri "https://api.github.com/repos/$RepositoryName/dispatches" -Headers @{
        Authorization = "Bearer $env:GH_TOKEN"
        Accept = 'application/vnd.github+json'
    } -ContentType 'application/json' -Body $requestBody
}
