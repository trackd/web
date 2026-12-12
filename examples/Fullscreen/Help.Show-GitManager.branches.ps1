[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module fullscreen -RequiredVersion 0.5.0
Show-GitManager -Path $env:FULLSCREEN_DOCS_GIT_REPO -View Branches -ReadOnly -Minimal -Theme @{ Base = 'Dark Modern'; Accent = '#58d5e6' }
Start-Sleep -Seconds 1
