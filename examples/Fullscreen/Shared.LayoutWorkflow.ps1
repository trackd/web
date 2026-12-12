[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module fullscreen -RequiredVersion 0.5.0
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
$signals = Join-Path $PSScriptRoot '.signals'
[void][IO.Directory]::CreateDirectory($signals)
Get-ChildItem $signals -Filter 'workflow-*' -File | Remove-Item -Force
$PSDefaultParameterValues['Invoke-Tui:OnTick'] = {
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot '.signals/workflow-frame'), '')
}
$steps = @(
    @{
        Name = 'Discover themes and reusable controls'
        Source = {
            Get-FullscreenTheme -Name Monokai,'Light*' | Select-Object Name
            Get-TuiControl -Name TextBlock,Button,VStack | Select-Object Name,Description
            (Get-TuiControl FTable).PropertyDetails | Select-Object -First 5 Name,Type,DefaultValue
            Get-TuiControl -Name '*View','*Monitor' | Select-Object Name
        }
    }
    @{
        Name = 'Compose a bound layout from native objects'
        Source = {
            $heading = New-TuiControl TextBlock -Id heading -Text 'Deployment approval'
            $name = New-TuiControl TextBox -Id name -Bind name
            $greeting = New-TuiControl TextBlock -Id greeting -Bind name
            $accept = New-TuiControl Button -Id accept -Text 'Approve'
            $root = New-TuiControl VStack -Id root -Child @($heading,$name,$greeting,$accept)
            $layout = New-TuiDefinition -Title 'Approval workflow' -Root $root -State @{ name = 'Ada' }
            $layout.Root.Children | Select-Object Id,Type,Text,Bind
        }
    }
    @{
        Name = 'Export, import FileInfo inputs and clone a definition'
        Source = {
            $layout | Export-TuiDefinition -Path ./approval.tui.psd1
            $companionHash = (Get-FileHash ./approval.tui.ps1).Hash
            $layout | Export-TuiDefinition -Path ./approval.tui.json -Script:$false
            $layout | Export-TuiDefinition -Path ./linked.ps1 -LinkedLayout
            $layout | Export-TuiDefinition -Path ./approval.tui.psd1 -Force -WhatIf
            $saved = $layout | Export-TuiDefinition -Path ./approval.tui.psd1 -Force -PassThru
            if ((Get-FileHash ./approval.tui.ps1).Hash -ne $companionHash) { throw 'Layout update changed the companion script.' }
            Get-ChildItem -Filter '*.tui.psd1' -File | Import-TuiDefinition | Select-Object Title,Version
            $generated = ./linked.ps1 -DefinitionOnly
            if ($generated.Title -ne 'Approval workflow') { throw 'Generated script did not load its linked layout.' }
            $imported = Import-TuiDefinition -Path ./approval.tui.json
            $copy = $imported | New-TuiDefinition
            $copy.Title = 'Independent copy'
            if ($imported.Title -eq $copy.Title) { throw 'Cloning mutated the original definition.' }
            [pscustomobject]@{ Original = $imported.Title; Copy = $copy.Title; CompanionPreserved = $true }
        }
    }
    @{
        Name = 'Run the saved layout and return a native object from a handler'
        Source = {
            $colors = (Get-FullscreenTheme Monokai).Colors
            $colors.Accent = '#58d5e6'
            $result = Invoke-Tui -Path ./approval.tui.json -Theme $colors -TickInterval 200 -OnEvent {
                param($tuiEvent,$state)
                if ($tuiEvent.Id -eq 'accept' -and $tuiEvent.Kind -eq 'Click') {
                    @{ Close = $true; Value = [pscustomobject]@{ Name = $state.name; Approved = $true } }
                }
            }
            if ($result.Cancelled -or $result.Value.Name -ne 'Alex' -or -not $result.Value.Approved) { throw 'Approval handler did not return the edited native object.' }
            $result.Value
        }
    }
)
$index = 0
foreach ($step in $steps) {
    $index++
    # Echo the same script block that is executed; this is not a fabricated prompt.
    [Console]::WriteLine("`e[38;2;88;213;230m" + $step.Source.ToString().Trim() + "`e[0m")
    . $step.Source | Out-Host
    [IO.File]::WriteAllText((Join-Path $signals "workflow-done-$index"), '')
    [Console]::ReadLine() | Out-Null
}
Start-Sleep -Seconds 1
