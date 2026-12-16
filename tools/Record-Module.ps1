<#
.SYNOPSIS
Records a standalone module input and updates its versioned documentation output.
.DESCRIPTION
Restores locked inputs and runs Rewind's documentation workflow in an isolated
local run directory. Other module versions and authored inputs are preserved.
Does not commit, push or publish.
.PARAMETER Module
Module input directory identity or site slug.
.PARAMETER CommandName
Optional exported command to refresh; other recordings retain their captured bytes.
.PARAMETER Version
Optional published Gallery release to lock before recording the whole module.
.PARAMETER RunPath
Optional new directory for the restored inputs and recording results.
.EXAMPLE
./tools/Record-Module.ps1 -Module Sixel
.EXAMPLE
./tools/Record-Module.ps1 -Module fullscreen -CommandName Out-Chart
.EXAMPLE
./tools/Record-Module.ps1 -Module TextMate -Version 0.4.1
.OUTPUTS
Recording coverage and the local run directory, retained for review.
.NOTES
Requires the build tools and network access documented by Initialize-RecordingInput.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Module,
    [string]$CommandName,
    [string]$Version,
    [string]$RunPath
)
$ErrorActionPreference = 'Stop'
if ($Version -and $CommandName) { throw 'A release update records the whole module.' }
$root = Split-Path $PSScriptRoot -Parent
$plan = & (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $Module
$identity = $plan.modules[0].slug
$run = if ($RunPath) {
    $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RunPath)
}
else {
    Join-Path $root ('.cache/recording/' + $identity + '/' + [guid]::NewGuid().ToString('N'))
}
if (Test-Path -LiteralPath $run) { throw 'Choose a new recording run directory.' }
[void][IO.Directory]::CreateDirectory($run)
Write-Verbose "Recording in $run"
$releaseLock = if ($Version) {
    $stagedLock = Join-Path $run module.lock.json
    & (Join-Path $PSScriptRoot Update-RecordingModule.ps1) -Module $identity -Version $Version -OutputPath $stagedLock | Out-Null
    $stagedLock
}
$bundle = Join-Path $run inputs
& (Join-Path $PSScriptRoot Initialize-RecordingInput.ps1) -Module $identity -Destination $bundle -ModuleLockPath $releaseLock | Out-Host
& (Join-Path $PSScriptRoot Invoke-RecordingRefresh.ps1) -BundleRoot $bundle -Destination (Join-Path $run results) -Module $identity -CommandName $CommandName -Version $Version
if ($releaseLock) {
    $siteModule = (& (Join-Path $PSScriptRoot Get-SiteConfiguration.ps1) -Module $identity).modules[0]
    if ((Split-Path $siteModule.documentationPath -Leaf) -ceq $Version) {
        Copy-Item -LiteralPath (Join-Path $bundle "input/$identity/module.lock.json") -Destination (Join-Path $root "input/$identity/module.lock.json")
    }
}
Write-Output "Review evidence: $run"
