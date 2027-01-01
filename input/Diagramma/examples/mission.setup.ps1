# Keep exports and edits inside this recording's disposable workspace.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$mission = Join-Path $env:REWIND_DOCS_WORKSPACE 'moon'
$null = New-Item -ItemType Directory -Path $mission -Force
Copy-Item -Path (Join-Path $env:REWIND_EXAMPLE_ROOT 'mission' '*') -Destination $mission
Set-Location -LiteralPath $mission
