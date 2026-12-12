<#
.SYNOPSIS
Creates a pinned PowerShell/PowerShell Git snapshot for the documentation plans.
.DESCRIPTION
Fetches a specified public commit into an owned temporary repository, records its
provenance and packages the working tree with its Git history. No remote writes
or credentials are required.
.PARAMETER Commit
Exact forty-character commit id to fetch.
.PARAMETER Branch
Local branch label used for the pinned snapshot.
.PARAMETER Destination
New artifact directory for PowerShell.zip and provenance.json.
.PARAMETER HistoryDepth
Number of commits to include. Defaults to fifty.
.EXAMPLE
pwsh.exe -NoProfile -File ./tools/New-PowerShellRepositorySnapshot.ps1 -Commit 287c4c2dc248ffd4bfc9a1d8c4a2b83185f21a73 -Branch master -Destination ./modules/PublicGit
.EXAMPLE
pwsh.exe -NoProfile -File ./tools/New-PowerShellRepositorySnapshot.ps1 -Commit 287c4c2dc248ffd4bfc9a1d8c4a2b83185f21a73 -Branch master -HistoryDepth 100 -Destination ./modules/PublicGit-review
.OUTPUTS
Snapshot artifact location and pinned commit.
.NOTES
Requires Git and profileless PowerShell 7. The repository URL is fixed.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[a-fA-F0-9]{40}$')]
    [string]$Commit,
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._/-]*$')]
    [string]$Branch,
    [Parameter(Mandatory)]
    [string]$Destination,
    [ValidateRange(1, 500)]
    [int]$HistoryDepth = 50
)
$ErrorActionPreference = 'Stop'
$destinationPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if (Test-Path -LiteralPath $destinationPath) {
    throw 'Choose a new snapshot destination.'
}
$temporaryRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$work = Join-Path $temporaryRoot ('rewind-public-git-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$emptyConfiguration = Join-Path $work empty.config
Set-Content -LiteralPath $emptyConfiguration -Value ''
$template = Join-Path $work template
[void][IO.Directory]::CreateDirectory($template)
$snapshotRepository = Join-Path $work repository
$git = (Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$previousGitEnvironment = @{}
foreach ($variable in Get-ChildItem Env: | Where-Object Name -Like 'GIT_*') {
    $previousGitEnvironment[$variable.Name] = $variable.Value
    Remove-Item -LiteralPath ('Env:' + $variable.Name)
}
try {
    $env:GIT_TERMINAL_PROMPT = '0'
    $env:GIT_CONFIG_GLOBAL = $emptyConfiguration
    $env:GIT_CONFIG_NOSYSTEM = '1'
    & $git init --quiet "--initial-branch=$Branch" "--template=$template" $snapshotRepository
    if ($LASTEXITCODE -ne 0) { throw 'Could not create the snapshot repository.' }
    & $git -C $snapshotRepository config core.longpaths true
    if ($LASTEXITCODE -ne 0) { throw 'Could not enable long paths in the owned snapshot.' }
    & $git -C $snapshotRepository config core.autocrlf false
    if ($LASTEXITCODE -ne 0) { throw 'Could not set the snapshot line-ending policy.' }
    & $git -C $snapshotRepository remote add origin https://github.com/PowerShell/PowerShell.git
    if ($LASTEXITCODE -ne 0) { throw 'Could not configure the public source.' }
    & $git -C $snapshotRepository fetch --quiet "--depth=$HistoryDepth" origin $Commit
    if ($LASTEXITCODE -ne 0) { throw 'Could not fetch the pinned public commit.' }
    & $git -C $snapshotRepository checkout --quiet -B $Branch FETCH_HEAD
    if ($LASTEXITCODE -ne 0) { throw 'Could not check out the pinned commit.' }
    $resolved = & $git -C $snapshotRepository rev-parse --verify HEAD
    if ($LASTEXITCODE -ne 0 -or $resolved.Trim() -ine $Commit) { throw 'Snapshot revision mismatch.' }
    $status = & $git -C $snapshotRepository status --porcelain --untracked-files=no
    if ($LASTEXITCODE -ne 0 -or $status) { throw 'The snapshot checkout is incomplete or modified.' }
    [void][IO.Directory]::CreateDirectory($destinationPath)
    [IO.Compression.ZipFile]::CreateFromDirectory($snapshotRepository, (Join-Path $destinationPath PowerShell.zip), [IO.Compression.CompressionLevel]::Fastest, $false)
    @{
        repository = 'https://github.com/PowerShell/PowerShell'
        commit = $resolved.Trim()
        branch = $Branch
        historyDepth = $HistoryDepth
        coreAutoCrlf = 'false'
        readOnly = $true
    } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $destinationPath provenance.json)
    [pscustomobject]@{ Path = $destinationPath; Commit = $resolved.Trim() }
}
finally {
    Get-ChildItem Env: | Where-Object Name -Like 'GIT_*' | ForEach-Object { Remove-Item -LiteralPath ('Env:' + $_.Name) }
    foreach ($name in $previousGitEnvironment.Keys) {
        Set-Item -LiteralPath ('Env:' + $name) -Value $previousGitEnvironment[$name]
    }
    $resolvedWork = [IO.Path]::GetFullPath($work)
    if (-not $resolvedWork.StartsWith($temporaryRoot, [StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFileName($resolvedWork) -notmatch '^rewind-public-git-[a-f0-9]{32}$') {
        throw 'Refusing cleanup outside the owned snapshot directory.'
    }
    Get-ChildItem -LiteralPath $resolvedWork -File -Recurse -Force | ForEach-Object { $_.IsReadOnly = $false }
    Remove-Item -LiteralPath $resolvedWork -Recurse -Force
}
