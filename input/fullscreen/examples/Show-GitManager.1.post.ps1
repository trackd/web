[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repositoryPath = Join-Path $env:REWIND_DOCS_WORKSPACE PowerShell
if (Test-Path -LiteralPath $repositoryPath) {
    $status = & git -C $repositoryPath status --porcelain=v1
    if ($LASTEXITCODE -ne 0 -or ($status -join [Environment]::NewLine) -cne ($expectedRepositoryStatus -join [Environment]::NewLine)) {
        throw 'The read-only PowerShell repository snapshot was modified.'
    }
}
