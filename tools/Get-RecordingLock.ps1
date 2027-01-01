<#
.SYNOPSIS
Resolves shared runtime locks and a module's own package locks.
.DESCRIPTION
Combines the shared runtime pin with the selected module's exact package inventory.
Independent modules can pin different dependency versions in separate runs.
.PARAMETER Module
Input directory identity, or all to combine the registered modules.
.PARAMETER SiteRoot
Website checkout containing input/runtime.lock.json.
.PARAMETER ModuleLockPath
Optional replacement lock for the selected module.
.EXAMPLE
./tools/Get-RecordingLock.ps1 -Module Sixel
.EXAMPLE
./tools/Get-RecordingLock.ps1 -Module all
.OUTPUTS
One runtime lock with only the required package inventory.
.NOTES
Does not download, install or execute any package.
#>
[CmdletBinding()]
param([string]$Module = 'all', [string]$SiteRoot = (Split-Path $PSScriptRoot -Parent), [string]$ModuleLockPath)
if ($ModuleLockPath -and $Module -eq 'all') { throw 'A replacement lock requires one module.' }
$ErrorActionPreference = 'Stop'
$lock = Get-Content -LiteralPath (Join-Path $SiteRoot input/runtime.lock.json) -Raw | ConvertFrom-Json
$directories = if ($Module -eq 'all') {
    Get-ChildItem -LiteralPath (Join-Path $SiteRoot input) -Directory | Where-Object { Test-Path (Join-Path $_.FullName module.json) }
}
else {
    if ($Module -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$') { throw 'Invalid module lock identity.' }
    Get-Item -LiteralPath (Join-Path $SiteRoot "input/$Module")
}
$packages = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($directory in $directories) {
    $lockPath = if ($ModuleLockPath) { $ModuleLockPath } else { Join-Path $directory.FullName module.lock.json }
    if ($Module -eq 'all' -and !(Test-Path -LiteralPath $lockPath) -and
        (Get-Content -LiteralPath (Join-Path $directory.FullName module.json) -Raw | ConvertFrom-Json).firstVersion) {
        continue
    }
    $moduleLock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json
    if ($moduleLock.version -ne 1) { throw 'Unsupported module input lock.' }
    foreach ($package in $moduleLock.packages) {
        if ($packages.ContainsKey($package.slug) -and ($packages[$package.slug] | ConvertTo-Json -Compress) -cne ($package | ConvertTo-Json -Compress)) {
            throw "Conflicting locked dependency: $($package.slug). Record these modules independently."
        }
        $packages[$package.slug] = $package
    }
}
$lock | Add-Member -NotePropertyName packages -NotePropertyValue @($packages.Values | Sort-Object slug) -Force
$lock
