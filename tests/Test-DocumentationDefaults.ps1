<#
.SYNOPSIS
Checks convention-based module registration and real documentation capture.
.DESCRIPTION
Exercises a module with help defaults, a numbered override and an external
fixture script through the production site controller and built Rewind module.
.PARAMETER RecorderRoot
Directory holding the built Rewind module to test.
.EXAMPLE
./tests/Test-DocumentationDefaults.ps1 -RecorderRoot ../Rewind/output
.EXAMPLE
Get-Help ./tests/Test-DocumentationDefaults.ps1 -Full
.OUTPUTS
A success message and the retained evidence directory.
.NOTES
Uses a local synthetic module; no downloads or publication.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$RecorderRoot)
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$schemaFile = @(Get-ChildItem -LiteralPath (Join-Path $RecorderRoot Rewind/schemas) -Filter package-v3.schema.json -File -Recurse)
if ($schemaFile.Count -ne 1) { throw 'Expected one Rewind v3 package schema.' }
$schema = Get-Content -LiteralPath $schemaFile[0].FullName -Raw | ConvertFrom-Json
$fields = $schema.properties.recordings.items.properties.metadata.properties
$defaults = Get-Content -LiteralPath (Join-Path $siteRoot tools/recording-defaults-v3.json) -Raw | ConvertFrom-Json
foreach ($field in $fields.PSObject.Properties) {
    if ($field.Value.PSObject.Properties['default'] -and
        (ConvertTo-Json -InputObject $field.Value.default -Compress) -cne (ConvertTo-Json -InputObject $defaults.($field.Name) -Compress)) {
        throw "Website default differs from the Rewind schema for $($field.Name)."
    }
}

$testRoot = Join-Path $siteRoot ('.local/defaults-' + [guid]::NewGuid().ToString('N'))
$moduleRoot = Join-Path $testRoot modules/docs-demo
$authorRoot = Join-Path $testRoot input/docs-demo/examples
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
    ConvertTo-Json -Depth 5 | Out-Null
