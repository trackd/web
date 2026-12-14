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
$env:COLORTERM = 'truecolor'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
Set-Location (Join-Path $PSScriptRoot '.fixtures/long')
$global:fullscreenDocsClock = [Diagnostics.Stopwatch]::StartNew()

# Signed matrix from fullscreen's examples/WaterfallHeatmap.ps1.
$chartRows = @(
    [pscustomobject]@{ Category = 'Sales';   Change = 20;    Target = -20 }
    [pscustomobject]@{ Category = 'Costs';   Change = -5;    Target = 0 }
    [pscustomobject]@{ Category = 'Flat';    Change = 0;     Target = 15 }
    [pscustomobject]@{ Category = 'Missing'; Change = $null; Target = 25 }
    [pscustomobject]@{ Category = 'Refunds'; Change = -25;   Target = 0 }
    [pscustomobject]@{ Category = 'Other';   Change = 15;    Target = 10 }
)

# Load and target spokes from fullscreen's examples/RadialCharts.ps1.
$loadRows = @(
    [pscustomobject]@{ Category = 'CPU';     Load = 25;  Target = 50 }
    [pscustomobject]@{ Category = 'Memory';  Load = 50;  Target = 60 }
    [pscustomobject]@{ Category = 'Disk';    Load = 75;  Target = 70 }
    [pscustomobject]@{ Category = 'Network'; Load = 100; Target = 80 }
)
