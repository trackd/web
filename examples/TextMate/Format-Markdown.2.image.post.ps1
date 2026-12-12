[CmdletBinding()]
param()

[Console]::Write("`e[?2026l")
[PSTextMate.Terminal.TerminalCapabilities]::Reset()
