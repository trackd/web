<#
.SYNOPSIS
Starts independent GitHub Actions recording runs for selected modules.
.DESCRIPTION
Dispatches one Record module workflow per selected module. Changes limited to
module examples refresh only those modules. Shared recording inputs refresh all
modules. Packaging, site and editorial changes do not refresh recordings.
.PARAMETER Module
Configured module name, or all.
.PARAMETER CommandName
Optional exported command in one selected module.
.PARAMETER BeforeCommit
Previous push commit; empty for manual and release dispatches.
.PARAMETER Version
Optional exact Gallery release version for one module.
.EXAMPLE
./tools/Start-ModuleRecording.ps1 -Module fullscreen -CommandName Show-SystemMonitor -WhatIf
.EXAMPLE
./tools/Start-ModuleRecording.ps1 -Module all -WhatIf
.OUTPUTS
The modules dispatched. WhatIf performs no API writes.
.NOTES
Uses GH_TOKEN, GITHUB_REPOSITORY and GITHUB_REF_NAME from the runner environment.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Module = 'all',
    [string]$CommandName,
    [string]$BeforeCommit,
    [ValidatePattern('^$|^\d+\.\d+(?:\.\d+){0,2}(?:-[A-Za-z0-9][A-Za-z0-9.-]*)?$')]
    [string]$Version
)
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$config = & (Join-Path $PSScriptRoot Get-SiteConfiguration.ps1)
if ($Version -and ($Module -eq 'all' -or $CommandName)) {
    throw 'A release refresh requires one whole module.'
}
if ($CommandName) {
    if ($Module -eq 'all') {
        throw 'Select one module when refreshing a command.'
    }
    $plan = & (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $Module
    if ($plan.modules[0].cmdlets -and $CommandName -notin $plan.modules[0].cmdlets.name) {
        throw 'Choose an exported command in the selected module.'
    }
}
$modules = if ($Module -eq 'all') {
    @($config.modules | ForEach-Object { if ($_.documentationId) { $_.documentationId } else { $_.slug } })
}
else {
    $selectedPlan = & (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $Module
    @($selectedPlan.modules[0].slug)
}
if ($Module -eq 'all' -and $BeforeCommit -and $BeforeCommit -notmatch '^0+$') {
    if ($BeforeCommit -notmatch '^[a-fA-F0-9]{40,64}$') {
        throw 'Invalid push base commit.'
    }
    $paths = & git -C $siteRoot diff --name-only $BeforeCommit HEAD
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not inspect the changed recording inputs.'
    }
    $paths = @($paths | Where-Object {
        $_ -cmatch '^input/' -and
        $_ -cne 'input/runtime.lock.json' -and
        $_ -cnotmatch '(?:/README\.md$|\.example\.json$)' -and
        (& (Join-Path $PSScriptRoot Test-RecordingInputChange.ps1) -SiteRoot $siteRoot -Path $_ -BeforeCommit $BeforeCommit)
    })
    $shared = @($paths | Where-Object { $_ -ceq 'input/defaults.json' -or $_ -clike 'input/shared-presentation/*' })
    if ($shared.Count -eq 0) {
        $changed = @($paths | ForEach-Object { ($_ -split '/')[1] } | Sort-Object -Unique)
        $modules = @($modules | Where-Object { $_ -in $changed })
        # A single existing primary playbook can use the command refresh
        # path. New examples, shared files and multi-command edits need the
        # entire module so that new associations and dependencies are included.
        if ($paths.Count -eq 1 -and $modules.Count -eq 1 -and -not $CommandName -and
            $paths[0] -cmatch '^input/[^/]+/examples/([A-Za-z][A-Za-z0-9]*(?:-[A-Za-z0-9]+)?)\.json$') {
            $candidate = $Matches[1]
            $registration = $config.modules | Where-Object { ($_.documentationId ?? $_.slug) -ieq $modules[0] }
            $indexPath = Join-Path $siteRoot "$($registration.documentationPath)/rewind-docs.json"
            if ((Test-Path -LiteralPath $indexPath) -and (Test-Path -LiteralPath (Join-Path $siteRoot $paths[0]))) {
                $index = Get-Content -LiteralPath $indexPath -Raw | ConvertFrom-Json
                $primary = $index.commands | Where-Object name -CEQ $candidate
                $example = $index.recordings | Where-Object id -CEQ $primary.primary
                $book = Get-Content -LiteralPath (Join-Path $siteRoot $paths[0]) -Raw | ConvertFrom-Json
                if ($example.playbook -ceq "$candidate.json" -and $book.documentation -and
                    ($book.documentation.id ?? $candidate) -ceq $example.id -and
                    $book.documentation.primary -ne $false -and -not $book.commands) {
                    $CommandName = $candidate
                }
            }
        }
    }
}
if ($modules.Count -eq 0) {
    Write-Output 'No recording inputs changed; skipping recording refresh.'
}
foreach ($moduleName in $modules) {
    if ($PSCmdlet.ShouldProcess("$env:GITHUB_REPOSITORY / $moduleName / $CommandName", 'Dispatch Record module workflow')) {
        if (-not $env:GH_TOKEN -or -not $env:GITHUB_REPOSITORY -or -not $env:GITHUB_REF_NAME) {
            throw 'GitHub dispatch requires the runner token, repository and branch environment.'
        }
        $requestBody = @{
            ref = $env:GITHUB_REF_NAME
            inputs = @{ module = $moduleName; command = $CommandName }
        } | ConvertTo-Json -Depth 4
        if ($Version) {
            $request = $requestBody | ConvertFrom-Json -AsHashtable
            $request.inputs.version = $Version
            $requestBody = $request | ConvertTo-Json -Depth 4
        }
        Invoke-RestMethod -Method Post -Uri "https://api.github.com/repos/$env:GITHUB_REPOSITORY/actions/workflows/record-module.yml/dispatches" -Headers @{
            Authorization = "Bearer $env:GH_TOKEN"
            Accept = 'application/vnd.github+json'
            'X-GitHub-Api-Version' = '2022-11-28'
        } -ContentType application/json -Body $requestBody | Out-Null
        Write-Output "Dispatched $moduleName$(if ($CommandName) { " / $CommandName" })"
    }
}
