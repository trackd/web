[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module fullscreen -RequiredVersion 0.5.0
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
$paths = Show-FileManager -Path ./source -PassThru
if (@($paths).Count -ne 2) { throw 'Expected two marked file paths.' }
$paths | ForEach-Object { Get-Item -LiteralPath $_ } | Select-Object Name,Length
Start-Sleep -Seconds 1
