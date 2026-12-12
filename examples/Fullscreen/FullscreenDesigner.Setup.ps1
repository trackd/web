[CmdletBinding()]
param()
$folder = Join-Path $PSScriptRoot '.fixtures'
New-Item $folder -ItemType Directory -Force | Out-Null
foreach ($name in @('designer.tui.json','designer.tui.ps1')) {
    $path = Join-Path $folder $name
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
}

$signals = Join-Path $PSScriptRoot '.signals'
[void][IO.Directory]::CreateDirectory($signals)
Get-ChildItem -LiteralPath $signals -File | Remove-Item -Force
