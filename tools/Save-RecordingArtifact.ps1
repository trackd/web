<#
.SYNOPSIS
Commits validated CI recording packages back to the documentation repository.
.DESCRIPTION
Accepts versioned module packages and module-scoped release locks. Verifies all hashes,
requires a clean checkout at the recording run's source commit, and pushes a
normal fast-forward commit. Never stages runtime downloads or recorder binaries.
.PARAMETER ArtifactPath
Downloaded documentation-recording-source artifact directory.
.PARAMETER ExpectedCommit
Commit from which the recording job ran.
.PARAMETER RepositoryPath
Clean site checkout. Defaults to this script's repository root.
.PARAMETER ModuleName
Persist only this module and allow independent module commits to advance main.
.PARAMETER Version
Exact refreshed version when recording a release, including a missing archive.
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
    [string]$Branch = 'main',
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_-]*$')]
    [string]$ModuleName,
    [string]$Version
)
$ErrorActionPreference = 'Stop'
if ($Version -and -not $ModuleName) { throw 'Select one module when persisting a release.' }
if ($env:GITHUB_ACTIONS -cne 'true' -and -not $WhatIfPreference) {
    throw 'Recording persistence is CI-only. Run Record module in GitHub Actions; local artifacts are for review only.'
}
$repositoryRoot = (Resolve-Path -LiteralPath $RepositoryPath).Path
$artifactRoot = (Resolve-Path -LiteralPath $ArtifactPath).Path
$config = & (Join-Path $PSScriptRoot Get-SiteConfiguration.ps1) -SiteRoot $repositoryRoot -Module $ModuleName
if ($ModuleName) {
    $selected = @($config.modules | Where-Object { $_.slug -ieq $ModuleName -or $_.documentationId -ieq $ModuleName })
    if ($selected.Count -ne 1) { throw 'Choose one registered module.' }
    $ModuleName = $selected[0].documentationId ?? $selected[0].slug
}
function Test-IndependentModuleChange {
    param([string]$Path)
    if ($Path -match '^output/modules/([^/]+)/' -or $Path -match '^input/([^/]+)/module\.lock\.json$') {
        return $Matches[1] -ine $ModuleName
    }
    return $false
}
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
if ($LASTEXITCODE -ne 0) {
    throw 'Could not resolve the destination branch.'
}
if ($remoteHead -ine $ExpectedCommit -and $ModuleName) {
    $changedPaths = & git -C $repositoryRoot diff --name-only $ExpectedCommit $remoteHead
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not compare the recording source to the destination branch.'
    }
    foreach ($changedPath in $changedPaths) {
        if ($changedPath -ceq 'site.json') {
            $baseText = & git -C $repositoryRoot show "${ExpectedCommit}:site.json"
            if ($LASTEXITCODE -ne 0) { throw 'Could not read the recording source configuration.' }
            $remoteText = & git -C $repositoryRoot show "${remoteHead}:site.json"
            if ($LASTEXITCODE -ne 0) { throw 'Could not read the current site configuration.' }
            $baseConfig = ($baseText -join "`n") | ConvertFrom-Json | ConvertTo-Json -Depth 100 -Compress
            $remoteConfig = ($remoteText -join "`n") | ConvertFrom-Json | ConvertTo-Json -Depth 100 -Compress
            if ($baseConfig -ceq $remoteConfig) {
                continue
            }
        }
        if (-not (Test-IndependentModuleChange $changedPath)) {
            throw 'Destination branch changed recording inputs or this module during recording. Rerun from its latest commit.'
        }
    }
}
elseif ($remoteHead -ine $ExpectedCommit) {
    throw 'Destination branch changed during recording. Rerun the refresh against its latest commit.'
}
foreach ($item in Get-ChildItem -LiteralPath $artifactRoot -Force) {
    if ($item.Name -cnotin @('output', 'input')) {
        throw "Unexpected recording artifact resource: $($item.Name)"
    }
}
$copies = [Collections.Generic.List[object]]::new()
$obsolete = [Collections.Generic.List[string]]::new()
$selectedModules = @($config.modules | Where-Object { -not $ModuleName -or $_.slug -ieq $ModuleName -or $_.documentationId -ieq $ModuleName })
if ($selectedModules.Count -eq 0) { throw 'Recording artifact does not contain the selected module.' }
foreach ($module in $selectedModules) {
    $identity = $module.documentationId ?? $module.slug
    $lockRelative = "input/$identity/module.lock.json"
    $artifactLock = Join-Path $artifactRoot $lockRelative
    $lockPath = Join-Path $repositoryRoot $lockRelative
    $currentLock = if ($module.firstVersion -and $Version -and !(Test-Path -LiteralPath $lockPath)) {
        if ([version]$Version -lt [version]$module.firstVersion) { throw 'Release precedes the first supported version.' }
        @{ version = 1; packages = @() }
    }
    else { Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json -AsHashtable }
    $nextLock = if (Test-Path -LiteralPath $artifactLock) { Get-Content -LiteralPath $artifactLock -Raw | ConvertFrom-Json -AsHashtable } else { $currentLock }
    $selected = @($nextLock.packages | Where-Object slug -IEQ $identity)
    if ($nextLock.version -ne 1 -or $selected.Count -ne 1 -or $selected[0].name -ine $module.package -or $selected[0].sha256 -notmatch '^[a-f0-9]{64}$' -or $selected[0].url -cne "https://www.powershellgallery.com/api/v2/package/$($module.package)/$($selected[0].version)") {
        throw 'Release lock differs from the validated module package.'
    }
    $previousDependencies = @($currentLock.packages | Where-Object slug -INE $identity | Sort-Object slug)
    $nextDependencies = @($nextLock.packages | Where-Object slug -INE $identity | Sort-Object slug)
    if ((ConvertTo-Json -InputObject $previousDependencies -Depth 40 -Compress) -cne (ConvertTo-Json -InputObject $nextDependencies -Depth 40 -Compress)) {
        throw 'Release artifact changes unrelated recording inputs.'
    }
    $targetVersion = if ($Version) { $Version } else { $selected[0].version }
    if ($targetVersion -cne $selected[0].version -and
        (ConvertTo-Json -InputObject $nextLock -Depth 40 -Compress) -cne (ConvertTo-Json -InputObject $currentLock -Depth 40 -Compress)) {
        throw 'A recording for a missing archive cannot change the active module lock.'
    }
    if ($targetVersion -notmatch '^\d+(?:\.\d+){1,3}(?:-[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*)?$') { throw 'Invalid package version.' }
    $packageRelative = "output/modules/$identity/$targetVersion"
    if ($targetVersion -cne (Split-Path $module.documentationPath -Leaf) -and (Test-Path (Join-Path $repositoryRoot "$packageRelative/rewind-docs.json"))) {
        throw 'Refusing to overwrite an archived module version.'
    }
    $packageRoot = Join-Path $artifactRoot $packageRelative
    $indexPath = Join-Path $packageRoot rewind-docs.json
    $index = Get-Content -LiteralPath $indexPath -Raw | ConvertFrom-Json
    if ($index.format -ne 'rewind-docs' -or $index.version -ne 3 -or $index.captureStatus -cne 'Complete' -or $index.id -cne $identity -or $index.module.version -cne $targetVersion) {
        throw 'Recording package identity differs from site configuration.'
    }
    $kept = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    [void]$kept.Add('rewind-docs.json')
    foreach ($resource in $index.files) {
        $source = [IO.Path]::GetFullPath($resource.path, $packageRoot)
        $relative = [IO.Path]::GetRelativePath($packageRoot, $source)
        if ([IO.Path]::IsPathRooted($resource.path) -or $relative -eq '..' -or $relative.StartsWith('..\') -or $relative.StartsWith('../')) {
            throw 'Recording artifact resource escapes its package.'
        }
        if (-not $kept.Add($resource.path)) { throw 'Duplicate recording artifact resource.' }
        if ((Get-FileHash -LiteralPath $source).Hash -ine $resource.sha256) { throw 'Recording artifact hash mismatch.' }
        $copies.Add(@{ Source = $source; Target = Join-Path $repositoryRoot "$packageRelative/$($resource.path)" })
    }
    $copies.Add(@{ Source = $indexPath; Target = Join-Path $repositoryRoot "$packageRelative/rewind-docs.json" })
    if (Test-Path -LiteralPath $artifactLock) { $copies.Add(@{ Source = $artifactLock; Target = Join-Path $repositoryRoot $lockRelative }) }
    $tracked = & git -C $repositoryRoot ls-files -- "$packageRelative/"
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect previous generated package files.' }
    foreach ($path in $tracked) {
        if (-not $path.StartsWith($packageRelative + '/', [StringComparison]::Ordinal)) { throw 'Unexpected generated package path.' }
        if (-not $kept.Contains($path.Substring($packageRelative.Length + 1))) { $obsolete.Add($path) }
    }
}
# Every uploaded input except the selected release lock must match the checkout.
$artifactInputs = Join-Path $artifactRoot input
if (Test-Path -LiteralPath $artifactInputs) {
    foreach ($file in Get-ChildItem -LiteralPath $artifactInputs -File -Recurse) {
        $relative = [IO.Path]::GetRelativePath($artifactRoot, $file.FullName).Replace('\', '/')
        if ($relative -in @($copies | ForEach-Object { [IO.Path]::GetRelativePath($repositoryRoot, $_.Target).Replace('\', '/') })) { continue }
        $original = Join-Path $repositoryRoot $relative
        # Windows captures and Linux persistence check out the same JSON with different EOLs.
        # Compare source text here; generated package resources still require exact hashes.
        if (-not (Test-Path -LiteralPath $original) -or
            [IO.File]::ReadAllText($file.FullName).Replace("`r`n", "`n") -cne [IO.File]::ReadAllText($original).Replace("`r`n", "`n")) {
            throw 'Release artifact changes unrelated recording inputs.'
        }
    }
}
if (-not $PSCmdlet.ShouldProcess("$repositoryRoot -> origin/$Branch", 'Commit and push validated documentation recordings')) {
    return
}
if ($remoteHead -ine $ExpectedCommit) {
    & git -C $repositoryRoot checkout --quiet --detach $remoteHead
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not advance the clean checkout to the verified destination commit.'
    }
    $head = $remoteHead
}
foreach ($copy in $copies) {
    [void][IO.Directory]::CreateDirectory((Split-Path $copy.Target -Parent))
    [IO.File]::Copy($copy.Source, $copy.Target, $true)
}
foreach ($path in $obsolete) {
    & git -C $repositoryRoot rm --quiet -- $path
    if ($LASTEXITCODE -ne 0) { throw 'Could not remove obsolete generated package file.' }
}
for ($offset = 0; $offset -lt $copies.Count; $offset += 16) {
    $paths = @($copies | Select-Object -Skip $offset -First 16 | ForEach-Object { [IO.Path]::GetRelativePath($repositoryRoot, $_.Target).Replace('\', '/') })
    & git -C $repositoryRoot add --force -- @paths
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not stage recording artifacts.'
    }
    # Re-read tracked content even if the copy preserved the file size and timestamp.
    & git -C $repositoryRoot add --renormalize -- @paths
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not refresh staged recording artifacts.'
    }
}
& git -C $repositoryRoot diff --cached --quiet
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
for ($attempt = 1; $attempt -le 5; $attempt++) {
    & git -C $repositoryRoot push origin "HEAD:refs/heads/$Branch"
    if ($LASTEXITCODE -eq 0) {
        break
    }
    if (-not $ModuleName -or $attempt -eq 5) {
        throw 'Recording commit was not pushed. Retain the review artifact and rerun from the current branch head.'
    }
    Start-Sleep -Milliseconds (250 * $attempt)
    & git -C $repositoryRoot fetch --no-tags origin $Branch
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not inspect a concurrent recording commit.'
    }
    $nextHead = & git -C $repositoryRoot rev-parse FETCH_HEAD
    if ($nextHead -eq $remoteHead) { continue }
    $changedPaths = & git -C $repositoryRoot diff --name-only $remoteHead $nextHead
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not compare concurrent recording changes.'
    }
    foreach ($changedPath in $changedPaths) {
        if (-not (Test-IndependentModuleChange $changedPath)) {
            throw 'Concurrent changes affect recording inputs or this module. Rerun from the current branch head.'
        }
    }
    & git -C $repositoryRoot rebase $nextHead
    if ($LASTEXITCODE -ne 0) {
        throw 'Concurrent recording changes could not be rebased. Retain the review artifact.'
    }
    $remoteHead = $nextHead
}
$savedCommit = & git -C $repositoryRoot rev-parse HEAD
[pscustomobject]@{ Changed = $true; Commit = $savedCommit }
