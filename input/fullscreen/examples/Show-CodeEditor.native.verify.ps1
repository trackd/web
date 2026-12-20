[CmdletBinding()]
param()

if ($result.Text -cne 'Get-ChildItem -LiteralPath' -or -not $result.Modified -or $result.WasSaved) {
    throw 'Native parameter completion did not return the expected edited text.'
}
