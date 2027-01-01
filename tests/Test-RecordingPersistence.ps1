<#
.SYNOPSIS
Checks recording persistence against an independent local Git remote.
.DESCRIPTION
Exercises real commits and pushes, rejected artifacts, WhatIf, unchanged output
and a destination branch that advances during recording. Uses no hosted service.
.EXAMPLE
pwsh.exe -NoProfile -File ./tests/Test-RecordingPersistence.ps1
.EXAMPLE
Get-Help ./tests/Test-RecordingPersistence.ps1 -Full
.OUTPUTS
A passing check count, or a terminating failure.
.NOTES
All repositories and artifacts belong to a newly created temporary directory.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('web-recording-save-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($testRoot)
$saveScript = Join-Path (Split-Path $PSScriptRoot -Parent) tools/Save-RecordingArtifact.ps1
$previousActions = $env:GITHUB_ACTIONS
function Invoke-TestGit {
    param([string]$Path, [string[]]$Argument)
    $result = & git -C $Path @Argument 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Git test setup failed: $($result -join [Environment]::NewLine)"
    }
    $result
}
function Assert-RejectedArtifact {
    param([string]$Expected)
    $caught = $null
    try {
        & $saveScript -ModuleName Alpha -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $baseCommit | Out-Null
    }
    catch {
        $caught = $_
    }
    if ($null -eq $caught -or $caught.Exception.Message -notlike "$Expected*") {
        throw "Expected '$Expected', received '$caught'."
    }
    if ([IO.File]::ReadAllText((Join-Path $checkout output/modules/Alpha/1.0/content.txt)).Trim() -ne 'before') {
        throw 'Rejected artifact changed the checkout.'
    }
}
try {
    $env:GITHUB_ACTIONS = $null
    $localRejected = $false
    try {
        & $saveScript -ArtifactPath $testRoot -RepositoryPath $testRoot -ExpectedCommit ('a' * 40)
    }
    catch {
        $localRejected = $_.Exception.Message -like 'Recording persistence is CI-only.*'
    }
    if (-not $localRejected) { throw 'Local recording persistence must be rejected before any repository writes.' }
    $env:GITHUB_ACTIONS = 'true'
    $remote = Join-Path $testRoot remote.git
    $checkout = Join-Path $testRoot checkout
    $artifact = Join-Path $testRoot artifact
    [void][IO.Directory]::CreateDirectory($checkout)
    & git init --bare --quiet $remote
    if ($LASTEXITCODE -ne 0) { throw 'Bare repository setup failed.' }
    Invoke-TestGit $checkout @('init', '--quiet', '--initial-branch=main') | Out-Null
    Invoke-TestGit $checkout @('config', 'core.autocrlf', 'true') | Out-Null
    Copy-Item -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) .gitattributes) -Destination (Join-Path $checkout .gitattributes)
    Copy-Item -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) .gitignore) -Destination (Join-Path $checkout .gitignore)
    $config = @{ modules = @(@{ slug = 'Alpha'; version = '1.0'; documentationPath = 'output/modules/Alpha/1.0' }, @{ slug = 'Beta'; version = '1.0' }) }
    & (Join-Path $PSScriptRoot Set-TestRegistration.ps1) -Root $checkout -Module $config.modules
    [void][IO.Directory]::CreateDirectory((Join-Path $checkout output/modules/Alpha/1.0))
    Set-Content -LiteralPath (Join-Path $checkout output/modules/Alpha/1.0/content.txt) -Value before
    Set-Content -LiteralPath (Join-Path $checkout output/modules/Alpha/1.0/obsolete.raw.cast) -Value 'Old unindexed recording'
    Set-Content -LiteralPath (Join-Path $checkout README.md) -Value 'Authored source must be preserved.'
    Invoke-TestGit $checkout @('add', '--force', '--', '.gitattributes', '.gitignore', 'README.md', 'site.json', 'input', 'output/modules/Alpha/1.0/content.txt', 'output/modules/Alpha/1.0/obsolete.raw.cast') | Out-Null
    Invoke-TestGit $checkout @('-c', 'user.name=Test', '-c', 'user.email=test@example.test', 'commit', '--quiet', '-m', 'Initial source') | Out-Null
    Invoke-TestGit $checkout @('remote', 'add', 'origin', $remote) | Out-Null
    Invoke-TestGit $checkout @('push', '--quiet', 'origin', 'main') | Out-Null
    $baseCommit = Invoke-TestGit $checkout @('rev-parse', 'HEAD')
    [void][IO.Directory]::CreateDirectory((Join-Path $artifact output/modules/Alpha/1.0))

    $content = Join-Path $artifact output/modules/Alpha/1.0/content.txt
    [IO.File]::WriteAllText($content, "after`r`n")
    $index = @{ format = 'rewind-docs'; version = 3; captureStatus = 'Complete'; id = 'Alpha'; module = @{ version = '1.0' }; files = @(@{ path = 'content.txt'; sha256 = (Get-FileHash -LiteralPath $content).Hash.ToLowerInvariant() }) }
    $indexPath = Join-Path $artifact output/modules/Alpha/1.0/rewind-docs.json

    $goodHash = $index.files[0].sha256
    $index.files[0].sha256 = '0' * 64
    $index | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $indexPath
    Assert-RejectedArtifact 'Recording artifact hash mismatch'
    $index.files[0].sha256 = $goodHash

    $index.files[0].path = '../outside.txt'
    $index | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $indexPath
    Assert-RejectedArtifact 'Recording artifact resource escapes'
    $index.files[0].path = 'content.txt'
    $index | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $indexPath

    Set-Content -LiteralPath (Join-Path $artifact unexpected.txt) -Value 'Do not stage extra files'
    Assert-RejectedArtifact 'Unexpected recording artifact resource'
    Remove-Item -LiteralPath (Join-Path $artifact unexpected.txt)

    & $saveScript -ModuleName Alpha -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $baseCommit -WhatIf | Out-Null
    if ((Invoke-TestGit $checkout @('rev-parse', 'HEAD')) -ne $baseCommit -or (Invoke-TestGit $checkout @('status', '--porcelain'))) {
        throw 'WhatIf changed source or committed output.'
    }
    if (-not (Test-Path (Join-Path $checkout output/modules/Alpha/1.0/obsolete.raw.cast))) { throw 'WhatIf removed an obsolete recording.' }

    $result = & $saveScript -ModuleName Alpha -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $baseCommit
    if ($result[-1].Changed -ne $true) {
        throw 'Expected a recording commit.'
    }
    if (Test-Path (Join-Path $checkout output/modules/Alpha/1.0/obsolete.raw.cast)) { throw 'Obsolete recording was not removed.' }
    $savedCommit = Invoke-TestGit $checkout @('rev-parse', 'HEAD')
    $remoteContent = Invoke-TestGit $remote @('show', 'refs/heads/main:output/modules/Alpha/1.0/content.txt')
    if ($remoteContent -ne 'after') {
        throw 'Recording was not saved to the independent remote.'
    }
    $changedPaths = @(Invoke-TestGit $checkout @('diff-tree', '--no-commit-id', '--name-only', '-r', 'HEAD'))
    if ($changedPaths | Where-Object { $_ -notlike 'output/modules/Alpha/1.0/*' }) {
        throw 'Commit included authored source or runtime files.'
    }
    $result = & $saveScript -ModuleName Alpha -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $savedCommit
    if ($result[-1].Changed -ne $false -or (Invoke-TestGit $checkout @('rev-parse', 'HEAD')) -ne $savedCommit) {
        throw 'Unchanged artifact created a duplicate commit.'
    }

    $writer = Join-Path $testRoot writer
    & git clone --quiet --branch main --config core.autocrlf=false $remote $writer
    if ($LASTEXITCODE -ne 0) { throw 'Concurrent writer setup failed.' }
    if ((Get-FileHash -LiteralPath (Join-Path $writer output/modules/Alpha/1.0/content.txt)).Hash -cne (Get-FileHash -LiteralPath $content).Hash) {
        throw 'Fresh checkout changed indexed recording bytes.'
    }
    [void][IO.Directory]::CreateDirectory((Join-Path $writer output/modules/Beta/1.0))
    Set-Content -LiteralPath (Join-Path $writer output/modules/Beta/1.0/content.txt) -Value 'Independent module recording'

    Invoke-TestGit $writer @('add', '--force', 'output/modules/Beta/1.0/content.txt') | Out-Null
    $betaLockPath = Join-Path $writer input/Beta/module.lock.json
    $betaLock = Get-Content $betaLockPath -Raw | ConvertFrom-Json
    $betaLock.packages[0].version = '2.0'
    $betaLock.packages[0].url = 'https://www.powershellgallery.com/api/v2/package/Beta/2.0'
    $betaLock | ConvertTo-Json -Depth 10 | Set-Content $betaLockPath
    Invoke-TestGit $writer @('add', 'input/Beta/module.lock.json') | Out-Null
    Invoke-TestGit $writer @('-c', 'user.name=Test', '-c', 'user.email=test@example.test', 'commit', '--quiet', '-m', 'Refresh Beta') | Out-Null
    Invoke-TestGit $writer @('push', '--quiet', 'origin', 'main') | Out-Null
    [IO.File]::WriteAllText($content, "second Alpha recording`r`n")
    $index.files[0].sha256 = (Get-FileHash -LiteralPath $content).Hash.ToLowerInvariant()
    $index | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $indexPath
    $parallel = & $saveScript -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $savedCommit -ModuleName Alpha
    if (-not $parallel[-1].Changed -or (Get-Content -LiteralPath (Join-Path $checkout output/modules/Beta/1.0/content.txt)) -ne 'Independent module recording') {
        throw 'Module persistence lost an independent concurrent module update.'
    }
    $savedCommit = Invoke-TestGit $checkout @('rev-parse', 'HEAD')
    Invoke-TestGit $writer @('pull', '--quiet', '--ff-only', 'origin', 'main') | Out-Null
    Set-Content -LiteralPath (Join-Path $writer README.md) -Value 'A newer authored change.'
    Invoke-TestGit $writer @('add', 'README.md') | Out-Null
    Invoke-TestGit $writer @('-c', 'user.name=Test', '-c', 'user.email=test@example.test', 'commit', '--quiet', '-m', 'Newer source') | Out-Null
    Invoke-TestGit $writer @('push', '--quiet', 'origin', 'main') | Out-Null
    $caught = $null
    try {
        & $saveScript -ModuleName Alpha -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $savedCommit | Out-Null
    }
    catch {
        $caught = $_
    }
    if ($null -eq $caught -or $caught.Exception.Message -notlike 'Destination branch changed*') {
        throw 'A stale recording job must not overwrite newer source.'
    }
    if ((Invoke-TestGit $remote @('show', 'refs/heads/main:README.md')) -ne 'A newer authored change.') {
        throw 'Concurrent source was not preserved.'
    }
    Write-Output 'PASS CI-only persistence and 9 recording persistence checks against an independent local Git remote'
}
finally {
    $env:GITHUB_ACTIONS = $previousActions
    $resolvedRoot = [IO.Path]::GetFullPath($testRoot)
    $temporaryRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if (-not $resolvedRoot.StartsWith($temporaryRoot, [StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFileName($resolvedRoot) -notlike 'web-recording-save-*') {
        throw 'Refusing cleanup outside the owned persistence test root.'
    }
    Remove-Item -LiteralPath $resolvedRoot -Recurse -Force
}
