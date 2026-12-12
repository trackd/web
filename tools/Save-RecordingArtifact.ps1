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
.PARAMETER ModuleName
Persist only this module and allow independent module commits to advance main.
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
    [string]$ModuleName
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
        if (-not $changedPath.StartsWith('documentation/', [StringComparison]::Ordinal) -or $changedPath.StartsWith("documentation/$ModuleName/", [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Destination branch changed recording inputs or this module during recording. Rerun from its latest commit.'
        }
    }
}
elseif ($remoteHead -ine $ExpectedCommit) {
    throw 'Destination branch changed during recording. Rerun the refresh against its latest commit.'
}
foreach ($item in Get-ChildItem -LiteralPath $artifactRoot -Force) {
    if ($item.Name -cnotin @('documentation', 'site.json', 'recording-inputs.lock.json', 'gallery-packages.json')) {
        throw "Unexpected recording artifact resource: $($item.Name)"
    }
}
$config = Get-Content -LiteralPath (Join-Path $artifactRoot site.json) -Raw | ConvertFrom-Json
$existing = Get-Content -LiteralPath (Join-Path $repositoryRoot site.json) -Raw | ConvertFrom-Json
if ((($config.modules.slug | Sort-Object) -join ',') -cne (($existing.modules.slug | Sort-Object) -join ',')) {
    throw 'Recording artifact changes the configured module set.'
}
$copies = [Collections.Generic.List[object]]::new()
$obsolete = [Collections.Generic.List[string]]::new()
if ($ModuleName -and -not @($config.modules | Where-Object { $_.slug -ieq $ModuleName -or $_.documentationId -ieq $ModuleName }).Count) {
    throw 'Recording artifact does not contain the selected module.'
}
foreach ($module in $config.modules) {
    if ($ModuleName -and $module.slug -ine $ModuleName -and $module.documentationId -ine $ModuleName) {
        continue
    }
    $current = $existing.modules | Where-Object slug -CEQ $module.slug
    $documentationId = if ($module.documentationId) { $module.documentationId } else { $module.slug }
    $currentDocumentationId = if ($current.documentationId) { $current.documentationId } else { $current.slug }
    if ($documentationId -cne $currentDocumentationId -or $module.documentationPath -cne $current.documentationPath -or $module.documentationPath -cne "documentation/$documentationId") {
        throw 'Recording package destination is not an owned module directory.'
    }
    $packageRoot = Join-Path $artifactRoot $module.documentationPath
    $indexPath = Join-Path $packageRoot rewind-docs.json
    $index = Get-Content -LiteralPath $indexPath -Raw | ConvertFrom-Json
    if ($index.format -ne 'rewind-docs' -or $index.version -notin @(1, 2) -or $index.id -cne $documentationId -or $index.module.version -cne $module.version) {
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
    $kept = @($index.files.path) + 'rewind-docs.json'
    $tracked = & git -C $repositoryRoot ls-files -- "$($module.documentationPath)/"
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect previous generated package files.' }
    foreach ($path in $tracked) {
        if (-not $path.StartsWith($module.documentationPath + '/', [StringComparison]::Ordinal)) { throw 'Unexpected generated package path.' }
        if ($path.Substring($module.documentationPath.Length + 1) -cnotin $kept) { $obsolete.Add($path) }
    }
}
$copies.Add(@{ Source = Join-Path $artifactRoot site.json; Target = Join-Path $repositoryRoot site.json })
$artifactLock = Join-Path $artifactRoot recording-inputs.lock.json
if (Test-Path -LiteralPath $artifactLock) {
    if (-not $ModuleName) {
        throw 'Release lock persistence requires one selected module.'
    }
    $existingLockPath = Join-Path $repositoryRoot recording-inputs.lock.json
    $oldLock = Get-Content -LiteralPath $existingLockPath -Raw | ConvertFrom-Json -AsHashtable
    $newLock = Get-Content -LiteralPath $artifactLock -Raw | ConvertFrom-Json -AsHashtable
    $selected = @($newLock.packages | Where-Object slug -IEQ $ModuleName)
    $registration = $config.modules | Where-Object { $_.slug -ieq $ModuleName -or $_.documentationId -ieq $ModuleName }
    if ($selected.Count -ne 1 -or $selected[0].name -ine $registration.package -or $selected[0].version -cne $registration.version -or $selected[0].sha256 -notmatch '^[a-f0-9]{64}$' -or $selected[0].url -cne "https://www.powershellgallery.com/api/v2/package/$($registration.package)/$($registration.version)") {
        throw 'Release lock differs from the validated module package.'
    }
    $oldLock.packages = @($oldLock.packages | Where-Object slug -INE $ModuleName | Sort-Object slug)
    $newLock.packages = @($newLock.packages | Where-Object slug -INE $ModuleName | Sort-Object slug)
    if (($oldLock | ConvertTo-Json -Depth 40 -Compress) -cne ($newLock | ConvertTo-Json -Depth 40 -Compress)) {
        throw 'Release artifact changes unrelated recording inputs.'
    }
    $copies.Add(@{ Source = $artifactLock; Target = $existingLockPath })
}
$artifactGallery = Join-Path $artifactRoot gallery-packages.json
if (Test-Path -LiteralPath $artifactGallery) {
    if (-not (Test-Path -LiteralPath $artifactLock)) {
        throw 'Gallery evidence requires a validated release lock.'
    }
    $existingGalleryPath = Join-Path $repositoryRoot content/gallery-packages.json
    $oldGallery = Get-Content -LiteralPath $existingGalleryPath -Raw | ConvertFrom-Json -AsHashtable
    $newGallery = Get-Content -LiteralPath $artifactGallery -Raw | ConvertFrom-Json -AsHashtable
    $selectedEvidence = @($newGallery.packages | Where-Object name -IEQ $registration.package)
    if ($selectedEvidence.Count -ne 1 -or $selectedEvidence[0].version -cne $registration.version -or $selectedEvidence[0].url -cne "https://www.powershellgallery.com/packages/$($registration.package)/$($registration.version)") {
        throw 'Gallery evidence differs from the validated release.'
    }
    [void]$oldGallery.Remove('verifiedAt')
    [void]$newGallery.Remove('verifiedAt')
    $oldGallery.packages = @($oldGallery.packages | Where-Object name -INE $registration.package | Sort-Object name)
    $newGallery.packages = @($newGallery.packages | Where-Object name -INE $registration.package | Sort-Object name)
    if (($oldGallery | ConvertTo-Json -Depth 30 -Compress) -cne ($newGallery | ConvertTo-Json -Depth 30 -Compress)) {
        throw 'Release artifact changes unrelated Gallery evidence.'
    }
    $copies.Add(@{ Source = $artifactGallery; Target = $existingGalleryPath })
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
    & git -C $repositoryRoot fetch --no-tags origin $Branch
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not inspect a concurrent recording commit.'
    }
    $nextHead = & git -C $repositoryRoot rev-parse FETCH_HEAD
    $changedPaths = & git -C $repositoryRoot diff --name-only $remoteHead $nextHead
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not compare concurrent recording changes.'
    }
    foreach ($changedPath in $changedPaths) {
        if (-not $changedPath.StartsWith('documentation/', [StringComparison]::Ordinal) -or $changedPath.StartsWith("documentation/$ModuleName/", [StringComparison]::OrdinalIgnoreCase)) {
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
