[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module fullscreen -RequiredVersion 0.5.0
$signal = Join-Path $PSScriptRoot '.signals/clock-ready'
[void][IO.Directory]::CreateDirectory((Split-Path $signal -Parent))
Remove-Item -LiteralPath $signal -ErrorAction SilentlyContinue
$layout = New-TuiDefinition -Title 'Clock' -Root @{ Id = 'clock'; Type = 'Text'; Bind = 'now' }
$layout | Invoke-Tui -Minimal -TickInterval 1000 -OnTick {
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot '.signals/clock-ready'), '')
    @{ State = @{ now = (Get-Date).ToString('T') } }
}
Start-Sleep -Seconds 1
