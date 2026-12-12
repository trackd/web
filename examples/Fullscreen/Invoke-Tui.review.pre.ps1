[CmdletBinding()]
param()
. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$ErrorActionPreference = 'Stop'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
$folder = Join-Path $PSScriptRoot '.fixtures/long'
[void][IO.Directory]::CreateDirectory($folder)
Set-Location $folder
$PSDefaultParameterValues['Invoke-Tui:OnTick'] = {
    if (-not (Test-Path -LiteralPath (Join-Path $env:REWIND_SIGNAL_DIRECTORY 'signal-workflow-frame.ready'))) {
        Send-RewindSignal -Name 'workflow-frame'
    }
}
$heading = New-TuiControl TextBlock -Id heading -Text 'Deployment approval'
$name = New-TuiControl TextBox -Id name -Bind name
$greeting = New-TuiControl TextBlock -Id greeting -Bind name
$accept = New-TuiControl Button -Id accept -Text 'Approve'
$root = New-TuiControl VStack -Id root -Child @($heading, $name, $greeting, $accept)
$layout = New-TuiDefinition -Title 'Approval workflow' -Root $root -State @{ name = 'Ada' }
$layout | Export-TuiDefinition -Path ./approval.tui.json -Script:$false
$colors = (Get-FullscreenTheme Monokai).Colors
$colors.Accent = '#58d5e6'
