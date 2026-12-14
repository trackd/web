[CmdletBinding()]
param()

if (-not (Test-Path -LiteralPath $path)) {
    throw 'Designer did not save its layout.'
}
$saved = Import-TuiDefinition -Path $path
if (@($saved.Root.Children).Count -ne $initialCount + 1 -or 'button1' -notin $saved.Root.Children.Id) {
    throw 'Expected the drag to persist one additional button in the starter form.'
}

if ($saved.Root.Children.Where({ $_.Id -eq 'chart' }).Bind -ne 'load') {
    throw 'The saved layout lost the chart binding.'
}
