[CmdletBinding()]
param()

. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop

$editorFixture = Join-Path $PSScriptRoot '.fixtures/deployment-report'
[void][IO.Directory]::CreateDirectory($editorFixture)
Copy-Item -Path (Join-Path $PSScriptRoot 'fixtures/CodeEditor/*') -Destination $editorFixture -Recurse
Set-Location -LiteralPath $editorFixture
