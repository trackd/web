[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module fullscreen -RequiredVersion 0.5.0
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
$entries = foreach ($index in 1..18) {
    @{
        timestamp = '2026-01-15T10:{0:00}:00Z' -f $index
        level = 'Error'
        message = 'timeout request={0:000} latency={1}ms' -f $index,(20+$index)
    } | ConvertTo-Json -Compress
}
Set-Content ./logs/compact.jsonl $entries
$files = Get-ChildItem -Path ./logs -Filter '*.jsonl' -File
Show-LogViewer -LiteralPath $files -Filter timeout -Minimal -Theme Monokai
Start-Sleep -Seconds 1
