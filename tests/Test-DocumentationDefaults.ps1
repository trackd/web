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
$moduleRoot = Join-Path $testRoot modules/docs-demo
$authorRoot = Join-Path $testRoot examples/docs-demo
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
function Get-DemoStatus {
    <#
    .SYNOPSIS
    Writes a host-owned status line.
    .EXAMPLE
    Get-DemoStatus
    #>
    [Console]::Write("`e[2$~`e[1$}Build ready`e[0$}")
}
Export-ModuleMember -Function Get-DemoItem, Get-DemoStatus
'@ | Set-Content -LiteralPath (Join-Path $moduleRoot DocsDemo.psm1)
"@{ RootModule = 'DocsDemo.psm1'; ModuleVersion = '1.0.0'; FunctionsToExport = @('Get-DemoItem','Get-DemoStatus') }" |
    Set-Content -LiteralPath (Join-Path $moduleRoot DocsDemo.psd1)
@{ modules = @(@{ slug = 'docs-demo'; package = 'DocsDemo' }) } |
    ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $testRoot site.json)
$presentationRoot = Join-Path $testRoot examples/presentation
[void][IO.Directory]::CreateDirectory($presentationRoot)
'# One shared fixture dependency.' | Set-Content (Join-Path $presentationRoot Initialize.ps1)
@{
    version = 1
    columns = 80
    rows = 24
} |
    ConvertTo-Json | Set-Content (Join-Path $presentationRoot recording-profile.json)
