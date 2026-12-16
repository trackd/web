<#
.SYNOPSIS
Restores the Pages artifact from the last successful production deployment.
.DESCRIPTION
Uses deployment status links to select the exact workflow run, rather than a
newer preview or failed build. Requires read access to deployments and artifacts.
.PARAMETER Destination
New directory for the published site.
.PARAMETER RepositoryName
GitHub owner/repository; defaults to the current Actions repository.
.PARAMETER SelectOnly
Select the deployed run and write its ID for an exact Actions cache lookup.
.PARAMETER BaselinePath
Previously selected provenance to download when the cache is unavailable.
.EXAMPLE
./tools/Restore-PublishedSite.ps1 -Destination .local/release-refresh/site -RepositoryName trackd/web
.EXAMPLE
./tools/Restore-PublishedSite.ps1 -Destination .local/baseline/site
.OUTPUTS
The restored site path. Baseline provenance is saved beside it.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Destination,
    [ValidatePattern('^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$')]
    [string]$RepositoryName = $env:GITHUB_REPOSITORY,
    [switch]$SelectOnly,
    [string]$BaselinePath
)
$ErrorActionPreference = 'Stop'
if (-not $RepositoryName) { throw 'Supply RepositoryName or GITHUB_REPOSITORY.' }
$destinationPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if (Test-Path -LiteralPath $destinationPath) { throw 'Choose a new site destination.' }
function Get-GitHubJson {
    param([string]$Endpoint)
    $result = & gh api $Endpoint
    if ($LASTEXITCODE -ne 0) { throw "GitHub read failed: $Endpoint" }
    $result | ConvertFrom-Json -Depth 40
}
$baseline = $null
if ($BaselinePath) {
    $baseline = Get-Content -LiteralPath $BaselinePath -Raw | ConvertFrom-Json -AsHashtable
    if ([string]$baseline.runId -notmatch '^\d+$') { throw 'Invalid baseline run ID.' }
}
else {
    $deployments = @(Get-GitHubJson "repos/$RepositoryName/deployments?environment=github-pages&per_page=100")
    foreach ($deployment in $deployments) {
        $statuses = @(Get-GitHubJson "repos/$RepositoryName/deployments/$($deployment.id)/statuses")
        $success = $statuses | Where-Object state -EQ success | Select-Object -First 1
        if (-not $success) { continue }
        $pattern = '^https://github\.com/' + [regex]::Escape($RepositoryName) + '/actions/runs/(\d+)/'
        if ($success.log_url -notmatch $pattern) { throw 'Production deployment has no trusted workflow-run link.' }
        $runId = $Matches[1]
        $run = Get-GitHubJson "repos/$RepositoryName/actions/runs/$runId"
        if ($run.head_branch -ne 'main' -or $run.head_sha -ne $deployment.sha -or $run.conclusion -ne 'success') { continue }
        $artifacts = Get-GitHubJson "repos/$RepositoryName/actions/runs/$runId/artifacts?per_page=100"
        $artifact = $artifacts.artifacts | Where-Object name -CEQ github-pages | Select-Object -First 1
        # A successful no-change refresh has no Pages artifact and did not publish.
        if (-not $artifact) { continue }
        $baseline = @{
            deploymentId = $deployment.id
            runId = $runId
            commit = $deployment.sha
        }
        break
    }
    if (-not $baseline) { throw 'No successful production Pages deployment was found.' }
}
$workingPath = Split-Path $destinationPath -Parent
[void][IO.Directory]::CreateDirectory($workingPath)
$baseline | ConvertTo-Json | Set-Content (Join-Path $workingPath baseline.json) -Encoding utf8NoBOM
if ($SelectOnly.IsPresent) {
    if ($env:GITHUB_OUTPUT) { "runId=$($baseline.runId)" >> $env:GITHUB_OUTPUT }
    return
}
$archivePath = Join-Path $workingPath ('pages-artifact-' + [guid]::NewGuid().ToString('N'))
& gh run download $baseline.runId --repo $RepositoryName --name github-pages --dir $archivePath
if ($LASTEXITCODE -ne 0) { throw 'Could not download the deployed Pages artifact.' }
$tarPath = Join-Path $archivePath artifact.tar
if (-not (Test-Path -LiteralPath $tarPath)) { throw 'Pages artifact has no artifact.tar.' }
$stream = [IO.File]::OpenRead($tarPath)
$reader = [System.Formats.Tar.TarReader]::new($stream)
try {
    while ($entry = $reader.GetNextEntry()) {
        $target = [IO.Path]::GetFullPath($entry.Name, $destinationPath)
        if ($target -ne $destinationPath -and -not $target.StartsWith($destinationPath + [IO.Path]::DirectorySeparatorChar, [StringComparison]::Ordinal)) {
            throw 'Pages archive path escapes the site.'
        }
        if ($entry.EntryType -notin @([System.Formats.Tar.TarEntryType]::Directory, [System.Formats.Tar.TarEntryType]::RegularFile, [System.Formats.Tar.TarEntryType]::V7RegularFile)) {
            throw 'Pages archive contains an unsupported file type.'
        }
    }
}
finally {
    $reader.Dispose()
    $stream.Dispose()
}
[void][IO.Directory]::CreateDirectory($destinationPath)
[System.Formats.Tar.TarFile]::ExtractToDirectory($tarPath, $destinationPath, $false)
$baseline | ConvertTo-Json | Set-Content (Join-Path $workingPath baseline.json) -Encoding utf8NoBOM
Write-Output $destinationPath
