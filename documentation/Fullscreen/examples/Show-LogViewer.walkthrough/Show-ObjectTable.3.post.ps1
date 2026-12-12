[CmdletBinding()]
param()

$folder = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '.fixtures/long'))
$expected = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '.fixtures/long'))
if ($folder -ne $expected) {
    throw 'Unexpected fixture cleanup path.'
}
if (Test-Path -LiteralPath $folder) {
    Remove-Item -LiteralPath $folder -Recurse -Force
}
