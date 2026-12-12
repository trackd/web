$ErrorActionPreference = 'Stop'
$azureCli = Get-Command az -CommandType Application -ErrorAction Stop | Select-Object -First 1
& $azureCli.Source account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798 --output none --only-show-errors 2>$null
if ($LASTEXITCODE -ne 0) {
    throw 'The Gallery cmdlet requires an Azure DevOps Azure CLI sign-in before recording. This preflight does not start browser authentication.'
}
