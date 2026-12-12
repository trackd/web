<#
.SYNOPSIS
Checks that invalid recording input bundles fail before launching their runtime.
.DESCRIPTION
Exercises hash tampering, traversal and empty input indices with temporary
fixtures. Does not launch a recorder or install dependencies.
.EXAMPLE
pwsh.exe -NoProfile -File ./tests/Test-RecordingInput.ps1
.EXAMPLE
Get-Help ./tests/Test-RecordingInput.ps1 -Full
.OUTPUTS
A passing check count, or a terminating failure.
.NOTES
Temporary files are scoped to a newly owned test directory.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('web-input-check-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($testRoot)
$runnerPath = Join-Path (Split-Path $PSScriptRoot -Parent) tools/Invoke-RecordingRefresh.ps1
try {
    Set-Content -LiteralPath (Join-Path $testRoot changed.txt) -Value 'Changed after indexing'
    $cases = @(
        @{ Index = @(@{ path = 'changed.txt'; sha256 = ('0' * 64) }); Expected = 'Recording input integrity failed' }
        @{ Index = @(@{ path = '../escape.txt'; sha256 = ('0' * 64) }); Expected = 'Recording input escapes' }
        @{ Index = @(); Expected = 'Recording input index is empty' }
    )
    foreach ($case in $cases) {
        ConvertTo-Json -InputObject $case.Index | Set-Content -LiteralPath (Join-Path $testRoot inputs.sha256.json)
        $caught = $null
        try {
            & $runnerPath -BundleRoot $testRoot -Destination (Join-Path $testRoot output)
        }
        catch {
            $caught = $_
        }
        if ($null -eq $caught -or $caught.Exception.Message -notlike "$($case.Expected)*") {
            throw "Expected '$($case.Expected)' before runtime startup; received '$caught'."
        }
    }
    Write-Host 'PASS 3 recording input rejection checks'
}
finally {
    $resolvedRoot = [IO.Path]::GetFullPath($testRoot)
    $expectedRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if (-not $resolvedRoot.StartsWith($expectedRoot, [StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFileName($resolvedRoot) -notlike 'web-input-check-*') {
        throw 'Refusing to remove a directory outside the owned input test root.'
    }
    Remove-Item -LiteralPath $resolvedRoot -Recurse -Force
}
