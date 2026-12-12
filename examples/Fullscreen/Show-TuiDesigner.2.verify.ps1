[CmdletBinding()]
param()

if (-not (Test-Path -LiteralPath ./new-tool.tui.json)) {
    throw 'Designer did not save its initial target.'
}
$saved = Import-TuiDefinition -Path ./new-tool.tui.json
if (-not $saved.Root) {
    throw 'Saved designer document has no root.'
}
