[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RewindModule,
    [Parameter(Mandatory)][string]$ModuleSlug,
    [string]$ContentRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$DocsModule = $env:REWIND_DOCS_MODULE,
    [string]$ModulePath,
    [hashtable]$DependencyPath = @{},
    [string]$PlayerAssets,
    [hashtable]$Environment = @{},
    [string[]]$Only,
    [switch]$Force
)
$ErrorActionPreference = 'Stop'
if ($DocsModule) { Import-Module $DocsModule -ErrorAction Stop }
else { Import-Module Rewind -MinimumVersion 0.1.0 -ErrorAction Stop }
$config = Get-Content (Join-Path $ContentRoot site.json) -Raw | ConvertFrom-Json
if ($ModuleSlug -notin $config.modules.slug) { throw 'Unknown module area.' }
# Adapt the old saved-help layout to the companion's site-independent snapshot.
$helpRoot = Join-Path $ContentRoot ".local/help-input/$ModuleSlug"
[void][IO.Directory]::CreateDirectory($helpRoot)
Get-ChildItem (Join-Path $ContentRoot "content/$ModuleSlug/help") -Filter *.json | Copy-Item -Destination $helpRoot -Force
Copy-Item (Join-Path $ContentRoot "content/$ModuleSlug/source.json") (Join-Path $helpRoot source.json) -Force
$parameters = @{
    ManifestPath = Join-Path $ContentRoot "examples/$ModuleSlug/rewind.docs.json"
    HelpPath = $helpRoot
    Destination = Join-Path $ContentRoot "recordings/$ModuleSlug"
    RewindModule = $RewindModule
    DependencyPath = $DependencyPath
    Environment = $Environment
}
foreach ($name in @('ModulePath','PlayerAssets','Only','Force')) {
    if ($PSBoundParameters.ContainsKey($name)) { $parameters[$name] = $PSBoundParameters[$name] }
}
Invoke-RewindDocumentation @parameters

