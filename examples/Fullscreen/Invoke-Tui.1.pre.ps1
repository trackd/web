[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$signals = Join-Path $PSScriptRoot '.signals'
[void][IO.Directory]::CreateDirectory($signals)
Get-ChildItem -LiteralPath $signals -File | Remove-Item -Force
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
$signal = Join-Path $PSScriptRoot '.signals/clock-ready'
[void][IO.Directory]::CreateDirectory((Split-Path $signal -Parent))
Remove-Item -LiteralPath $signal -ErrorAction SilentlyContinue
$layout = New-TuiDefinition -Title 'Clock' -Root @{ Id = 'clock'; Type = 'Text'; Bind = 'now' }
