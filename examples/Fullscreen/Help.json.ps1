[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module fullscreen -RequiredVersion 0.5.0
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
$records = foreach ($index in 1..8) {
    [pscustomobject]@{
        ProcessName = 'worker-{0:00}' -f $index
        Id = 2000 + $index
        CPU = $index * 1.25
        WorkingSet = 32MB + $index * 1MB
        Metadata = @{ Region = 'West'; Health = @{ Ready = $true; Retries = $index % 3 } }
    }
}
$records | Show-ObjectTable -View Json -JsonDepth 3 -Title 'JSON worker metadata'
Start-Sleep -Seconds 1
