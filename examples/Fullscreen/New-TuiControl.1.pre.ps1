[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$signals = Join-Path $PSScriptRoot '.signals'
[void][IO.Directory]::CreateDirectory($signals)
Get-ChildItem -LiteralPath $signals -File | Remove-Item -Force
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
$global:docsChartTick = 0
$onTick = {
    $global:docsChartTick++
    if (-not (Test-Path -LiteralPath (Join-Path $env:REWIND_SIGNAL_DIRECTORY 'signal-control-chart-ready.ready'))) {
        Send-RewindSignal -Name 'control-chart-ready'
    }
    @{
        State = @{
            samples = @(
                foreach ($index in 1..16) {
                    50 + 35 * [Math]::Sin(($index + $global:docsChartTick) * 0.4)
                }
            )
        }
    }
}
