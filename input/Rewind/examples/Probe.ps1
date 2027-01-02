<#
.SYNOPSIS
Moves the cursor and requests its position from the terminal.
.EXAMPLE
Trace-TerminalSession -ScriptPath ./Probe.ps1 -NoShellIntegration
#>
[Console]::Write("`e[4;12H`e[6n")
Start-Sleep -Milliseconds 500
