[CmdletBinding()]
param()

if (-not (Test-Path -LiteralPath $path)) {
    throw 'Designer did not save its layout.'
}
$saved = Import-TuiDefinition -Path $path
$detailControls = $saved.Root.Children.Where({ $_.Id -eq 'detailPane' }).Children
if (@($detailControls).Count -ne $initialCount + 1 -or 'button1' -notin $detailControls.Id) {
    throw 'Expected the drag to persist one additional button in the workbench.'
}

if ($detailControls.Where({ $_.Id -eq 'simulated' }).Bind -ne 'metric') {
    throw 'The saved layout lost the chart binding.'
}

if (-not (Test-Path -LiteralPath $appPath -PathType Leaf)) {
    throw 'Designer did not generate the PowerShell launcher.'
}
$generated = Get-Content -Raw -LiteralPath $appPath
foreach ($anchor in 'STATE REFERENCE', 'inventory:Selection', 'inventory:Submit', 'Optional periodic updates') {
    if (-not $generated.Contains($anchor)) {
        throw "The generated launcher is missing the editor anchor '$anchor'."
    }
}
