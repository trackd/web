[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module fullscreen -RequiredVersion 0.5.0
$signal = Join-Path $PSScriptRoot '.signals/control-chart-ready'
[void][IO.Directory]::CreateDirectory((Split-Path $signal -Parent))
Remove-Item -LiteralPath $signal -ErrorAction SilentlyContinue
$chart = New-TuiControl Chart -Id load -Bind samples -Property @{
    GraphKind = 'Line'
    Minimum = 0
    Maximum = 100
}
$layout = New-TuiDefinition -Title 'Bound SIXEL chart control' -Root $chart -State @{ samples = @(20,40,70,50,30) }
$global:docsChartTick = 0
$layout | Invoke-Tui -ChartRenderer Sixel -TickInterval 500 -OnTick {
    $global:docsChartTick++
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot '.signals/control-chart-ready'), '')
    @{ State = @{ samples = @(foreach ($index in 1..16) { 50 + 35 * [Math]::Sin(($index + $global:docsChartTick) * 0.4) }) } }
}
Start-Sleep -Seconds 1
