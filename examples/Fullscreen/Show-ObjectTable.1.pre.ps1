[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$signals = Join-Path $PSScriptRoot '.signals'
[void][IO.Directory]::CreateDirectory($signals)
Get-ChildItem -LiteralPath $signals -File | Remove-Item -Force
$ErrorActionPreference = 'Stop'
[void][IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot '.signals'))
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
$items = @(
    [pscustomobject]@{ Name = 'api'; Environment = 'prod'; Count = 3 }
    [pscustomobject]@{ Name = 'worker'; Environment = 'test'; Count = 1 }
)
