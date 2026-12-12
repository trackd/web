[CmdletBinding()]
param([ValidateSet('PowerShell', 'CSharp', 'Json')][string]$Language)
$ErrorActionPreference = 'Stop'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
$root = Split-Path $PSScriptRoot -Parent
$source = switch ($Language) {
    'PowerShell' {
        @'
function Get-DeploymentSummary {
    [CmdletBinding()]
    param([string]$Region = 'north')

    [pscustomobject]@{
        Service = 'api'
        Region = $Region
        Healthy = $true
        Retries = 0
    }
}

Get-DeploymentSummary -Region 'west'
'@
    }
    'CSharp' {
        @'
public sealed record Deployment(string Service, string Region, bool Healthy);

public static class Dashboard {
    public static string Describe(Deployment value) {
        string state = value.Healthy ? "ready" : "waiting";
        return $"{value.Service} in {value.Region}: {state}";
    }
}
'@
    }
    'Json' {
        @'
{
  "service": "api",
  "region": "north",
  "healthy": true,
  "replicas": 3,
  "features": ["preview", "metrics", "terminal"]
}
'@
    }
}
foreach ($numbered in @($true, $false)) {
    [Console]::Write("`e[2J`e[H")
    switch ($Language) {
        'PowerShell' { $source | Format-PowerShell -LineNumbers:$numbered -Width 94 | Out-Default }
        'CSharp' { $source | Format-CSharp -LineNumbers:$numbered -Width 94 | Out-Default }
        'Json' { $source | Format-TextMate -Language json -LineNumbers:$numbered -Width 94 | Out-Default }
    }
    $stage = if ($numbered) { 'numbered' } else { 'plain' }
    [IO.File]::WriteAllText((Join-Path $root ".signals/$Language-$stage"), '')
    $null = [Console]::ReadLine()
}
