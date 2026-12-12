[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ModuleSlug,
    [string]$ContentRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$DocsModule = $env:REWIND_DOCS_MODULE,
    [switch]$AllowLegacy
)
$ErrorActionPreference = 'Stop'
if ($DocsModule) { Import-Module $DocsModule -ErrorAction Stop }
else { Import-Module Rewind.Docs -MinimumVersion 0.1.0 -ErrorAction Stop }
$config = Get-Content (Join-Path $ContentRoot site.json) -Raw | ConvertFrom-Json
if ($ModuleSlug -notin $config.modules.slug) { throw 'Unknown module area.' }
$helpRoot = Join-Path $ContentRoot ".local/help-input/$ModuleSlug"
[void][IO.Directory]::CreateDirectory($helpRoot)
Get-ChildItem (Join-Path $ContentRoot "content/$ModuleSlug/help") -Filter *.json | Copy-Item -Destination $helpRoot -Force
Copy-Item (Join-Path $ContentRoot "content/$ModuleSlug/source.json") (Join-Path $helpRoot source.json) -Force
$stage = Join-Path $ContentRoot ('.local/data-package-' + [guid]::NewGuid().ToString('N'))
Export-RewindDocumentation -ManifestPath (Join-Path $ContentRoot "examples/$ModuleSlug/rewind.docs.json") -HelpPath $helpRoot -RecordingPath (Join-Path $ContentRoot "recordings/$ModuleSlug") -Destination $stage -AllowLegacy:$AllowLegacy.IsPresent
$destination = [IO.Path]::GetFullPath((Join-Path $ContentRoot "documentation/$ModuleSlug"))
$expectedParent = [IO.Path]::GetFullPath((Join-Path $ContentRoot documentation))
if ([IO.Path]::GetDirectoryName($destination) -ne $expectedParent) { throw 'Unexpected site data package path.' }
[void][IO.Directory]::CreateDirectory($expectedParent)
if (Test-Path -LiteralPath $destination) {
    if (-not (Test-Path (Join-Path $destination rewind-docs.json))) { throw 'Refusing to replace non-generated site content.' }
    $backup = Join-Path $ContentRoot ('.local/previous-data-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::Move($destination, $backup)
}
[IO.Directory]::Move([IO.Path]::GetFullPath($stage), $destination)
