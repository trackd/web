<#
.SYNOPSIS
Checks release metadata persistence against an independent local Git remote.
.DESCRIPTION
Exercises different route/documentation identities, rejects unrelated lock
changes, then pushes a validated release package and its input evidence.
.EXAMPLE
./tests/Test-ReleasePersistence.ps1
.EXAMPLE
Get-Help ./tests/Test-ReleasePersistence.ps1 -Full
.OUTPUTS
A success message or a terminating failure.
.NOTES
Evidence is retained in .local. No hosted repository is changed.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$previousActions = $env:GITHUB_ACTIONS
$env:GITHUB_ACTIONS = 'true'
try {
    $siteRoot = Split-Path $PSScriptRoot -Parent
    $testRoot = Join-Path $siteRoot ('.local/release-save-' + [guid]::NewGuid().ToString('N'))
    $checkout = Join-Path $testRoot checkout
    $artifact = Join-Path $testRoot artifact
    $remote = Join-Path $testRoot remote.git
    [void][IO.Directory]::CreateDirectory((Join-Path $checkout content))
    [void][IO.Directory]::CreateDirectory((Join-Path $artifact output/modules/Demo/1.1.0))
    function Invoke-CheckedGit {
        param([string]$Path, [string[]]$Argument)
        $result = & git -C $Path @Argument 2>&1
        if ($LASTEXITCODE) {
            throw "Git setup failed: $result"
        }
        $result
    }
    & git init --bare --quiet $remote
    if ($LASTEXITCODE) { throw 'Remote setup failed.' }
    Invoke-CheckedGit $checkout @('init', '--quiet', '--initial-branch=main') | Out-Null
    $config = @{ modules = @(@{ slug = 'demo'; documentationId = 'Demo'; documentationPath = 'output/modules/Demo/1.1.0'; package = 'Demo'; version = '1.0.0' }) }
    & (Join-Path $PSScriptRoot Set-TestRegistration.ps1) -Root $checkout -Module $config.modules
    [void][IO.Directory]::CreateDirectory((Join-Path $checkout input/First))
    @{ slug = 'First'; package = 'First'; firstVersion = '0.1.0' } |
        ConvertTo-Json | Set-Content (Join-Path $checkout input/First/module.json)
    [void][IO.Directory]::CreateDirectory((Join-Path $checkout output/modules/Demo/1.0.0))
    'Original release recording' | Set-Content (Join-Path $checkout output/modules/Demo/1.0.0/content.txt)
    @{ format = 'rewind-docs'; version = 3; captureStatus = 'Complete'; id = 'Demo'; module = @{ version = '1.0.0' }; files = @() } |
        ConvertTo-Json -Depth 10 | Set-Content (Join-Path $checkout output/modules/Demo/1.0.0/rewind-docs.json)
    $lock = Get-Content (Join-Path $checkout input/Demo/module.lock.json) -Raw | ConvertFrom-Json -AsHashtable
    @{ version = 1; runtime = @{ version = 'unchanged' } } | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $checkout input/runtime.lock.json)
    [void][IO.Directory]::CreateDirectory((Join-Path $artifact input/Demo))
    Invoke-CheckedGit $checkout @('add', '--force', '.') | Out-Null
    Invoke-CheckedGit $checkout @('-c', 'user.name=Test', '-c', 'user.email=test@example.test', 'commit', '--quiet', '-m', 'Initial source') | Out-Null
    Invoke-CheckedGit $checkout @('remote', 'add', 'origin', $remote) | Out-Null
    Invoke-CheckedGit $checkout @('push', '--quiet', 'origin', 'main') | Out-Null
    $baseCommit = Invoke-CheckedGit $checkout @('rev-parse', 'HEAD')
    $config.modules[0].version = '1.1.0'

    $content = Join-Path $artifact output/modules/Demo/1.1.0/content.txt
    'Release recording' | Set-Content $content
    @{ format = 'rewind-docs'; version = 3; captureStatus = 'Complete'; id = 'Demo'; module = @{ version = '1.1.0' }; files = @(@{ path = 'content.txt'; sha256 = (Get-FileHash $content).Hash.ToLowerInvariant() }) } |
        ConvertTo-Json -Depth 10 | Set-Content (Join-Path $artifact output/modules/Demo/1.1.0/rewind-docs.json)
    $lock.packages[0] = @{ slug = 'Demo'; name = 'Demo'; version = '1.1.0'; url = 'https://www.powershellgallery.com/api/v2/package/Demo/1.1.0'; sha256 = ('a' * 64) }
    @{ version = 1; runtime = @{ version = 'tampered' } } | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $artifact input/runtime.lock.json)
    $lock | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $artifact input/Demo/module.lock.json)
    $save = Join-Path $siteRoot tools/Save-RecordingArtifact.ps1
    $rejected = $false
    try {
        & $save -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $baseCommit -ModuleName Demo
    }
    catch {
        $rejected = $_.Exception.Message -like '*unrelated recording inputs*'
        if (-not $rejected) { throw }
    }
    if (-not $rejected -or (Invoke-CheckedGit $checkout @('status', '--porcelain'))) {
        throw 'Tampered lock was accepted or changed source.'
    }
    Copy-Item -LiteralPath (Join-Path $checkout input/runtime.lock.json) -Destination (Join-Path $artifact input/runtime.lock.json) -Force
    $runtimeText = [IO.File]::ReadAllText((Join-Path $artifact input/runtime.lock.json)).Replace("`r`n", "`n")
    if (-not $IsWindows) { $runtimeText = $runtimeText.Replace("`n", "`r`n") }
    [IO.File]::WriteAllText((Join-Path $artifact input/runtime.lock.json), $runtimeText)
    $lock | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $artifact input/Demo/module.lock.json)
    $result = & $save -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $baseCommit -ModuleName Demo
    if (-not $result[-1].Changed) {
        throw 'Validated release was not committed.'
    }
    $remoteLock = Invoke-CheckedGit $remote @('show', 'refs/heads/main:input/Demo/module.lock.json')
    if (($remoteLock -join "`n" | ConvertFrom-Json).packages[0].version -cne '1.1.0') {
        throw 'Release lock was not pushed.'
    }
    $oldRelease = Invoke-CheckedGit $remote @('show', 'refs/heads/main:output/modules/Demo/1.0.0/content.txt')
    if ($oldRelease -cne 'Original release recording') { throw 'New release overwrote the previous version.' }
    $versions = (& (Join-Path $siteRoot tools/Get-SiteConfiguration.ps1) -SiteRoot $checkout).modules[0]
    if ($versions.documentationPath -cne 'output/modules/Demo/1.1.0' -or 'output/modules/Demo/1.0.0' -cnotin $versions.documentationVersions) {
        throw 'Latest and archived versions were not automatically discovered.'
    }
    $lock.packages[0].version = '1.0.0'
    $lock.packages[0].url = 'https://www.powershellgallery.com/api/v2/package/Demo/1.0.0'
    $lock | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $artifact input/Demo/module.lock.json)
    $rejectedArchive = $false
    try {
        & $save -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $result[-1].Commit -ModuleName Demo
    }
    catch {
        $rejectedArchive = $_.Exception.Message -like 'Refusing to overwrite an archived*'
        if (-not $rejectedArchive) { throw }
    }
    if (-not $rejectedArchive -or (Invoke-CheckedGit $checkout @('status', '--porcelain'))) { throw 'Archived version replacement was accepted or modified source.' }
    $missingArchive = Join-Path $artifact output/modules/Demo/1.0.5
    [void][IO.Directory]::CreateDirectory($missingArchive)
    @{ format = 'rewind-docs'; version = 3; captureStatus = 'Complete'; id = 'Demo'; module = @{ version = '1.0.5' }; files = @() } |
        ConvertTo-Json -Depth 10 | Set-Content (Join-Path $missingArchive rewind-docs.json)
    Copy-Item -LiteralPath (Join-Path $checkout input/Demo/module.lock.json) -Destination (Join-Path $artifact input/Demo/module.lock.json) -Force
    $archive = & $save -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $result[-1].Commit -ModuleName Demo -Version '1.0.5'
    $archiveIndex = Invoke-CheckedGit $remote @('show', 'refs/heads/main:output/modules/Demo/1.0.5/rewind-docs.json')
    $archiveLock = Invoke-CheckedGit $remote @('show', 'refs/heads/main:input/Demo/module.lock.json')
    if (-not $archive[-1].Changed -or ($archiveIndex -join "`n" | ConvertFrom-Json).module.version -cne '1.0.5' -or
        ($archiveLock -join "`n" | ConvertFrom-Json).packages[0].version -cne '1.1.0') {
        throw 'A missing archive was not published with the active lock preserved.'
    }
    $initial = Join-Path $testRoot initial
    [void][IO.Directory]::CreateDirectory((Join-Path $initial input/First))
    [void][IO.Directory]::CreateDirectory((Join-Path $initial output/modules/First/0.1.0))
    $firstPackage = @{
        slug = 'First'; name = 'First'; version = '0.1.0'
        url = 'https://www.powershellgallery.com/api/v2/package/First/0.1.0'; sha256 = ('b' * 64)
    }
    @{ version = 1; packages = @($firstPackage) } | ConvertTo-Json -Depth 5 |
        Set-Content (Join-Path $initial input/First/module.lock.json)
    @{ format = 'rewind-docs'; version = 3; captureStatus = 'Complete'; id = 'First'; module = @{ version = '0.1.0' }; files = @() } |
        ConvertTo-Json -Depth 5 | Set-Content (Join-Path $initial output/modules/First/0.1.0/rewind-docs.json)
    $first = & $save -ArtifactPath $initial -RepositoryPath $checkout -ExpectedCommit $archive[-1].Commit -ModuleName First -Version '0.1.0'
    $registered = (& (Join-Path $siteRoot tools/Get-SiteConfiguration.ps1) -SiteRoot $checkout).modules | Where-Object slug -EQ First
    if (!$first[-1].Changed -or $registered.version -ne '0.1.0' -or $registered.documentationPath -ne 'output/modules/First/0.1.0') {
        throw 'First release did not activate its registration.'
    }
    Write-Output 'PASS first release, release persistence, archive backfill, archived replacement rejection and verified local push'
}
finally {
    $env:GITHUB_ACTIONS = $previousActions
}
