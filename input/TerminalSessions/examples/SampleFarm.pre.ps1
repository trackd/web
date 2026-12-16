[CmdletBinding()]
param()

. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
# Fictional RDS01/RDS02 sessions as real TerminalSessions objects; see fixtures/SampleFarm.ps1.
. (Join-Path $PSScriptRoot 'fixtures/SampleFarm.ps1')
