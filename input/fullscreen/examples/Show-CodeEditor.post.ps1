[CmdletBinding()]
param()

Set-Location -LiteralPath $PSScriptRoot
$fixtureRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '.fixtures'))
$fixturePath = [IO.Path]::GetFullPath((Join-Path $fixtureRoot 'deployment-report'))
if ([IO.Path]::GetDirectoryName($fixturePath) -ne $fixtureRoot) {
    throw 'Unexpected editor fixture cleanup path.'
}
if (Test-Path -LiteralPath $fixturePath) {
    Remove-Item -LiteralPath $fixturePath -Recurse -Force
}
