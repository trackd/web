[CmdletBinding()]
param()

if (-not $writer.HasExited) {
    $writer.Kill($true)
}
$writer.WaitForExit()
$writer.Dispose()
