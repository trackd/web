<#
.SYNOPSIS
Demonstrates reviewed Fullscreen help with terminal mouse input.
.DESCRIPTION
Based on Show-ObjectTable help example 1. Replaces Get-Process with synthetic
objects prepared by the playbook setup hook. Menus and tabs use real SGR mouse
input; no browser mouse events or mocked application handlers are involved.
.EXAMPLE
Start-TerminalRecording -Path ./help-mouse.cast -PlaybookPath ./examples/showcases/fullscreen-help-mouse.playbook.json -Headless -RespondToTerminalQueries
.EXAMPLE
Get-Help Show-ObjectTable -Examples
.OUTPUTS
The chosen synthetic object and terminal output.
.NOTES
Optional Fullscreen 0.5.0 dependency. Run through its playbook so fixtures exist.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
[void][IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot '.signals'))
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module fullscreen -RequiredVersion 0.5.0
$items = Get-Content (Join-Path $PSScriptRoot '.fixtures/help-processes.json') -Raw | ConvertFrom-Json
$chosen = $items | Show-ObjectTable -Property ProcessName,Id,CPU,WorkingSet -PassThru -Title 'Help example: choose a process'
$chosen | Select-Object ProcessName,Id
[IO.File]::WriteAllText((Join-Path $PSScriptRoot '.signals/HELP_MOUSE_COMPLETE'), '')
Start-Sleep -Seconds 1
