<#
.SYNOPSIS
Sends a short MCP conversation to Start-DiagramServer over standard input.
.DESCRIPTION
Waits for the handshake and each request before closing the input stream.
Notifications do not have replies.
.PARAMETER Server
The Diagramma server cmdlet to run in the child process.
.PARAMETER Request
One JSON-RPC message per line, beginning with initialize.
.EXAMPLE
./contact.ps1 -Request (Get-Content ./signal.jsonl)
.OUTPUTS
The server responses as PowerShell objects.
.NOTES
Runs the local Diagramma module in a separate PowerShell process.
#>
[CmdletBinding()]
param(
    [ValidateSet('Start-DiagramServer')]
    [string]$Server = 'Start-DiagramServer',

    [Parameter(Mandatory)]
    [string[]]$Request
)

$ErrorActionPreference = 'Stop'
$executable = Join-Path $PSHOME ($IsWindows ? 'pwsh.exe' : 'pwsh')
$start = [Diagnostics.ProcessStartInfo]::new(
    $executable, "-NoProfile -NonInteractive -Command $Server")
$start.UseShellExecute = $false
$start.RedirectStandardInput = $true
$start.RedirectStandardOutput = $true
$process = [Diagnostics.Process]::Start($start)
try {
    foreach ($line in $Request) {
        $message = $line | ConvertFrom-Json
        $process.StandardInput.WriteLine($line)
        if ($null -eq $message.id) { continue }
        $reply = $process.StandardOutput.ReadLineAsync().WaitAsync([TimeSpan]::FromSeconds(15)).GetAwaiter().GetResult() | ConvertFrom-Json
        if ($reply.id -ne $message.id -or $reply.error -or $reply.result.isError) {
            throw "Unexpected server reply for $($message.method)."
        }
        $reply
    }
}
finally {
    $process.StandardInput.Close()
    if (!$process.WaitForExit(3000)) { $process.Kill() }
    $process.Dispose()
}
