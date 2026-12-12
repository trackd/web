[CmdletBinding()]
param()

. (Join-Path $PSScriptRoot 'presentation/Initialize.ps1')
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
