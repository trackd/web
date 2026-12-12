<#
.SYNOPSIS
Resolves a module registration to a recording plan.
.DESCRIPTION
Keeps curated plans when present. Otherwise derives the artifact and optional
numbered example directory from site.json, without repeating a command inventory.
.PARAMETER Module
Site slug or documentation identity of one registered module.
.PARAMETER SiteRoot
Directory containing site.json and examples.
.EXAMPLE
./tools/Get-RecordingPlan.ps1 -Module TextMate
.EXAMPLE
./tools/Get-RecordingPlan.ps1 -Module fullscreen -SiteRoot .
.OUTPUTS
A version 1 recording plan. No files are modified.
.NOTES
Default examples are discovered from the restored module help during recording.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Module,
    [string]$SiteRoot = (Split-Path $PSScriptRoot -Parent)
)
$ErrorActionPreference = 'Stop'
$config = Get-Content -LiteralPath (Join-Path $SiteRoot site.json) -Raw | ConvertFrom-Json
$registrations = @($config.modules | Where-Object { $_.slug -ieq $Module -or $_.documentationId -ieq $Module })
if ($registrations.Count -ne 1) {
    throw "Choose one registered module: $Module"
}
$registration = $registrations[0]
$identity = if ($registration.documentationId) { $registration.documentationId } else { $registration.slug }
if ($identity -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$' -or $registration.package -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]*$') {
    throw 'Invalid module registration identity or package.'
}
$authorRoot = Join-Path $SiteRoot "examples/$identity"
$curatedPlan = Join-Path $authorRoot plan.json
if (Test-Path -LiteralPath $curatedPlan) {
    $plan = Get-Content -LiteralPath $curatedPlan -Raw | ConvertFrom-Json
    if ($plan.version -ne 1 -or @($plan.modules).Count -ne 1 -or $plan.modules[0].slug -ine $identity) {
        throw 'Curated plan disagrees with its module registration.'
    }
    $entry = $plan.modules[0]
    if ($entry.manifestPath) {
        $entry.manifestPath = [IO.Path]::GetFullPath($entry.manifestPath, $authorRoot)
    }
}
else {
    $entry = [pscustomobject]@{
        slug = $identity
        modulePath = "$identity/$($registration.package).psd1"
        examplesPath = $authorRoot
    }
}
$defaultsPath = Join-Path $SiteRoot recording-plan.json
if (Test-Path -LiteralPath $defaultsPath) {
    $defaults = Get-Content -LiteralPath $defaultsPath -Raw | ConvertFrom-Json
    if (-not $entry.PSObject.Properties['recordingProfilePath'] -and $defaults.recordingProfilePath) {
        $entry | Add-Member -NotePropertyName recordingProfilePath -NotePropertyValue $defaults.recordingProfilePath
    }
    $dependencies = [ordered]@{}
    foreach ($property in $defaults.dependencies.PSObject.Properties) {
        $dependencies[$property.Name] = $property.Value
    }
    foreach ($property in $entry.dependencies.PSObject.Properties) {
        $dependencies[$property.Name] = $property.Value
    }
    if ($dependencies.Count) {
        $entry | Add-Member -NotePropertyName dependencies -NotePropertyValue ([pscustomobject]$dependencies) -Force
    }
}
[pscustomobject]@{ version = 1; modules = @($entry) }
