[CmdletBinding()]
param()

. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$azureDemoPath = Join-Path $PSScriptRoot 'fixtures/azure-preview/Show-AzureDevOpsManager.ps1'
