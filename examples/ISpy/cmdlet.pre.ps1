. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$fixtureRoot = Join-Path $env:REWIND_DOCS_WORKSPACE 'api-fixture'
$sourceFolder = Join-Path $fixtureRoot exported
[void][IO.Directory]::CreateDirectory($sourceFolder)
$assemblyPath = Join-Path $env:REWIND_DOCS_DEPENDENCY_APIFIXTURE before/DemoLibrary.dll
$newAssemblyPath = Join-Path $env:REWIND_DOCS_DEPENDENCY_APIFIXTURE after/DemoLibrary.dll
