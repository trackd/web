[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module fullscreen -RequiredVersion 0.5.0
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
$shellName = if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' }
$start = [Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME $shellName))
$start.UseShellExecute = $false
$start.CreateNoWindow = $true
foreach ($argument in @('-NoProfile','-NoLogo','-NonInteractive','-File',(Join-Path $PSScriptRoot 'Help.LogWriter.ps1'),'-Path',(Join-Path $PWD 'logs/app.log'))) {
    $start.ArgumentList.Add($argument)
}
$writer = [Diagnostics.Process]::Start($start)
try {
    Show-LogViewer -LiteralPath ./logs/app.log -Follow -MinimumLevel Warning -MaximumCount 20000
}
finally {
    if (-not $writer.HasExited) { $writer.Kill($true) }
    $writer.WaitForExit()
    $writer.Dispose()
}
Start-Sleep -Seconds 1
