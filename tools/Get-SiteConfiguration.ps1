<#
.SYNOPSIS
Reads site settings and independently registered module inputs.
.DESCRIPTION
Discovers module.json files under input and versioned packages under output/modules.
No global module list or manually maintained archive list is required.
.PARAMETER SiteRoot
Website checkout containing site.json and input.
.PARAMETER ModuleName
Optional input identity to read independently, without loading other registrations.
.PARAMETER IncludePending
Include registrations waiting for their first Gallery release in discovery.
.EXAMPLE
./tools/Get-SiteConfiguration.ps1
.EXAMPLE
./tools/Get-SiteConfiguration.ps1 -SiteRoot ./checkout
.OUTPUTS
Site configuration with resolved module registrations and package paths.
.NOTES
Reads metadata only. Module code is not imported or executed.
#>
[CmdletBinding()]
param([string]$SiteRoot = (Split-Path $PSScriptRoot -Parent), [Alias('Module')][string]$ModuleName, [switch]$IncludePending)
$ErrorActionPreference = 'Stop'
$config = Get-Content -LiteralPath (Join-Path $SiteRoot site.json) -Raw | ConvertFrom-Json
$modules = foreach ($directory in Get-ChildItem -LiteralPath (Join-Path $SiteRoot input) -Directory | Sort-Object Name) {
    $definition = Join-Path $directory.FullName module.json
    if (-not (Test-Path -LiteralPath $definition)) { continue }
    try {
        $module = Get-Content -LiteralPath $definition -Raw | ConvertFrom-Json
    }
    catch {
        if ($ModuleName -and $directory.Name -ine $ModuleName) { continue }
        throw
    }
    if ($ModuleName -and $directory.Name -ine $ModuleName -and $module.slug -ine $ModuleName) { continue }
    $identity = $module.documentationId ?? $module.slug
    if ($identity -cne $directory.Name -or $identity -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$' -or $module.slug -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$') {
        throw "Module registration identity must match its input directory: $identity / $($directory.Name)."
    }
    $lockPath = Join-Path $directory.FullName module.lock.json
    if ($module.firstVersion -and !$ModuleName -and !$IncludePending.IsPresent -and
        !(Test-Path -LiteralPath $lockPath) -and !(Test-Path -LiteralPath (Join-Path $SiteRoot "output/modules/$identity"))) {
        continue
    }
    $lock = if (Test-Path -LiteralPath $lockPath) { Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json }
    $package = @($lock.packages | Where-Object slug -IEQ $identity)
    if ($lock -and ($lock.version -ne 1 -or $package.Count -ne 1 -or $package[0].name -ine $module.package)) {
        throw "Module lock differs from registration: $identity"
    }
    $module | Add-Member -NotePropertyName version -NotePropertyValue $(if ($package.Count) { $package[0].version }) -Force
    $module | Add-Member -NotePropertyName inputPath -NotePropertyValue "input/$identity" -Force
    $versions = @(Get-ChildItem -LiteralPath (Join-Path $SiteRoot "output/modules/$identity") -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName rewind-docs.json) } |
        Sort-Object @{
            Expression = {
                $parts = @(($_.Name -split '-')[0] -split '\.')
                while ($parts.Count -lt 4) { $parts += '0' }
                [version]($parts -join '.')
            }
            Descending = $true
        }, @{
            Expression = {
                $parts = $_.Name -split '-', 2
                [semver]('0.0.0' + $(if ($parts.Count -gt 1) { '-' + $parts[1] }))
            }
            Descending = $true
        })
    $current = if ($versions.Count) { "output/modules/$identity/$($versions[0].Name)" } else { "output/modules/$identity/$($module.version)" }
    $module | Add-Member -NotePropertyName documentationPath -NotePropertyValue $current -Force
    $module | Add-Member -NotePropertyName documentationVersions -NotePropertyValue @($versions | Select-Object -Skip 1 | ForEach-Object { "output/modules/$identity/$($_.Name)" }) -Force
    $module
}
if (@($modules.slug | Sort-Object -Unique).Count -ne @($modules).Count) { throw 'Duplicate module registration.' }
$config | Add-Member -NotePropertyName modules -NotePropertyValue @($modules | Sort-Object order, slug) -Force
$config
