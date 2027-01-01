<#
.SYNOPSIS
Reads a documentation index with derived playback fields for site tooling.
.DESCRIPTION
Resolves version 3 media references without loading or expanding source resources.
Does not modify the package or start a recorder.
.PARAMETER Path
Documentation package directory.
.EXAMPLE
./tools/Read-DocumentationPackage.ps1 -Path output/modules/fullscreen/0.5.0
.EXAMPLE
$package = ./tools/Read-DocumentationPackage.ps1 -Path ./package
.OUTPUTS
A documentation package index with derived playback metadata.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Path)
$ErrorActionPreference = 'Stop'
$index = Get-Content -LiteralPath (Join-Path $Path rewind-docs.json) -Raw | ConvertFrom-Json -AsHashtable -DateKind String -Depth 100
if ($index.format -ne 'rewind-docs' -or $index.version -ne 3 -or $index.captureStatus -cnotin @('Complete', 'Incomplete')) {
    throw 'Unsupported documentation package. Expected Rewind.Docs v3.'
}
$defaults = Get-Content -LiteralPath (Join-Path $PSScriptRoot recording-defaults-v3.json) -Raw | ConvertFrom-Json
$files = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
foreach ($file in $index.files) { $files.Add($file.path, $file) }
foreach ($recording in $index.recordings) {
    $commands = @($index.commands | Where-Object { $recording.id -cin $_.examples } | ForEach-Object name)
    $recording.commands = $commands
    $metadata = $recording.metadata
    if ($metadata.fingerprint -cnotmatch '^[a-f0-9]{64}$' -or $metadata.captureSha256 -cnotmatch '^[a-f0-9]{64}$') {
        throw 'Missing or invalid recording fingerprint or capture hash.'
    }
    if ($null -eq $metadata.captureCast) { $metadata.captureCast = $recording.id + '.cast' }
    foreach ($field in $defaults.PSObject.Properties) {
        if ($null -eq $metadata.($field.Name)) {
            $metadata[$field.Name] = $field.Value
        }
    }
    $metadata.Remove('bundle')
    if ($metadata.cast.EndsWith('.rewind.zst', [StringComparison]::Ordinal)) {
        $metadata.bundle = $metadata.cast
    }
    $file = $files['recordings/' + $metadata.cast]
    if (-not $file) { throw 'Recording media reference is not indexed.' }
    $metadata.sha256 = $file.sha256
    $metadata.exitCode = 0
    $metadata.moduleVersion = $index.module.version
    $metadata.outputFiles = @(
        [pscustomobject]@{ path = $metadata.cast; sha256 = $file.sha256 }
    )
    $metadata.player = if ($metadata.cast.EndsWith('.rewind.zst', [StringComparison]::Ordinal)) { 'addon' } else { 'official' }
}
$index
