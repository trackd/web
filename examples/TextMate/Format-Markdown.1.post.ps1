[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
foreach ($name in @('.fixtures', '.signals')) {
    $target = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $name))
    if ([IO.Path]::GetDirectoryName($target) -ne $PSScriptRoot) {
        throw 'Fixture cleanup escaped its example root.'
    }
    if (Test-Path -LiteralPath $target) {
        Remove-Item -LiteralPath $target -Recurse -Force
    }
}
