[CmdletBinding()]
param()

$protocol = 'InlineImage'
[Console]::Write("`e[?2026h`e[2J`e[H")
$capabilities = [PSTextMate.Terminal.TerminalCapabilities]::new('Rewind docs virtual profile', $protocol -eq 'Sixel', $protocol -eq 'Kitty', $protocol -eq 'InlineImage', $false, 8, 16, $false)
[PSTextMate.Terminal.TerminalCapabilities]::Set($capabilities)
