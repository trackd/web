[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$folder = Join-Path $PSScriptRoot '.fixtures'
New-Item $folder -ItemType Directory -Force | Out-Null
$records = foreach ($index in 1..18) {
    [pscustomobject]@{
        ProcessName = @('atlas-api','beacon-worker','cedar-cache')[$index % 3]
        Id = 2000 + $index
        CPU = $index * 1.25
        WorkingSet = 32MB + $index * 1MB
    }
}
$records | ConvertTo-Json | Set-Content (Join-Path $folder 'help-processes.json') -Encoding utf8NoBOM

$signals = Join-Path $PSScriptRoot '.signals'
[void][IO.Directory]::CreateDirectory($signals)
Get-ChildItem -LiteralPath $signals -File | Remove-Item -Force
