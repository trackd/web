<#
.SYNOPSIS
Commits validated CI recording packages back to the documentation repository.
.DESCRIPTION
Accepts only indexed documentation packages and site.json. Verifies all hashes,
requires a clean checkout at the recording run's source commit, and pushes a
normal fast-forward commit. Never stages runtime downloads or recorder binaries.
.PARAMETER ArtifactPath
Downloaded documentation-recording-source artifact directory.
.PARAMETER ExpectedCommit
Commit from which the recording job ran.
.PARAMETER RepositoryPath
Clean site checkout. Defaults to this script's repository root.
.PARAMETER Branch
Destination branch. Defaults to main.
.EXAMPLE
./tools/Save-RecordingArtifact.ps1 -ArtifactPath ./.local/recording-source -ExpectedCommit $env:GITHUB_SHA
.EXAMPLE
./tools/Save-RecordingArtifact.ps1 -ArtifactPath ./review-output -ExpectedCommit $commit -WhatIf
.OUTPUTS
A Changed flag and commit ID. Throws if validation or the push fails.
.NOTES
Use in the separate persistence job. Recording jobs require only a read token.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string]$ArtifactPath,
    [Parameter(Mandatory)]
    [ValidatePattern('^[a-fA-F0-9]{40,64}$')]
    [string]$ExpectedCommit,
    [string]$RepositoryPath = (Split-Path $PSScriptRoot -Parent),
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9/_-]*$')]
    [string]$Branch = 'main'
)
$ErrorActionPreference = 'Stop'
$repositoryRoot = (Resolve-Path -LiteralPath $RepositoryPath).Path
$artifactRoot = (Resolve-Path -LiteralPath $ArtifactPath).Path
$gitRoot = & git -C $repositoryRoot rev-parse --show-toplevel
if ($LASTEXITCODE -ne 0 -or [IO.Path]::GetFullPath($gitRoot) -ne [IO.Path]::GetFullPath($repositoryRoot)) {
    throw 'RepositoryPath must be the site repository root.'
}
$head = & git -C $repositoryRoot rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $head -ine $ExpectedCommit) {
    throw 'Checkout no longer matches the recording source commit.'
}
$status = & git -C $repositoryRoot status --porcelain --untracked-files=normal
if ($LASTEXITCODE -ne 0 -or $status) {
    throw 'Recording persistence requires a clean checkout.'
}
& git -C $repositoryRoot fetch --no-tags origin $Branch
if ($LASTEXITCODE -ne 0) {
    throw 'Could not inspect the destination branch.'
}
$remoteHead = & git -C $repositoryRoot rev-parse FETCH_HEAD
if ($LASTEXITCODE -ne 0 -or $remoteHead -ine $ExpectedCommit) {
    throw 'Destination branch changed during recording. Rerun the refresh against its latest commit.'
}
foreach ($item in Get-ChildItem -LiteralPath $artifactRoot -Force) {
    if ($item.Name -cnotin @('documentation', 'site.json')) {
        throw "Unexpected recording artifact resource: $($item.Name)"
    }
}
$config = Get-Content -LiteralPath (Join-Path $artifactRoot site.json) -Raw | ConvertFrom-Json
$existing = Get-Content -LiteralPath (Join-Path $repositoryRoot site.json) -Raw | ConvertFrom-Json
if ((($config.modules.slug | Sort-Object) -join ',') -cne (($existing.modules.slug | Sort-Object) -join ',')) {
    throw 'Recording artifact changes the configured module set.'
}
$copies = [Collections.Generic.List[object]]::new()
foreach ($module in $config.modules) {
    $current = $existing.modules | Where-Object slug -CEQ $module.slug
    if ($module.documentationPath -cne $current.documentationPath -or $module.documentationPath -cne "documentation/$($module.slug)") {
        throw 'Recording package destination is not an owned module directory.'
    }
    $packageRoot = Join-Path $artifactRoot $module.documentationPath
    $indexPath = Join-Path $packageRoot rewind-docs.json
    $index = Get-Content -LiteralPath $indexPath -Raw | ConvertFrom-Json
    if ($index.format -ne 'rewind-docs' -or $index.version -ne 1 -or $index.id -cne $module.slug -or $index.module.version -cne $module.version) {
        throw 'Recording package identity differs from site configuration.'
    }
    foreach ($resource in $index.files) {
        $source = [IO.Path]::GetFullPath($resource.path, $packageRoot)
        $relative = [IO.Path]::GetRelativePath($packageRoot, $source)
        if ([IO.Path]::IsPathRooted($resource.path) -or $relative -eq '..' -or $relative.StartsWith('..\') -or $relative.StartsWith('../')) {
            throw 'Recording artifact resource escapes its package.'
        }
        if ((Get-FileHash -LiteralPath $source).Hash -ine $resource.sha256) {
            throw 'Recording artifact hash mismatch.'
        }
        $copies.Add(@{ Source = $source; Target = Join-Path $repositoryRoot "$($module.documentationPath)/$($resource.path)" })
    }
    $copies.Add(@{ Source = $indexPath; Target = Join-Path $repositoryRoot "$($module.documentationPath)/rewind-docs.json" })
}
$copies.Add(@{ Source = Join-Path $artifactRoot site.json; Target = Join-Path $repositoryRoot site.json })
if (-not $PSCmdlet.ShouldProcess("$repositoryRoot -> origin/$Branch", 'Commit and push validated documentation recordings')) {
    return
}
foreach ($copy in $copies) {
    [void][IO.Directory]::CreateDirectory((Split-Path $copy.Target -Parent))
    [IO.File]::Copy($copy.Source, $copy.Target, $true)
}
for ($offset = 0; $offset -lt $copies.Count; $offset += 16) {
    $paths = @($copies | Select-Object -Skip $offset -First 16 | ForEach-Object { [IO.Path]::GetRelativePath($repositoryRoot, $_.Target).Replace('\', '/') })
    & git -C $repositoryRoot add --force -- @paths
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not stage recording artifacts.'
    }
}
& git -C $repositoryRoot diff --cached --quiet -- documentation site.json
if ($LASTEXITCODE -eq 0) {
    [pscustomobject]@{ Changed = $false; Commit = $head }
    return
}
if ($LASTEXITCODE -ne 1) {
    throw 'Could not inspect staged recording changes.'
}
& git -C $repositoryRoot -c 'user.name=github-actions[bot]' -c 'user.email=41898282+github-actions[bot]@users.noreply.github.com' commit -m 'docs: refresh recorded examples'
if ($LASTEXITCODE -ne 0) {
    throw 'Could not commit recording artifacts.'
}
& git -C $repositoryRoot push origin "HEAD:refs/heads/$Branch"
if ($LASTEXITCODE -ne 0) {
    throw 'Recording commit was not pushed. No force push was attempted; retain the review artifact and rerun from the current branch head.'
}
$savedCommit = & git -C $repositoryRoot rev-parse HEAD
[pscustomobject]@{ Changed = $true; Commit = $savedCommit }
