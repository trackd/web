[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module fullscreen -RequiredVersion 0.5.0
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
Show-TuiDesigner -Path ./new-tool.tui.json
if (-not (Test-Path -LiteralPath ./new-tool.tui.json)) { throw 'Designer did not save its initial target.' }
$saved = Import-TuiDefinition -Path ./new-tool.tui.json
if (-not $saved.Root) { throw 'Saved designer document has no root.' }
Start-Sleep -Seconds 1
