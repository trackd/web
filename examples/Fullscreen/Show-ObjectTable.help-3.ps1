[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
[void][IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot '.signals'))
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module fullscreen -RequiredVersion 0.5.0
$items = @(
    [pscustomobject]@{ Name = 'api'; Environment = 'prod'; Count = 3 }
    [pscustomobject]@{ Name = 'worker'; Environment = 'test'; Count = 1 }
)
Show-ObjectTable -InputObject $items -Property Name,Environment,Count -GroupBy Environment -Minimal
[IO.File]::WriteAllText((Join-Path $PSScriptRoot '.signals/HELP_3_COMPLETE'), '')
Start-Sleep -Seconds 1
