<#
.SYNOPSIS
Checks the documentation controller's bounded filesystem retry behavior.
.DESCRIPTION
Exercises the production retry loop with a local capture stub. Checks recovery,
the three-attempt limit, and immediate propagation of non-filesystem failures.
.EXAMPLE
pwsh.exe -NoProfile -File ./tests/Test-CaptureRetry.ps1
.EXAMPLE
Get-Help ./tests/Test-CaptureRetry.ps1 -Full
.OUTPUTS
A passing check count, or a terminating failure.
.NOTES
No recorder, downloads or module examples execute.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$WarningPreference = 'SilentlyContinue'
$tokens = $null
$parseErrors = $null
$controllerPath = Join-Path (Split-Path $PSScriptRoot -Parent) tools/Invoke-SiteDocumentation.ps1
$ast = [Management.Automation.Language.Parser]::ParseFile($controllerPath, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors) {
    throw 'Controller parse failed.'
}
$loop = $ast.Find({
    param($node)
    $node -is [Management.Automation.Language.ForStatementAst] -and $node.Extent.Text.Contains('Invoke-RewindDocumentation @captureParameters')
}, $true)
if ($null -eq $loop) {
    throw 'Capture retry loop not found.'
}
$retry = [scriptblock]::Create($loop.Extent.Text)
$entry = [pscustomobject]@{ slug = 'Fixture' }
$captureParameters = @{}
function Invoke-RewindDocumentation {
    # Isolated capture stub; it is never imported into the production recorder.
    $script:retryCalls++
    switch ($script:retryCase) {
        'Recover' {
            if ($script:retryCalls -eq 1) {
                throw [IO.IOException]::new('Temporary file lock')
            }
        }
        'Access' {
            if ($script:retryCalls -eq 1) {
                throw [UnauthorizedAccessException]::new('Temporary rename denial')
            }
        }
        'Exhaust' {
            throw [IO.IOException]::new('Persistent file lock')
        }
        'Permanent' {
            throw [InvalidOperationException]::new('Invalid recording')
        }
    }
}
foreach ($case in @(
    @{ Name = 'Recover'; Calls = 2; Fails = $false }
    @{ Name = 'Access'; Calls = 2; Fails = $false }
    @{ Name = 'Exhaust'; Calls = 3; Fails = $true }
    @{ Name = 'Permanent'; Calls = 1; Fails = $true }
)) {
    $script:retryCase = $case.Name
    $script:retryCalls = 0
    $failed = $false
    try {
        & $retry
    }
    catch {
        $failed = $true
    }
    if ($script:retryCalls -ne $case.Calls -or $failed -ne $case.Fails) {
        throw "Unexpected capture retry behavior: $($case.Name) ($script:retryCalls attempts, failed=$failed)"
    }
}
Write-Host 'PASS 4 capture retry checks'
