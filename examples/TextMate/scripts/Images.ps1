[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
Import-Module $env:REWIND_DOCS_DEPENDENCY_SIXEL -ErrorAction Stop
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
try {
    foreach ($protocol in @('Kitty', 'InlineImage', 'Sixel')) {
        [Console]::Write("`e[?2026h`e[2J`e[H")
        $capabilities = [PSTextMate.Terminal.TerminalCapabilities]::new('Rewind docs virtual profile', $protocol -eq 'Sixel', $protocol -eq 'Kitty', $protocol -eq 'InlineImage', $false, 8, 16, $false)
        [PSTextMate.Terminal.TerminalCapabilities]::Set($capabilities)
        try {
            "# TextMate / $protocol`n`n![Local spectrum](assets/spectrum.png)`n`nA staged local image rendered by TextMate." | Format-Markdown -Width 94 | Out-Default
        }
        finally { [Console]::Write("`e[?2026l") }
        [IO.File]::WriteAllText((Join-Path $root ".signals/image-$protocol"), '')
        $null = [Console]::ReadLine()
    }
}
finally { [PSTextMate.Terminal.TerminalCapabilities]::Reset() }
