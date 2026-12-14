[CmdletBinding()]
param()

. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$folder = Join-Path $PSScriptRoot '.fixtures'
New-Item $folder -ItemType Directory -Force | Out-Null
foreach ($name in @('designer.tui.json', 'designer.tui.ps1')) {
    $path = Join-Path $folder $name
    if (Test-Path -LiteralPath $path) {
        Remove-Item -LiteralPath $path
    }
}
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
$path = Join-Path $PSScriptRoot '.fixtures/designer.tui.json'
$layout = & (Join-Path $PSScriptRoot 'fixtures/ReusableControls.ps1') -DefinitionOnly
$initialCount = @($layout.Root.Children.Where({ $_.Id -eq 'detailPane' }).Children).Count

$appPath = [IO.Path]::ChangeExtension($path, '.ps1')
$editorCommand = Get-Command -Name vim -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($editorCommand) {
    $editorPath = $editorCommand.Source
}
elseif ($IsWindows) {
    $gitPath = (Get-Command -Name git -CommandType Application | Select-Object -First 1).Source
    $editorPath = Join-Path (Split-Path (Split-Path $gitPath)) 'usr/bin/vim.exe'
}
if (-not $editorPath -or -not (Test-Path -LiteralPath $editorPath -PathType Leaf)) {
    throw 'Vim is required to record the Designer code-editing scene.'
}
