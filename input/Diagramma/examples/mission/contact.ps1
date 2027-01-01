<#
.SYNOPSIS
Sends a short MCP conversation to Start-DiagramServer over standard input.
.DESCRIPTION
Waits for the handshake and each request before closing the input stream.
Notifications do not have replies.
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
    [Parameter(Mandatory)]
    [string[]]$Request
)

$ErrorActionPreference = 'Stop'
$executable = Join-Path $PSHOME ($IsWindows ? 'pwsh.exe' : 'pwsh')
$start = [Diagnostics.ProcessStartInfo]::new(
    $executable, '-NoProfile -NonInteractive -Command Start-DiagramServer')
$start.UseShellExecute = $false
$start.RedirectStandardInput = $true
$start.RedirectStandardOutput = $true
$server = [Diagnostics.Process]::Start($start)
try {
    foreach ($line in $Request) {
        $message = $line | ConvertFrom-Json
        $server.StandardInput.WriteLine($line)
        if ($null -eq $message.id) { continue }
        $reply = $server.StandardOutput.ReadLineAsync().WaitAsync([TimeSpan]::FromSeconds(15)).GetAwaiter().GetResult() | ConvertFrom-Json
        if ($reply.id -ne $message.id -or $reply.error -or $reply.result.isError) {
            throw "Unexpected server reply for $($message.method)."
        }
        $reply
    }
}
finally {
    $server.StandardInput.Close()
    if (!$server.WaitForExit(3000)) { $server.Kill() }
    $server.Dispose()
}
