<#
.SYNOPSIS
Creates the small documentation package used by the package and site examples.
.EXAMPLE
. ./Prepare.ps1
#>
. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION Initialize.ps1)
$manifest = Join-Path (Get-Module Rewind).ModuleBase Rewind.psd1
$docs = Invoke-RewindDocs -PlaybookPath ./Inspect.json -ModulePath $manifest -Destination ./build -PassThru
