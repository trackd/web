[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module fullscreen -RequiredVersion 0.5.0
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
Show-FileManager -Path ./source -Minimal -ShowHidden -SortBy Modified -Descending
Start-Sleep -Seconds 1
