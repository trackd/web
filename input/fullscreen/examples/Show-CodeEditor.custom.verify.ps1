[CmdletBinding()]
param()

if ($result.Text -cne 'Get-DeploymentReport -Service Shipping' -or -not $result.Modified -or $result.WasSaved) {
    throw 'Custom argument completion did not return the selected service.'
}
