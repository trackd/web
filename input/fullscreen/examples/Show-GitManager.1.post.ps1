[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repositoryPath = Join-Path $env:REWIND_DOCS_WORKSPACE PowerShell
if (Test-Path -LiteralPath $repositoryPath) {
    $status = & git -C $repositoryPath status --porcelain=v1
    $actualStatus = $status -join [Environment]::NewLine
    $expectedStatus = $expectedRepositoryStatus -join [Environment]::NewLine
    if ($LASTEXITCODE -ne 0 -or $actualStatus -cne $expectedStatus) {
        throw 'The read-only PowerShell repository snapshot was modified.'
    }
}
