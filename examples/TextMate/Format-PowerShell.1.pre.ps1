[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$fixture = Join-Path $PSScriptRoot '.fixtures'
[void][IO.Directory]::CreateDirectory($fixture)
[void][IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot '.signals'))
@'
# Atlas deployment notes

A small **PowerShell** toolkit for fictional deployments.

| Service | Region | Status |
| --- | --- | --- |
| api | north | Ready |
| worker | west | Healthy |
| scheduler | east | Ready |

- Inspect configuration before changing it.
- Keep terminal examples reproducible.
- Unicode: café · 東京 · 🦊

[Project documentation](https://github.com/trackd/TextMate)
'@ | Set-Content (Join-Path $fixture README.md) -Encoding utf8NoBOM
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$Language = 'PowerShell'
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
