<#
.SYNOPSIS
Invokes the Astro static site build.
.DESCRIPTION
Compatibility entry point. Astro owns all layouts, components and HTML rendering.
Run npm ci once, then npm run build directly for the standard frontend workflow.
.PARAMETER Destination
New output directory.
.PARAMETER BasePath
Hosting prefix; empty for a domain root.
.EXAMPLE
./tools/Build-Site.ps1 -Destination ./preview -BasePath /
.OUTPUTS
Astro build output.
.NOTES
This script does not generate HTML or execute documentation examples.
#>
[CmdletBinding()]
param([string]$Destination = './dist', [string]$BasePath = '/')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$destinationPath = [IO.Path]::GetFullPath($Destination)
if (Test-Path -LiteralPath $destinationPath) { throw 'Choose a new build destination.' }
$previousOutput = $env:DOCS_OUTPUT
$previousBase = $env:DOCS_BASE_PATH
try {
    $env:DOCS_OUTPUT = $destinationPath
    $env:DOCS_BASE_PATH = $BasePath
    Push-Location $root
    try {
        & node ./node_modules/astro/bin/astro.mjs build
        if ($LASTEXITCODE -ne 0) { throw 'Astro build failed.' }
    }
    finally { Pop-Location }
}
finally {
    $env:DOCS_OUTPUT = $previousOutput
    $env:DOCS_BASE_PATH = $previousBase
}
