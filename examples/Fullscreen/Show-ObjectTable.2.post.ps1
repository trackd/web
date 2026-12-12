[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot '.fixtures/help-processes.json'
if (Test-Path -LiteralPath $path) {
    Remove-Item -LiteralPath $path
}
