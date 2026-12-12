[CmdletBinding()]
param()

$saved = Import-TuiDefinition -Path ./editable-tool.tui.json
if ($saved.Title -ne 'Editable tool') {
    throw 'Designer changed the saved document title.'
}
