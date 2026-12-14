[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repositoryPath = Join-Path $env:REWIND_DOCS_WORKSPACE PowerShell
if (Test-Path -LiteralPath $repositoryPath) {
    $status = & git -C $repositoryPath status --porcelain=v1
    $actualStatus = $status -join [Environment]::NewLine
    $statusFile = Join-Path $env:REWIND_DOCS_WORKSPACE 'expected-git-status.txt'
    $expectedStatus = (Get-Content -LiteralPath $statusFile) -join [Environment]::NewLine
    if ($LASTEXITCODE -ne 0 -or $actualStatus -cne $expectedStatus) {
        throw 'The read-only PowerShell repository snapshot was modified.'
    }
}
