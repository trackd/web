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
.EXAMPLE
./tools/Record-Module.ps1 -Module Sixel
.EXAMPLE
./tools/Record-Module.ps1 -Module Fullscreen -CommandName Out-Chart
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
    [string]$Version
)
$ErrorActionPreference = 'Stop'
if ($Version -and $CommandName) { throw 'A release update records the whole module.' }
$root = Split-Path $PSScriptRoot -Parent
$plan = & (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $Module
$identity = $plan.modules[0].slug
if ($Version) { & (Join-Path $PSScriptRoot Update-RecordingModule.ps1) -Module $identity -Version $Version | Out-Null }
$run = Join-Path $root ('.cache/recording/' + $identity + '/' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($run)
$bundle = Join-Path $run inputs
& (Join-Path $PSScriptRoot Initialize-RecordingInput.ps1) -Module $identity -Destination $bundle | Out-Host
& (Join-Path $PSScriptRoot Invoke-RecordingRefresh.ps1) -BundleRoot $bundle -Destination (Join-Path $run results) -Module $identity -CommandName $CommandName
Write-Output "Review evidence: $run"
