[CmdletBinding()]
param()

if (@($paths).Count -ne 2) {
    throw 'Expected two marked file paths.'
}
$paths | ForEach-Object { Get-Item -LiteralPath $_ } | Select-Object Name, Length
