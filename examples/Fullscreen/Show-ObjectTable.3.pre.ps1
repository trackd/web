[CmdletBinding()]
param()

. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$ErrorActionPreference = 'Stop'
$signals = Join-Path $PSScriptRoot '.signals'
[void][IO.Directory]::CreateDirectory($signals)
Get-ChildItem -LiteralPath $signals -File | Remove-Item -Force
$folder = Join-Path $PSScriptRoot '.fixtures/long'
foreach ($name in @('source', 'release', 'logs')) {
    New-Item (Join-Path $folder $name) -ItemType Directory -Force | Out-Null
}
Set-Content (Join-Path $folder 'source/README.md') "# Atlas sample project`n`nA fictional deployment service."
Set-Content (Join-Path $folder 'source/settings.json') '{"region":"north","replicas":3,"environment":"staging"}'
Set-Content (Join-Path $folder 'source/deploy.ps1') "Write-Output 'Preview deployment only'"
Set-Content (Join-Path $folder 'source/.sample-hidden') 'A harmless hidden-file example.'
Set-Content (Join-Path $folder 'release/version.json') '{"version":"1.4.0","channel":"preview"}'
Set-Content (Join-Path $folder 'release/CHANGELOG.md') "# Preview release`n`n- Improve retry handling`n- Add deployment health checks"
$lines = foreach ($index in 1..36) {
    '2026-01-15T10:{0:00}:00Z {1} Atlas request={2:000} {3} latency={4}ms' -f $index, @('INFO', 'INFO', 'WARN', 'ERROR')[$index % 4], $index, $(if ($index % 4 -eq 3) {
            'timeout'
        }
        else {
            'completed'
        }), (10 + $index)
}
Set-Content (Join-Path $folder 'logs/app.log') $lines
Set-Content (Join-Path $folder 'logs/worker.log') @('2026-01-15T10:00:00Z INFO Worker started', '2026-01-15T10:01:00Z WARN Retry scheduled')
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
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
