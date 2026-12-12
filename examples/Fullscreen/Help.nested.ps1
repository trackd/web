[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module fullscreen -RequiredVersion 0.5.0
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
[pscustomobject]@{
    Name = 'production'
    Services = @(
        [pscustomobject]@{ Name = 'api'; Port = 443; Health = @{ Ready = $true } }
        [pscustomobject]@{ Name = 'worker'; Port = 8080; Health = @{ Ready = $false } }
    )
} | Show-ObjectTable -View Inspect -Title 'Nested service inventory'
Start-Sleep -Seconds 1
