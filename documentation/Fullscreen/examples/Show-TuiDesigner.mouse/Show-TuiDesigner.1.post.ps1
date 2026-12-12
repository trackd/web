[CmdletBinding()]
param()

foreach ($name in @('designer.tui.json', 'designer.tui.ps1')) {
    $path = Join-Path $PSScriptRoot ".fixtures/$name"
    if (Test-Path -LiteralPath $path) {
        Remove-Item -LiteralPath $path
    }
}