@{
    version = 1
    recordingProfilePath = '../examples/presentation/recording-profile.json'
    dependencies = @{ Presentation = '../examples/presentation' }
} | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $testRoot recording-plan.json)
'$demoName = ''Fixture value''' | Set-Content -LiteralPath (Join-Path $authorRoot prepare.ps1)
@{
    setupScriptPath = 'prepare.ps1'
    steps = @(@{ command = 'Get-DemoItem -Name $demoName'; holdMilliseconds = 50 })
} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $authorRoot Get-DemoItem.2.json)
$plan = & (Join-Path $siteRoot tools/Get-RecordingPlan.ps1) -Module docs-demo -SiteRoot $testRoot
if ($plan.modules[0].slug -cne 'docs-demo' -or $plan.modules[0].modulePath -cne 'docs-demo/DocsDemo.psd1') {
    throw 'Registration was not resolved to its documentation identity.'
}
if (-not $plan.modules[0].dependencies.Presentation -or -not $plan.modules[0].recordingProfilePath) {
    throw 'The module did not inherit shared recording defaults.'
}
# Exercise root-plan inheritance as well as Get-RecordingPlan's per-module result.
$plan | Add-Member -NotePropertyName dependencies -NotePropertyValue $plan.modules[0].dependencies
$plan | Add-Member -NotePropertyName recordingProfilePath -NotePropertyValue $plan.modules[0].recordingProfilePath
$plan.modules[0].PSObject.Properties.Remove('dependencies')
$plan.modules[0].PSObject.Properties.Remove('recordingProfilePath')
$planPath = Join-Path $testRoot plan.json
$plan | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $planPath
$coverage = & (Join-Path $siteRoot tools/Invoke-SiteDocumentation.ps1) -PlanPath $planPath -ArtifactRoot (Join-Path $testRoot modules) -RewindModule $RewindModule -Destination (Join-Path $testRoot output) -RecordingPath (Join-Path $testRoot cache)
if ($coverage.Recordings -ne 3 -or $coverage.CommandsWithRecordings -ne 2) {
    throw 'The default and override were not both recorded.'
}
$discovery = Get-Content -LiteralPath (Join-Path $testRoot output/docs-demo/discovery.json) -Raw | ConvertFrom-Json
if (@($discovery.examples | Where-Object state -EQ Authored).Count -ne 1) {
    throw 'Numbered override was not selected.'
}
$castPath = Join-Path $testRoot cache/docs-demo/Get-DemoItem.2.cast
$events = Get-TerminalRecording -Path $castPath -AsEvent
if (($events.Data -join '') -notmatch 'Demo: Fixture value') {
    throw 'Fixture setup did not run in the recorded session.'
}
$plain = Get-Content (Join-Path $testRoot cache/docs-demo/Get-DemoItem.2.json) -Raw | ConvertFrom-Json
$status = Get-Content (Join-Path $testRoot cache/docs-demo/Get-DemoStatus.1.json) -Raw | ConvertFrom-Json
if ($plain.player -ne 'official' -or $status.player -ne 'addon' -or $status.imageCount -ne 0 -or -not $status.bundle) {
    throw 'Recorder-owned player selection was not retained.'
}
if (-not (Test-Path (Join-Path $testRoot "cache/docs-demo/$($status.bundle)"))) {
    throw 'Recorder-owned direct bundle was not prepared.'
}
if (-not (Test-RewindDocumentation -Path (Join-Path $testRoot output/docs-demo/package) -RequireComplete)) {
    throw 'The site did not export a complete package.'
}
if (Test-Path -LiteralPath (Join-Path $testRoot output/docs-demo/authored)) {
    throw 'The default workflow still requires a generated demo harness.'
}
$index = Get-Content (Join-Path $coverage.PackagePath rewind-docs.json) -Raw | ConvertFrom-Json
if ($index.id -cne 'docs-demo' -or $index.module.module -cne 'DocsDemo') {
    throw 'Site routing identity must remain separate from module identity.'
}
$cachePath = Join-Path $testRoot cache
$refreshed = & (Join-Path $siteRoot tools/Invoke-SiteDocumentation.ps1) -PlanPath $planPath -ArtifactRoot (Join-Path $testRoot modules) -RewindModule $RewindModule -Destination (Join-Path $testRoot refreshed) -RecordingPath $cachePath -CommandName Get-DemoItem
$after = Get-Content (Join-Path $refreshed.PackagePath rewind-docs.json) -Raw | ConvertFrom-Json
foreach ($beforeRecording in $index.recordings) {
    $afterRecording = @($after.recordings | Where-Object id -CEQ $beforeRecording.id)
    if ($afterRecording.Count -ne 1) {
        throw 'A command refresh dropped an existing recording.'
    }
    if ($beforeRecording.id -like 'Get-DemoStatus.*' -and ($beforeRecording.metadata.runId -cne $afterRecording[0].metadata.runId -or $beforeRecording.sha256 -cne $afterRecording[0].sha256)) {
        throw 'A command refresh changed an unselected recording.'
    }
    if ($beforeRecording.id -like 'Get-DemoItem.*' -and $beforeRecording.metadata.runId -ceq $afterRecording[0].metadata.runId) {
        throw 'The selected command was not recorded again.'
    }
}
if (-not (Test-RewindDocumentation -Path $refreshed.PackagePath -RequireComplete)) {
    throw 'Partial refresh did not retain a complete package.'
}
$plan.modules[0] | Add-Member -NotePropertyName manifestPath -NotePropertyValue $refreshed.CatalogPath
$plan.modules[0].slug = 'DocsDemo'
$plan | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $planPath
$catalogHash = (Get-FileHash -LiteralPath $refreshed.CatalogPath).Hash
$curated = & (Join-Path $siteRoot tools/Invoke-SiteDocumentation.ps1) -PlanPath $planPath -ArtifactRoot (Join-Path $testRoot modules) -RewindModule $RewindModule -Destination (Join-Path $testRoot curated)
if ($curated.Recordings -ne 3 -or (Get-FileHash -LiteralPath $refreshed.CatalogPath).Hash -cne $catalogHash -or (Test-Path (Join-Path $testRoot curated/DocsDemo/authored))) {
    throw 'The curated path must consume the portable catalog without rewriting it.'
}
Write-Host "PASS registration, help discovery, numbered override, fixture and validated capture: $testRoot"
