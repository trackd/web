<#
.SYNOPSIS
Discovers missing documentation versions from GitHub releases.
.DESCRIPTION
Checks stable releases from the registered GitHub repositories starting at each
module's oldest documented version. Confirms exact versions on PowerShell Gallery
and dispatches one recording per idle module. Unavailable releases are checked again
on the next run. Uses the website repository's GitHub Actions token.
.PARAMETER SiteRoot
Website checkout containing the module registrations and locks.
.EXAMPLE
./tools/Find-ModuleRelease.ps1 -WhatIf
Reports eligible releases without querying or dispatching Actions runs.
.OUTPUTS
The module and version selected for recording.
#>
[CmdletBinding(SupportsShouldProcess)]
param([string]$SiteRoot = (Split-Path $PSScriptRoot -Parent))

$ErrorActionPreference = 'Stop'

function ConvertTo-ComparableVersion {
    param([version]$Version)

    [version]::new($Version.Major, $Version.Minor, [Math]::Max(0, $Version.Build), [Math]::Max(0, $Version.Revision))
}

function Get-ReleasePage {
    param([string]$RepositoryPath, [int]$Page)

    $address = "https://api.github.com/repos/$RepositoryPath/releases?per_page=100&page=$Page"
    try {
        Invoke-RestMethod -Uri $address -Headers $githubHeaders -TimeoutSec 15
    }
    catch [Microsoft.PowerShell.Commands.HttpResponseException] {
        $response = $_.Exception.Response
        if ([int]$response.StatusCode -ne 429) { throw }
        $retry = $response.Headers.RetryAfter
        $delay = if ($retry.Delta) { $retry.Delta.TotalSeconds }
        elseif ($retry.Date) { ($retry.Date - [DateTimeOffset]::UtcNow).TotalSeconds }
        else { 1 }
        if ($delay -gt 10) { throw }
        Start-Sleep -Seconds ([Math]::Max(0, $delay))
        Invoke-RestMethod -Uri $address -Headers $githubHeaders -TimeoutSec 15
    }
}

$modules = (& (Join-Path $PSScriptRoot Get-SiteConfiguration.ps1) -SiteRoot $SiteRoot -IncludePending).modules |
    Where-Object { $_.version -or $_.firstVersion }
$githubHeaders = @{ Accept = 'application/vnd.github+json' }
if ($env:GH_TOKEN) { $githubHeaders.Authorization = "Bearer $env:GH_TOKEN" }
$candidates = foreach ($module in $modules) {
    if ($module.repository -notmatch '^https://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/?$') {
        Write-Warning "Invalid GitHub repository for $($module.slug)."
        continue
    }
    $repositoryPath = $Matches[1]
    $identity = $module.documentationId ?? $module.slug
    $oldestPath = (@($module.documentationPath) + $module.documentationVersions)[-1]
    $minimum = $module.firstVersion ?? ((Split-Path $oldestPath -Leaf) -split '-', 2)[0]
    $oldestVersion = ConvertTo-ComparableVersion $minimum
    try {
        $tags = for ($page = 1; ; $page++) {
            $releases = Get-ReleasePage -RepositoryPath $repositoryPath -Page $page
            $releases | Where-Object { $_.published_at -and -not $_.draft -and -not $_.prerelease } | ForEach-Object { $_.tag_name }
            if ($releases.Count -lt 100) { break }
        }
    }
    catch {
        Write-Warning "Could not check GitHub releases for $identity. $($_.Exception.Message)"
        continue
    }
    $versions = $tags | Where-Object { $_ -match '^v?\d+(?:\.\d+){1,3}$' } |
        ForEach-Object { $_ -replace '^v' } | Sort-Object -Property { ConvertTo-ComparableVersion $_ } -Unique
    foreach ($version in $versions) {
        if ((ConvertTo-ComparableVersion $version) -lt $oldestVersion) { continue }
        $packagePath = Join-Path $SiteRoot "output/modules/$identity/$version/rewind-docs.json"
        if (Test-Path -LiteralPath $packagePath -PathType Leaf) { continue }
        [pscustomobject]@{ Module = $identity; Version = $version; Package = $module.package }
    }
}

if (-not $candidates) {
    Write-Verbose 'No missing stable release recordings.'
    return
}

$runs = @()
if (-not $WhatIfPreference) {
    if (-not $env:GH_TOKEN -or -not $env:GITHUB_REPOSITORY -or -not $env:GITHUB_REF_NAME) {
        throw 'Release discovery requires the runner token, repository and branch environment.'
    }
    $branchName = [uri]::EscapeDataString($env:GITHUB_REF_NAME)
    $response = Invoke-RestMethod -Uri "https://api.github.com/repos/$env:GITHUB_REPOSITORY/actions/workflows/record-module.yml/runs?branch=$branchName&per_page=100" -Headers @{
        Authorization = "Bearer $env:GH_TOKEN"
        Accept = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'
    }
    $runs = $response.workflow_runs
}

foreach ($group in ($candidates | Group-Object Module)) {
    $moduleTitle = "Record $($group.Name)"
    $matches = $runs | Where-Object {
        $_.status -ne 'completed' -and ($_.display_title -eq $moduleTitle -or $_.display_title.StartsWith("$moduleTitle ", [StringComparison]::OrdinalIgnoreCase))
    }
    if ($matches) {
        Write-Verbose "Recording already queued or running for $($group.Name)."
        continue
    }
    # Try unattempted releases first so an old playbook failure cannot block a newer release.
    $ordered = $group.Group | Sort-Object -Stable -Property {
        $title = "$moduleTitle @ $($_.Version)"
        $priorRun = $runs | Where-Object display_title -EQ $title | Select-Object -First 1
        [long]$priorRun.id
    }
    foreach ($candidate in $ordered) {
        try {
            $package = Find-PSResource -Name $candidate.Package -Version "[$($candidate.Version)]" -Repository PSGallery
        }
        catch {
            $package = $null
        }
        if (-not $package) {
            Write-Verbose "$($candidate.Module) $($candidate.Version) is unavailable from PowerShell Gallery. It will be checked again."
            continue
        }
        if ($PSCmdlet.ShouldProcess("$($candidate.Module) $($candidate.Version)", 'Dispatch Record module workflow')) {
            & (Join-Path $PSScriptRoot Start-ModuleRecording.ps1) -Module $candidate.Module -Version $candidate.Version | Write-Verbose
        }
        $candidate | Select-Object Module, Version
        break
    }
}
