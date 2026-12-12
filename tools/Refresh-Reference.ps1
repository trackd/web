[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ModulePath,
    [Parameter(Mandatory)][string]$Slug,
    [string]$DocsModule = $env:REWIND_DOCS_MODULE
)
$ErrorActionPreference = 'Stop'
if ($DocsModule) { Import-Module $DocsModule -ErrorAction Stop }
else { Import-Module Rewind -MinimumVersion 0.1.0 -ErrorAction Stop }
$root = Split-Path $PSScriptRoot -Parent
$config = Get-Content (Join-Path $root site.json) -Raw | ConvertFrom-Json
if ($Slug -notin $config.modules.slug) { throw 'Unknown module area.' }
$stage = Join-Path $root ('.local/help-snapshot-' + [guid]::NewGuid().ToString('N'))
Export-RewindModuleHelp -ModulePath $ModulePath -Destination $stage
$target = Join-Path $root "content/$Slug/help"
[void][IO.Directory]::CreateDirectory($target)
Get-ChildItem $stage -Filter *.json | Where-Object Name -NE source.json | Copy-Item -Destination $target -Force
Copy-Item (Join-Path $stage source.json) (Join-Path $root "content/$Slug/source.json") -Force

