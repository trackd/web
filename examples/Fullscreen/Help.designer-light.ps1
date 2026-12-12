[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module fullscreen -RequiredVersion 0.5.0
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
New-TuiDefinition -Title 'Editable tool' | Export-TuiDefinition -Path ./editable-tool.tui.json -Script:$false -Force
Show-TuiDesigner -Path ./editable-tool.tui.json -Theme 'Light Modern'
$saved = Import-TuiDefinition -Path ./editable-tool.tui.json
if ($saved.Title -ne 'Editable tool') { throw 'Designer changed the saved document title.' }
Start-Sleep -Seconds 1
