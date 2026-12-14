. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$projectPath = Join-Path $env:REWIND_DOCS_WORKSPACE atlas-release
[void][IO.Directory]::CreateDirectory((Join-Path $projectPath src))
Set-Location -LiteralPath $projectPath
