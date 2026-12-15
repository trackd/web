<#
.SYNOPSIS
Resolves a module registration to a recording plan.
.DESCRIPTION
Derives the plan from a standalone module input: a curated showcase is
input/<identity>/examples/rewind.docs.json; without one, Rewind discovers the module's
help examples, with optional numbered overrides in that folder. Shared defaults
come from input/defaults.json.
.PARAMETER Module
Site slug or documentation identity of one registered module.
.PARAMETER SiteRoot
Directory containing site.json and input.
.EXAMPLE
./tools/Get-RecordingPlan.ps1 -Module TextMate
.EXAMPLE
./tools/Get-RecordingPlan.ps1 -Module fullscreen -SiteRoot .
.OUTPUTS
A version 1 recording plan with one module. No files are modified.
.NOTES
Optional registration fields: modulePath (relative to the restored module root),
dependencies (name to artifact path) and platforms.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Module,
    [string]$SiteRoot = (Split-Path $PSScriptRoot -Parent)
)
$ErrorActionPreference = 'Stop'
$config = & (Join-Path $PSScriptRoot Get-SiteConfiguration.ps1) -SiteRoot $SiteRoot -Module $Module
$registrations = @($config.modules | Where-Object { $_.slug -ieq $Module -or $_.documentationId -ieq $Module })
if ($registrations.Count -ne 1) {
    throw "Choose one registered module: $Module"
}
$registration = $registrations[0]
$identity = $registration.documentationId ?? $registration.slug
if ($identity -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$' -or $registration.package -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]*$') {
    throw 'Invalid module registration identity or package.'
}
$entry = [ordered]@{
    slug = $identity
    modulePath = $registration.modulePath ?? "$identity/$($registration.package).psd1"
}
$catalog = Join-Path $SiteRoot "input/$identity/examples/rewind.docs.json"
$examples = Join-Path $SiteRoot "input/$identity/examples"
$authored = @(Get-ChildItem -LiteralPath $examples -Filter '*.json' -File -ErrorAction SilentlyContinue | Where-Object { (Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json).documentation })
if ($authored.Count) {
    $entry.examplesPath = [IO.Path]::GetFullPath($examples)
    $entry.authoredCatalog = $true
}
elseif (Test-Path -LiteralPath $catalog) {
    $entry.manifestPath = [IO.Path]::GetFullPath($catalog)
}
else {
    $entry.examplesPath = [IO.Path]::GetFullPath((Join-Path $SiteRoot "input/$identity/examples"))
}
$defaults = Join-Path $SiteRoot input/defaults.json
$defaults = if (Test-Path -LiteralPath $defaults) { Get-Content -LiteralPath $defaults -Raw | ConvertFrom-Json }
if ($defaults.recordingProfilePath) {
    $entry.recordingProfilePath = $defaults.recordingProfilePath
}
$dependencies = [ordered]@{}
foreach ($property in @($defaults.dependencies.PSObject.Properties) + @($registration.dependencies.PSObject.Properties)) {
    if ($property) { $dependencies[$property.Name] = $property.Value }
}
if ($dependencies.Count) {
    $entry.dependencies = [pscustomobject]$dependencies
}
if ($registration.platforms) {
    $entry.platforms = @($registration.platforms)
}
[pscustomobject]@{ version = 1; modules = @([pscustomobject]$entry) }
