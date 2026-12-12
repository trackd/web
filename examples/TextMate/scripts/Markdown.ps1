[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
$root = Split-Path $PSScriptRoot -Parent
[Console]::Write("`e[2J`e[H")
Get-Content (Join-Path $root '.fixtures/README.md') -Raw | Format-Markdown -Width 94 | Out-Default
[IO.File]::WriteAllText((Join-Path $root '.signals/markdown-ready'), '')
$null = [Console]::ReadLine()
[Console]::Write("`e[2J`e[H")
Get-Content (Join-Path $root '.fixtures/README.md') -Raw | Format-Markdown -Alternate -Width 68 | Out-Default
[IO.File]::WriteAllText((Join-Path $root '.signals/markdown-narrow'), '')
$null = [Console]::ReadLine()
