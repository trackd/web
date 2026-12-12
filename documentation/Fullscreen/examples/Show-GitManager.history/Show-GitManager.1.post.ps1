[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repositoryPath = Join-Path $env:REWIND_DOCS_WORKSPACE PowerShell
if (Test-Path -LiteralPath $repositoryPath) {
    $status = & git -C $repositoryPath status --porcelain --untracked-files=no
    if ($LASTEXITCODE -ne 0 -or $status) {
        throw 'The read-only PowerShell repository snapshot was modified.'
    }
}