& (Join-Path $PSScriptRoot Set-TestRegistration.ps1) -Root $testRoot -Module @(@{ slug = 'docs-demo'; package = 'DocsDemo' })
$presentationRoot = Join-Path $testRoot input/shared-presentation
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
    recordingProfilePath = '../input/shared-presentation/recording-profile.json'
    dependencies = @{ Presentation = '../input/shared-presentation' }
} | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $testRoot input/defaults.json)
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
$planPath = Join-Path $testRoot plan.json
$plan | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $planPath
$coverage = & (Join-Path $siteRoot tools/Invoke-SiteDocumentation.ps1) -PlanPath $planPath -ArtifactRoot (Join-Path $testRoot modules) -RecorderRoot $RecorderRoot -Destination (Join-Path $testRoot output) -RecordingPath (Join-Path $testRoot cache)
if ($coverage.Recordings -ne 3 -or $coverage.CommandsWithRecordings -ne 2) {
    throw 'The default and override were not both recorded.'
}
$discovery = Get-Content -LiteralPath (Join-Path $testRoot output/docs-demo/discovery.json) -Raw | ConvertFrom-Json
if (@($discovery.examples | Where-Object state -EQ Authored).Count -ne 1) {
    throw 'Numbered override was not selected.'
}
$castPath = Join-Path $testRoot cache/docs-demo/Get-DemoItem.2.cast
$events = Get-Recording -Path $castPath -AsEvent
if (($events.Data -join '') -notmatch 'Demo: Fixture value') {
    throw 'Fixture setup did not run in the recorded session.'
}
$plain = Get-Content (Join-Path $testRoot cache/docs-demo/Get-DemoItem.2.json) -Raw | ConvertFrom-Json
$status = Get-Content (Join-Path $testRoot cache/docs-demo/Get-DemoStatus.1.json) -Raw | ConvertFrom-Json
if ($plain.player -ne 'addon' -or -not $plain.bundle -or $status.player -ne 'addon' -or $status.imageCount -ne 0 -or -not $status.bundle) {
    throw 'Recorder-owned player selection was not retained.'
}
if (-not (Test-Path (Join-Path $testRoot "cache/docs-demo/$($plain.bundle)")) -or -not (Test-Path (Join-Path $testRoot "cache/docs-demo/$($status.bundle)"))) {
    throw 'Recorder-owned direct bundle was not prepared.'
}
if (-not (Test-RewindPackage -Path (Join-Path $testRoot output/docs-demo/package) -RequireComplete)) {
    throw 'The site did not export a complete package.'
}
if (Test-Path -LiteralPath (Join-Path $testRoot output/docs-demo/authored)) {
    throw 'The default workflow still requires a generated demo harness.'
}
$index = & (Join-Path $siteRoot tools/Read-DocumentationPackage.ps1) -Path $coverage.PackagePath
if ($index.id -cne 'docs-demo' -or $index.module.module -cne 'DocsDemo') {
    throw 'Site routing identity must remain separate from module identity.'
}
$cachePath = Join-Path $testRoot cache
$refreshed = & (Join-Path $siteRoot tools/Invoke-SiteDocumentation.ps1) -PlanPath $planPath -ArtifactRoot (Join-Path $testRoot modules) -RecorderRoot $RecorderRoot -Destination (Join-Path $testRoot refreshed) -RecordingPath $cachePath -CommandName Get-DemoItem
$after = & (Join-Path $siteRoot tools/Read-DocumentationPackage.ps1) -Path $refreshed.PackagePath
foreach ($beforeRecording in $index.recordings) {
    $afterRecording = @($after.recordings | Where-Object id -CEQ $beforeRecording.id)
    if ($afterRecording.Count -ne 1) {
        throw 'A command refresh dropped an existing recording.'
    }
    if ($beforeRecording.id -like 'Get-DemoStatus.*' -and ($beforeRecording.metadata.runId -cne $afterRecording[0].metadata.runId -or $beforeRecording.metadata.sha256 -cne $afterRecording[0].metadata.sha256)) {
        throw 'A command refresh changed an unselected recording.'
    }
    if ($beforeRecording.id -like 'Get-DemoItem.*' -and $beforeRecording.metadata.runId -ceq $afterRecording[0].metadata.runId) {
        throw 'The selected command was not recorded again.'
    }
}
if (-not (Test-RewindPackage -Path $refreshed.PackagePath -RequireComplete)) {
    throw 'Partial refresh did not retain a complete package.'
}
$plan.modules[0] | Add-Member -NotePropertyName manifestPath -NotePropertyValue $refreshed.CatalogPath
$plan | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $planPath
$catalogHash = (Get-FileHash -LiteralPath $refreshed.CatalogPath).Hash
$curated = & (Join-Path $siteRoot tools/Invoke-SiteDocumentation.ps1) -PlanPath $planPath -ArtifactRoot (Join-Path $testRoot modules) -RecorderRoot $RecorderRoot -Destination (Join-Path $testRoot curated)
if ($curated.Recordings -ne 3 -or (Get-FileHash -LiteralPath $refreshed.CatalogPath).Hash -cne $catalogHash -or (Test-Path (Join-Path $testRoot curated/docs-demo/authored))) {
    throw 'The curated path must consume the portable catalog without rewriting it.'
}
@{
    documentation = @{ title = 'Read the prepared value' }
    setupScriptPath = 'prepare.ps1'
    typingIntervalMilliseconds = 1
    steps = @(@{ command = 'Get-DemoItem -Name $demoName'; holdMilliseconds = 0; commandHoldMilliseconds = 0 })
} | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $authorRoot Get-DemoItem.json)
@{
    documentation = @{ title = 'Show a status line' }
    typingIntervalMilliseconds = 1
    steps = @(@{ command = 'Get-DemoStatus'; holdMilliseconds = 0; commandHoldMilliseconds = 0 })
} | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $authorRoot Get-DemoStatus.json)
$authoredPlan = & (Join-Path $siteRoot tools/Get-RecordingPlan.ps1) -Module docs-demo -SiteRoot $testRoot
if (-not $authoredPlan.modules[0].authoredCatalog -or $authoredPlan.modules[0].manifestPath) { throw 'Self-contained playbooks should prepare their catalog automatically.' }
$authoredPlan | ConvertTo-Json -Depth 10 | Set-Content $planPath
$authored = & (Join-Path $siteRoot tools/Invoke-SiteDocumentation.ps1) -PlanPath $planPath -ArtifactRoot (Join-Path $testRoot modules) -RecorderRoot $RecorderRoot -Destination (Join-Path $testRoot authored-output)
if ($authored.Recordings -ne 2 -or -not (Test-RewindPackage -Path $authored.PackagePath -RequireComplete)) { throw 'The normalized authoring route did not capture both commands.' }
Write-Output "PASS registration, help discovery, numbered override, normalized authoring, fixtures and validated capture: $testRoot"
