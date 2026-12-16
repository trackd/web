[CmdletBinding()]
param()
. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$ErrorActionPreference = 'Stop'
$snapshotRoot = $env:REWIND_DOCS_DEPENDENCY_PUBLICGIT
$provenance = Get-Content (Join-Path $snapshotRoot provenance.json) -Raw | ConvertFrom-Json
$repositoryPath = Join-Path $env:REWIND_DOCS_WORKSPACE PowerShell
if (Test-Path -LiteralPath $repositoryPath) {
    throw 'The public-repository workspace must be new.'
}
[IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $snapshotRoot PowerShell.zip), $repositoryPath)
$commit = & git -C $repositoryPath rev-parse --verify HEAD
if ($LASTEXITCODE -ne 0 -or $commit.Trim() -cne $provenance.commit) {
    throw 'The PowerShell repository snapshot does not match its pinned revision.'
}
& git -C $repositoryPath config core.longpaths true
if ($LASTEXITCODE -ne 0) {
    throw 'Could not configure long paths in the owned snapshot.'
}
$autoCrlf = if ($provenance.PSObject.Properties['coreAutoCrlf']) {
    $provenance.coreAutoCrlf
}
else {
    'true'
}
& git -C $repositoryPath config core.autocrlf $autoCrlf
if ($LASTEXITCODE -ne 0) {
    throw 'Could not restore the snapshot line-ending configuration.'
}
$env:GIT_OPTIONAL_LOCKS = '0'



# Prepare reviewable Git states in the owned recording copy.
$PSNativeCommandUseErrorActionPreference = $true
$env:GIT_OPTIONAL_LOCKS = '1'
$gitIdentity = @('-c', 'user.name=Atlas Release', '-c', 'user.email=release@example.test')
Set-Content -LiteralPath (Join-Path $repositoryPath 'release-experiment.md') 'Experiment: roll release candidates to one test ring.'
& git @gitIdentity -C $repositoryPath stash push --include-untracked -m 'Showcase release experiment'
& git @gitIdentity -C $repositoryPath tag -a showcase-v1.4 -m 'Preview the next release'
$linkedWorktree = Join-Path $env:REWIND_DOCS_WORKSPACE 'review-worktree'
# Git's worktree progress is written to stderr, which the recording hook treats as an error.
& git -C $repositoryPath worktree add --quiet --detach $linkedWorktree HEAD
Set-Content -LiteralPath (Join-Path $repositoryPath 'stage-manifest.json') '{"release":"1.4","ring":"preview"}'
& git -C $repositoryPath add -- stage-manifest.json
Set-Content -LiteralPath (Join-Path $repositoryPath 'local-notes.md') 'Review the preview deployment logs.'
$statusFile = Join-Path $env:REWIND_DOCS_WORKSPACE 'expected-git-status.txt'
& git -C $repositoryPath status --porcelain=v1 | Set-Content -LiteralPath $statusFile
$env:GIT_OPTIONAL_LOCKS = '0'
