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
$index = Get-Content -LiteralPath (Join-Path $Path rewind-docs.json) -Raw | ConvertFrom-Json
if ($index.version -eq 3) {
    $files = @{}
    foreach ($file in $index.files) { $files[$file.path] = $file }
    foreach ($recording in $index.recordings) {
        $commands = @($index.commands | Where-Object { $recording.id -cin $_.examples } | ForEach-Object name)
        $recording | Add-Member -NotePropertyName commands -NotePropertyValue $commands
        $metadata = $recording.metadata
        if (-not $metadata.captureCast) { $metadata | Add-Member -NotePropertyName captureCast -NotePropertyValue ($recording.id + '.cast') }
        if ($null -eq $metadata.imageCount) { $metadata | Add-Member -NotePropertyName imageCount -NotePropertyValue 0 }
        if (-not $metadata.kind) { $metadata | Add-Member -NotePropertyName kind -NotePropertyValue 'cmdlet' }
        $file = $files['recordings/' + $metadata.cast]
        if (-not $file) { throw 'Recording media reference is not indexed.' }
        $metadata | Add-Member -NotePropertyName sha256 -NotePropertyValue $file.sha256
        $metadata | Add-Member -NotePropertyName exitCode -NotePropertyValue 0
        $metadata | Add-Member -NotePropertyName player -NotePropertyValue $(if ($metadata.cast.EndsWith('.rewind.zst', [StringComparison]::Ordinal)) { 'addon' } else { 'official' })
    }
}
$index
