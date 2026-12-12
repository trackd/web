[CmdletBinding()]
param()

if (@($paths).Count -ne 2) {
    throw 'Expected two marked paths from the active source pane.'
}
$paths | ForEach-Object { Get-Item -LiteralPath $_ } | Select-Object Name, Length
