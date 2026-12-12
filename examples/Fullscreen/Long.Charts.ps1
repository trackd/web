[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module fullscreen -RequiredVersion 0.5.0
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
$global:fullscreenDocsTick = 0
Out-Chart -Refresh {
    $global:fullscreenDocsTick++
    foreach ($index in 1..12) {
        [pscustomobject]@{
            Worker = 'worker-{0:00}' -f $index
            Load = 30 + 20 * [Math]::Sin(($global:fullscreenDocsTick + $index) * 0.45)
        }
    }
} -RefreshInterval 500 -XProperty Worker -YProperty Load -GraphType Bars -Title 'Changing synthetic load' -ChartRenderer Native -ShowTooltips
Start-Sleep -Seconds 1
