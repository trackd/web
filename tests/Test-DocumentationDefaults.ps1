<#
.SYNOPSIS
Checks convention-based module registration and real documentation capture.
.DESCRIPTION
Exercises a module with help defaults, a numbered override and an external
fixture script through the production site controller and built Rewind module.
.PARAMETER RewindModule
Manifest of the built recorder to test.
.EXAMPLE
./tests/Test-DocumentationDefaults.ps1 -RewindModule ../Rewind/Rewind.psd1
.EXAMPLE
Get-Help ./tests/Test-DocumentationDefaults.ps1 -Full
.OUTPUTS
A success message and the retained evidence directory.
.NOTES
Uses a local synthetic module; no downloads or publication.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$RewindModule)
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$testRoot = Join-Path $siteRoot ('.local/defaults-' + [guid]::NewGuid().ToString('N'))
$moduleRoot = Join-Path $testRoot modules/DocsDemo
$authorRoot = Join-Path $testRoot examples/DocsDemo
[void][IO.Directory]::CreateDirectory($moduleRoot)
[void][IO.Directory]::CreateDirectory($authorRoot)
@'
function Get-DemoItem {
    <#
    .SYNOPSIS
    Shows a local example.
    .EXAMPLE
    Get-DemoItem -Name Default
    .EXAMPLE
    Get-DemoItem -Name Other
    #>
    param([string]$Name)
    "Demo: $Name"
}
Export-ModuleMember -Function Get-DemoItem
'@ | Set-Content -LiteralPath (Join-Path $moduleRoot DocsDemo.psm1)
"@{ RootModule = 'DocsDemo.psm1'; ModuleVersion = '1.0.0'; FunctionsToExport = @('Get-DemoItem') }" |
    Set-Content -LiteralPath (Join-Path $moduleRoot DocsDemo.psd1)
@{ modules = @(@{ slug = 'docs-demo'; documentationId = 'DocsDemo'; package = 'DocsDemo' }) } |
    ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $testRoot site.json)
'$demoName = ''Fixture value''' | Set-Content -LiteralPath (Join-Path $authorRoot prepare.ps1)
@{
    setupScriptPath = 'prepare.ps1'
    steps = @(@{ command = 'Get-DemoItem -Name $demoName'; holdMilliseconds = 50 })
} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $authorRoot Get-DemoItem.2.json)
$plan = & (Join-Path $siteRoot tools/Get-RecordingPlan.ps1) -Module docs-demo -SiteRoot $testRoot
if ($plan.modules[0].slug -cne 'DocsDemo' -or $plan.modules[0].modulePath -cne 'DocsDemo/DocsDemo.psd1') {
    throw 'Registration was not resolved to its documentation identity.'
}
$planPath = Join-Path $testRoot plan.json
$plan | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $planPath
$coverage = & (Join-Path $siteRoot tools/Invoke-SiteDocumentation.ps1) -PlanPath $planPath -ArtifactRoot (Join-Path $testRoot modules) -RewindModule $RewindModule -Destination (Join-Path $testRoot output)
if ($coverage.Recordings -ne 2 -or $coverage.CommandsWithRecordings -ne 1) {
    throw 'The default and override were not both recorded.'
}
$discovery = Get-Content -LiteralPath (Join-Path $testRoot output/DocsDemo/discovery.json) -Raw | ConvertFrom-Json
if (@($discovery.examples | Where-Object state -EQ Authored).Count -ne 1) {
    throw 'Numbered override was not selected.'
}
$castPath = Join-Path $testRoot output/DocsDemo/recordings/Get-DemoItem.2.cast
$events = Get-TerminalRecording -Path $castPath -AsEvent
if (($events.Data -join '') -notmatch 'Demo: Fixture value') {
    throw 'Fixture setup did not run in the recorded session.'
}
Write-Host "PASS registration, help discovery, numbered override, fixture and validated capture: $testRoot"
