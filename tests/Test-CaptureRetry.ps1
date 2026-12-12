<#
.SYNOPSIS
Checks that recording errors do not repeat example execution.
.DESCRIPTION
Checks the capture call has no retry loop, then exercises it with a failing stub.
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
$call = $ast.Find({
    param($node)
    $node -is [Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Invoke-RewindDocumentation'
}, $true)
if ($null -eq $call) {
    throw 'Capture call not found.'
}
$parent = $call.Parent
while ($parent) {
    if ($parent -is [Management.Automation.Language.ForStatementAst] -or $parent -is [Management.Automation.Language.WhileStatementAst]) {
        throw 'Controller must not retry example execution.'
    }
    $parent = $parent.Parent
}
$retry = [scriptblock]::Create("param(`$captureParameters)`n" + $call.Extent.Text)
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
    @{ Name = 'Recover'; Calls = 1; Fails = $true }
    @{ Name = 'Access'; Calls = 1; Fails = $true }
    @{ Name = 'Exhaust'; Calls = 1; Fails = $true }
    @{ Name = 'Permanent'; Calls = 1; Fails = $true }
)) {
    $script:retryCase = $case.Name
    $script:retryCalls = 0
    $failed = $false
    try {
        & $retry $captureParameters
    }
    catch {
        $failed = $true
    }
    if ($script:retryCalls -ne $case.Calls -or $failed -ne $case.Fails) {
        throw "Unexpected capture retry behavior: $($case.Name) ($script:retryCalls attempts, failed=$failed)"
    }
}
Write-Host 'PASS 4 capture errors propagate without repeating examples'
