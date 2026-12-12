[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module fullscreen -RequiredVersion 0.5.0
Show-GitHubManager -Repository PowerShell/PowerShell -View Issues -PageSize 25 -Minimal -Theme Monokai -ReadOnly
Start-Sleep -Seconds 1
