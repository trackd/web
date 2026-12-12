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
Import-Module $env:REWIND_DOCS_DEPENDENCY_SIXEL -ErrorAction Stop
