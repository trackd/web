<#
.SYNOPSIS
Checks recording change selection against real Git history without recording or HTTP.
.EXAMPLE
./tests/Test-RecordingInputChange.ps1
.OUTPUTS
A success message.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$checker = Join-Path (Split-Path $PSScriptRoot -Parent) tools/Test-RecordingInputChange.ps1
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('recording-selection-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path (Join-Path $testRoot input/Demo/examples) -Force
try {
    & git -C $testRoot init --quiet
    & git -C $testRoot config user.name 'Local test'
    & git -C $testRoot config user.email 'test@example.invalid'
    $modulePath = Join-Path $testRoot input/Demo/module.json
    $examplePath = Join-Path $testRoot input/Demo/examples/Get-Demo.json
    '{"slug":"Demo","package":"Demo","description":"Old prose"}' | Set-Content $modulePath
    '{"steps":[{"command":"Get-Demo"}],"documentation":{"title":"Old title","id":"demo"}}' | Set-Content $examplePath
    '{"steps":[{"command":"Get-Demo"}],"documentation":{"title":"Title only"}}' | Set-Content (Join-Path $testRoot input/Demo/examples/TitleOnly.json)
    '{"steps":[{"command":"Get-Demo"}]}' | Set-Content (Join-Path $testRoot input/Demo/examples/Unauthored.json)
    & git -C $testRoot add .
    & git -C $testRoot commit --quiet -m baseline
    if ($LASTEXITCODE -ne 0) { throw 'Fixture commit failed.' }
    $baseline = & git -C $testRoot rev-parse HEAD
    foreach ($case in @(
        @{ Path = 'input/Demo/module.json'; Text = '{"description":"New prose","package":"Demo","slug":"Demo"}'; Expected = $false }
        @{ Path = 'input/Demo/module.json'; Text = '{"slug":"Demo","package":"Other"}'; Expected = $true }
        @{ Path = 'input/Demo/examples/Get-Demo.json'; Text = '{"documentation":{"id":"demo","title":"New title","links":["https://example.com"]},"steps":[{"command":"Get-Demo"}]}'; Expected = $false }
        @{ Path = 'input/Demo/examples/Get-Demo.json'; Text = '{"steps":[{"command":"Get-Demo"}],"documentation":{"id":"demo","preview":{"timeSeconds":2}}}'; Expected = $false }
        @{ Path = 'input/Demo/examples/Get-Demo.json'; Text = '{"steps":[{"command":"Get-Other"}],"documentation":{"id":"demo"}}'; Expected = $true }
        @{ Path = 'input/Demo/examples/Get-Demo.json'; Text = '{"steps":[{"command":"Get-Demo"}],"documentation":{"id":"new-id"}}'; Expected = $true }
        @{ Path = 'input/Demo/examples/Get-Demo.json'; Text = '{"steps":[{"command":"Get-Demo"}],"documentation":{"id":"demo","primary":false}}'; Expected = $true }
        @{ Path = 'input/Demo/examples/TitleOnly.json'; Text = '{"steps":[{"command":"Get-Demo"}]}'; Expected = $true }
        @{ Path = 'input/Demo/examples/Unauthored.json'; Text = '{"steps":[{"command":"Get-Demo"}],"documentation":{"title":"New authored example"}}'; Expected = $true }
        @{ Path = 'input/Demo/examples/Get-Demo.json'; Text = '{"steps":[{"command":"Get-Demo"}],"documentation":{"id":"demo","verification":{"text":"ready"}}}'; Expected = $true }
        @{ Path = 'input/Demo/examples/Get-Demo.json'; Text = '{invalid'; Expected = $true }
        @{ Path = 'input/Demo/examples/New.json'; Text = '{}'; Expected = $true }
    )) {
        $case.Text | Set-Content -LiteralPath (Join-Path $testRoot $case.Path)
        & git -C $testRoot add .
        & git -C $testRoot commit --quiet -m change
        if ($LASTEXITCODE -ne 0) { throw 'Fixture change commit failed.' }
        $actual = & $checker -SiteRoot $testRoot -Path $case.Path -BeforeCommit $baseline
        if ($actual -isnot [bool] -or $actual -ne $case.Expected) {
            throw "Incorrect recording selection for $($case.Path): expected $($case.Expected), got $actual"
        }
    }
    Remove-Item -LiteralPath $examplePath
    & git -C $testRoot add .
    & git -C $testRoot commit --quiet -m deletion
    if ($LASTEXITCODE -ne 0) { throw 'Fixture deletion commit failed.' }
    if (-not (& $checker -SiteRoot $testRoot -Path 'input/Demo/examples/Get-Demo.json' -BeforeCommit $baseline)) {
        throw 'A deleted input was ignored.'
    }
}
finally {
    $resolvedRoot = [IO.Path]::GetFullPath($testRoot)
    $expectedRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if (-not $resolvedRoot.StartsWith($expectedRoot, [StringComparison]::OrdinalIgnoreCase) -or (Split-Path $resolvedRoot -Leaf) -notlike 'recording-selection-*') {
        throw 'Unsafe fixture cleanup path.'
    }
    Remove-Item -LiteralPath $resolvedRoot -Recurse -Force
}
'PASS editorial edits skip capture; commands, identities, validation, invalid JSON and added/deleted inputs refresh.'
