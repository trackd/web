<#
.SYNOPSIS
Gives a recording its own folder with the fixtures.
.DESCRIPTION
Applies the site's presentation, copies the fixtures into a folder of the recording's workspace and goes there, so that the commands on
screen have short paths and the files that they write are thrown away with the workspace.
.NOTES
Rewind runs it before the first command of a recording. It needs REWIND_DOCS_DEPENDENCY_PRESENTATION, REWIND_DOCS_WORKSPACE
and REWIND_EXAMPLE_ROOT, which Rewind sets.
#>
[CmdletBinding()]
param()

. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
# Rewind keeps files of its own in the workspace, so the shop has a folder in it.
$shop = Join-Path $env:REWIND_DOCS_WORKSPACE 'shop'
$null = New-Item -ItemType Directory -Path $shop -Force
Copy-Item -Path (Join-Path $env:REWIND_EXAMPLE_ROOT 'fixtures' '*') -Destination $shop
Set-Location -LiteralPath $shop
