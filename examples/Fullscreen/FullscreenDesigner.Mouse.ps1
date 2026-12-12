[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
[void][IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot '.signals'))
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module fullscreen -RequiredVersion 0.5.0
$path = Join-Path $PSScriptRoot '.fixtures/designer.tui.json'
$layout = New-TuiDefinition -Title 'Atlas deployment' -State @{ name = 'Demo operator' }
$initialCount = @($layout.Root.Children).Count
$edited = $layout | Show-TuiDesigner -Path $path -PassThru
if (-not (Test-Path -LiteralPath $path)) { throw 'Designer did not save its layout.' }
$saved = Import-TuiDefinition -Path $path
if (@($saved.Root.Children).Count -ne $initialCount + 1 -or 'button1' -notin $saved.Root.Children.Id) {
    throw 'Expected the drag to persist one additional button in the starter form.'
}
[IO.File]::WriteAllText((Join-Path $PSScriptRoot '.signals/DESIGNER_SAVED_ADDED_CONTROL'), '')
$saved | Invoke-Tui
[IO.File]::WriteAllText((Join-Path $PSScriptRoot '.signals/DESIGNER_MOUSE_COMPLETE'), '')
Start-Sleep -Seconds 1
