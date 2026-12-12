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
$siteRoot = Split-Path $PSScriptRoot -Parent
$testRoot = Join-Path $siteRoot ('.local/release-save-' + [guid]::NewGuid().ToString('N'))
$checkout = Join-Path $testRoot checkout
$artifact = Join-Path $testRoot artifact
$remote = Join-Path $testRoot remote.git
[void][IO.Directory]::CreateDirectory((Join-Path $checkout content))
[void][IO.Directory]::CreateDirectory((Join-Path $artifact documentation/Demo))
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
$config = @{ modules = @(@{ slug = 'demo'; documentationId = 'Demo'; documentationPath = 'documentation/Demo'; package = 'Demo'; version = '1.0.0' }) }
$config | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $checkout site.json)
$lock = @{ version = 1; runtime = @{ version = 'unchanged' }; packages = @(@{ slug = 'Demo'; name = 'Demo'; version = '1.0.0' }) }
$lock | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $checkout recording-inputs.lock.json)
$gallery = @{ repository = 'PSGallery'; verifiedAt = 'before'; packages = @(@{ name = 'Demo'; version = '1.0.0' }) }
$gallery | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $checkout content/gallery-packages.json)
Invoke-CheckedGit $checkout @('add', '--force', '.') | Out-Null
Invoke-CheckedGit $checkout @('-c', 'user.name=Test', '-c', 'user.email=test@example.test', 'commit', '--quiet', '-m', 'Initial source') | Out-Null
Invoke-CheckedGit $checkout @('remote', 'add', 'origin', $remote) | Out-Null
Invoke-CheckedGit $checkout @('push', '--quiet', 'origin', 'main') | Out-Null
$baseCommit = Invoke-CheckedGit $checkout @('rev-parse', 'HEAD')
$config.modules[0].version = '1.1.0'
$config | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $artifact site.json)
$content = Join-Path $artifact documentation/Demo/content.txt
'Release recording' | Set-Content $content
@{ format = 'rewind-docs'; version = 1; id = 'Demo'; module = @{ version = '1.1.0' }; files = @(@{ path = 'content.txt'; sha256 = (Get-FileHash $content).Hash.ToLowerInvariant() }) } |
    ConvertTo-Json -Depth 10 | Set-Content (Join-Path $artifact documentation/Demo/rewind-docs.json)
$lock.packages[0] = @{ slug = 'Demo'; name = 'Demo'; version = '1.1.0'; url = 'https://www.powershellgallery.com/api/v2/package/Demo/1.1.0'; sha256 = ('a' * 64) }
$lock.runtime.version = 'tampered'
$lock | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $artifact recording-inputs.lock.json)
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
$lock.runtime.version = 'unchanged'
$lock | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $artifact recording-inputs.lock.json)
$gallery.packages[0] = @{ name = 'Demo'; version = '1.1.0'; url = 'https://www.powershellgallery.com/packages/Demo/1.1.0' }
$gallery | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $artifact gallery-packages.json)
$result = & $save -ArtifactPath $artifact -RepositoryPath $checkout -ExpectedCommit $baseCommit -ModuleName Demo
if (-not $result[-1].Changed) {
    throw 'Validated release was not committed.'
}
$remoteLock = Invoke-CheckedGit $remote @('show', 'refs/heads/main:recording-inputs.lock.json')
if (($remoteLock -join "`n" | ConvertFrom-Json).packages[0].version -cne '1.1.0') {
    throw 'Release lock was not pushed.'
}
Write-Host 'PASS release persistence, route identity, rejected unrelated inputs and verified local push'
