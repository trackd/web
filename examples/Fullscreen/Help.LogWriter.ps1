[CmdletBinding()]
param([Parameter(Mandatory)][string]$Path)
$ErrorActionPreference = 'Stop'
foreach ($index in 1..60) {
    $level = if ($index % 2) { 'WARN' } else { 'ERROR' }
    Add-Content -LiteralPath $Path ('2026-01-15T11:{0:00}:00Z {1} STREAM tick={2:000} retry scheduled' -f ($index%60),$level,$index)
    Start-Sleep -Milliseconds 500
}
