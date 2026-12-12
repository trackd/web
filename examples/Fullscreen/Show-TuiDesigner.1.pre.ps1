[CmdletBinding()]
param()

. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$folder = Join-Path $PSScriptRoot '.fixtures'
New-Item $folder -ItemType Directory -Force | Out-Null
foreach ($name in @('designer.tui.json', 'designer.tui.ps1')) {
    $path = Join-Path $folder $name
    if (Test-Path -LiteralPath $path) {
        Remove-Item -LiteralPath $path
    }
}
$signals = Join-Path $PSScriptRoot '.signals'
[void][IO.Directory]::CreateDirectory($signals)
Get-ChildItem -LiteralPath $signals -File | Remove-Item -Force
$ErrorActionPreference = 'Stop'
[void][IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot '.signals'))
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
$path = Join-Path $PSScriptRoot '.fixtures/designer.tui.json'
$layout = New-TuiDefinition -Title 'Atlas deployment' -State @{ name = 'Demo operator' }
$initialCount = @($layout.Root.Children).Count
