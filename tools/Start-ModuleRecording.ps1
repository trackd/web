<#
.SYNOPSIS
Starts independent GitHub Actions recording runs for selected modules.
.DESCRIPTION
Dispatches one Record module workflow per selected module. Changes limited to
module examples refresh only those modules. Shared changes refresh all modules.
.PARAMETER Module
Configured module name, or all.
.PARAMETER CommandName
Optional exported command in one selected module.
.PARAMETER BeforeCommit
Previous push commit; empty for manual and release dispatches.
.EXAMPLE
./tools/Start-ModuleRecording.ps1 -Module Fullscreen -CommandName Show-SystemMonitor -WhatIf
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
    [string]$BeforeCommit
)
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$config = Get-Content -LiteralPath (Join-Path $siteRoot site.json) -Raw | ConvertFrom-Json
if ($Module -ne 'all' -and $Module -notin $config.modules.slug) {
    throw 'Choose a configured Gallery module.'
}
if ($Module -ne 'all') {
    $selectedModule = $config.modules | Where-Object slug -EQ $Module
    if ($selectedModule.documentationId) {
        $Module = $selectedModule.documentationId
    }
}
if ($CommandName) {
    if ($Module -eq 'all') {
        throw 'Select one module when refreshing a command.'
    }
    $plan = Get-Content -LiteralPath (Join-Path $siteRoot "examples/$Module/plan.json") -Raw | ConvertFrom-Json
    if ($CommandName -notin $plan.modules[0].cmdlets.name) {
        throw 'Choose an exported command in the selected module.'
    }
}
$modules = if ($Module -eq 'all') {
    @($config.modules | ForEach-Object { if ($_.documentationId) { $_.documentationId } else { $_.slug } })
}
else {
    $selectedModule = $config.modules | Where-Object slug -EQ $Module
    @($(if ($selectedModule.documentationId) { $selectedModule.documentationId } else { $selectedModule.slug }))
}
if ($Module -eq 'all' -and $BeforeCommit -and $BeforeCommit -notmatch '^0+$') {
    if ($BeforeCommit -notmatch '^[a-fA-F0-9]{40,64}$') {
        throw 'Invalid push base commit.'
    }
    $paths = & git -C $siteRoot diff --name-only $BeforeCommit HEAD
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not inspect the changed recording inputs.'
    }
    $shared = @($paths | Where-Object { $_ -notmatch '^examples/([^/]+)/' })
    if ($shared.Count -eq 0) {
        $changed = @($paths | ForEach-Object { ($_ -split '/')[1] } | Sort-Object -Unique)
        $modules = @($modules | Where-Object { $_ -in $changed })
    }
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
        Invoke-RestMethod -Method Post -Uri "https://api.github.com/repos/$env:GITHUB_REPOSITORY/actions/workflows/record-module.yml/dispatches" -Headers @{
            Authorization = "Bearer $env:GH_TOKEN"
            Accept = 'application/vnd.github+json'
            'X-GitHub-Api-Version' = '2022-11-28'
        } -ContentType application/json -Body $requestBody | Out-Null
        Write-Output "Dispatched $moduleName$(if ($CommandName) { " / $CommandName" })"
    }
}
