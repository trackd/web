<#
.SYNOPSIS
Checks whether a changed input can affect a recording.
.DESCRIPTION
Compares JSON inputs without presentation-only fields. Unknown fields and added
or removed files are treated as recording changes. No files are modified.
.PARAMETER SiteRoot
Website Git checkout.
.PARAMETER Path
Changed repository-relative input path.
.PARAMETER BeforeCommit
Previous push commit.
.EXAMPLE
./tools/Test-RecordingInputChange.ps1 -SiteRoot . -Path input/TextMate/module.json -BeforeCommit HEAD~1
.OUTPUTS
Boolean indicating whether recording inputs changed.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SiteRoot,
    [Parameter(Mandatory)][string]$Path,
    [Parameter(Mandatory)][string]$BeforeCommit
)
$ErrorActionPreference = 'Stop'
if (-not $Path.EndsWith('.json', [StringComparison]::Ordinal)) {
    return $true
}
$previousText = & git -C $SiteRoot show "${BeforeCommit}:$Path" 2>$null
$previousExists = $LASTEXITCODE -eq 0
$currentText = & git -C $SiteRoot show "HEAD:$Path" 2>$null
if (-not $previousExists -or $LASTEXITCODE -ne 0) {
    return $true
}
# Invalid JSON must reach the recording validators rather than being ignored.
try {
    $previous = [System.Text.Json.Nodes.JsonNode]::Parse(($previousText -join "`n"))
    $current = [System.Text.Json.Nodes.JsonNode]::Parse(($currentText -join "`n"))
    foreach ($document in $previous, $current) {
        if ($document -isnot [System.Text.Json.Nodes.JsonObject]) {
            return $true
        }
        if ($Path -cmatch '^input/[^/]+/module\.json$') {
            foreach ($name in 'name', 'tagline', 'description', 'repository', 'accent', 'order', 'quickStart', 'quickStartCommand', 'quickStartDescription', 'showcaseCommands', 'homepageRecording') {
                $null = $document.Remove($name)
            }
        }
        $documentation = $document['documentation']
        if ($documentation -is [System.Text.Json.Nodes.JsonObject]) {
            foreach ($name in 'title', 'useCase', 'whatToNotice', 'links', 'dataSource', 'primary') {
                $null = $documentation.Remove($name)
            }
            if ($documentation.Count -eq 0) {
                $null = $document.Remove('documentation')
            }
        }
    }
    return -not [System.Text.Json.Nodes.JsonNode]::DeepEquals($previous, $current)
}
catch {
    return $true
}
