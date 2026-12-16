<#
.SYNOPSIS
Restores the site's pinned inputs for recording on a clean Linux or Windows runner.
.DESCRIPTION
Downloads SHA-256 locked Gallery packages and the official PowerShell runtime,
extracts the reviewed recorder, builds API fixtures, and fetches the pinned
PowerShell/PowerShell snapshot. All outputs stay in a new destination directory.
.PARAMETER Module
One configured module, or all. TerminalSessions requires Windows.
.PARAMETER Destination
New directory for runtime, recorder, modules, plan, examples and integrity evidence.
.PARAMETER SiteRoot
Website checkout containing the standalone module inputs.
.PARAMETER ModuleLockPath
Optional staged release lock for the selected module.
.EXAMPLE
pwsh.exe -NoProfile -File ./tools/Initialize-RecordingInput.ps1 -Destination ./.local/inputs
.EXAMPLE
pwsh.exe -NoProfile -File ./tools/Initialize-RecordingInput.ps1 -Destination D:/recording-inputs
.OUTPUTS
The full path to the restored input directory.
.NOTES
Requires Linux or Windows, PowerShell 7, Git, .NET SDK 10 and outbound HTTPS.
Does not upload, publish or modify module repositories.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Destination,
    [string]$Module = 'all',
    [string]$SiteRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$ModuleLockPath
)

$ErrorActionPreference = 'Stop'
if (-not $IsWindows -and -not $IsLinux) {
    throw 'Recording inputs require a Windows or Linux runner.'
}
if ($Module -eq 'TerminalSessions' -and -not $IsWindows) {
    throw 'TerminalSessions requires a Windows recording runner.'
}
$destinationPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if (Test-Path -LiteralPath $destinationPath) {
    throw 'Choose a new input destination.'
}
$config = & (Join-Path $PSScriptRoot Get-SiteConfiguration.ps1) -SiteRoot $SiteRoot -Module $(if ($Module -ne 'all') { $Module })
if ($Module -ne 'all') {
    $resolvedPlan = & (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $Module -SiteRoot $SiteRoot
    $Module = $resolvedPlan.modules[0].slug
}
$lock = & (Join-Path $PSScriptRoot Get-RecordingLock.ps1) -Module $Module -SiteRoot $SiteRoot -ModuleLockPath $ModuleLockPath
if ($lock.version -ne 1) {
    throw 'Unsupported recording input lock.'
}
[void][IO.Directory]::CreateDirectory($destinationPath)
$downloadRoot = Join-Path $destinationPath downloads
[void][IO.Directory]::CreateDirectory($downloadRoot)
$moduleRoot = Join-Path $destinationPath modules
[void][IO.Directory]::CreateDirectory($moduleRoot)
$runtimeInput = if ($IsLinux) { $lock.linuxRuntime } else { $lock.runtime }
$downloads = @([pscustomobject]@{
    Name = 'powershell'
    Url = $runtimeInput.url
    Sha256 = $runtimeInput.sha256
    Output = (Join-Path $destinationPath powershell)
})
foreach ($package in $lock.packages) {
    if ($package.slug -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$' -or $package.name -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]*$') {
        throw 'A locked package does not match its configured Gallery module.'
    }
    $registration = $config.modules | Where-Object { ($_.documentationId ?? $_.slug) -ieq $package.slug }
    $packageModulePath = $registration.modulePath ?? "$($package.slug)/$($package.name).psd1"
    $manifestPath = [IO.Path]::GetFullPath((Join-Path $moduleRoot $packageModulePath))
    if (-not $manifestPath.StartsWith($moduleRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'A module plan escapes the restored artifact root.'
    }
    $downloads += [pscustomobject]@{
        Name = $package.slug
        Url = $package.url
        Sha256 = $package.sha256
        Output = (Split-Path $manifestPath -Parent)
    }
}
foreach ($download in $downloads) {
    $downloadUri = [uri]$download.Url
    if ($downloadUri.Scheme -ne 'https' -or $download.Sha256 -notmatch '^[a-f0-9]{64}$') {
        throw 'Expected an HTTPS URL and SHA-256 digest in the input lock.'
    }
    $tarArchive = $download.Url.EndsWith('.tar.gz', [StringComparison]::Ordinal)
    $archivePath = Join-Path $downloadRoot ($download.Name + $(if ($tarArchive) { '.tar.gz' } else { '.zip' }))
    Invoke-WebRequest -Uri $downloadUri -OutFile $archivePath
    if ((Get-FileHash -LiteralPath $archivePath).Hash -ine $download.Sha256) {
        throw "Input integrity failed: $($download.Name)"
    }
    if ($tarArchive) {
        [void][IO.Directory]::CreateDirectory($download.Output)
        $archiveStream = [IO.File]::OpenRead($archivePath)
        $gzipStream = [IO.Compression.GZipStream]::new($archiveStream, [IO.Compression.CompressionMode]::Decompress)
        try {
            [System.Formats.Tar.TarFile]::ExtractToDirectory($gzipStream, $download.Output, $false)
        }
        finally {
            $gzipStream.Dispose()
            $archiveStream.Dispose()
        }
    }
    else {
        [IO.Compression.ZipFile]::ExtractToDirectory($archivePath, $download.Output)
    }
}
# The published ISpy manifest selects a binary by edition. Rewind reads manifest
# data without evaluating expressions; freeze the existing Core branch only.
if ($Module -in @('all', 'ISpy')) {
    $ispyManifest = Join-Path $moduleRoot ISpy/ISpy.psd1
    $originalManifestHash = (Get-FileHash -LiteralPath $ispyManifest).Hash.ToLowerInvariant()
    $manifestText = [IO.File]::ReadAllText($ispyManifest)
    $rootSelection = 'RootModule\s*=\s*if\s*\(\$PSEdition\s*-eq\s*''Core''\)\s*\{\s*''net10\.0/ISpy\.dll''\s*\}\s*else\s*\{\s*''netstandard2\.0/ISpy\.dll''\s*\}'
    if ([regex]::Matches($manifestText, $rootSelection).Count -ne 1) {
        throw 'The reviewed ISpy edition-selection manifest changed; review its normalization.'
    }
    [IO.File]::WriteAllText($ispyManifest, [regex]::Replace($manifestText, $rootSelection, "RootModule = 'net10.0/ISpy.dll'"))
    [ordered]@{
        module = 'ISpy'
        transformation = 'Freeze the published PSEdition Core RootModule branch for the PowerShell 7 recorder; binaries are unchanged.'
        originalManifestSha256 = $originalManifestHash
        recordingManifestSha256 = (Get-FileHash -LiteralPath $ispyManifest).Hash.ToLowerInvariant()
    } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $destinationPath restoration.json)
}
$recorderPath = Join-Path $siteRoot $lock.recorder.path
if ((Get-FileHash -LiteralPath $recorderPath).Hash -ine $lock.recorder.sha256) {
    throw 'Recorder integrity failed.'
}
# The recorder archive holds the Rewind and Rewind.Docs module folders.
[IO.Compression.ZipFile]::ExtractToDirectory($recorderPath, (Join-Path $destinationPath recorder))
$bundleInputs = Join-Path $destinationPath input
[void][IO.Directory]::CreateDirectory($bundleInputs)
Copy-Item -LiteralPath (Join-Path $siteRoot input/shared-presentation) -Destination $bundleInputs -Recurse
# One self-contained plan; catalog and example paths are relative to the bundle.
$entries = foreach ($registration in $config.modules | Where-Object { $Module -eq 'all' -or ($_.documentationId ?? $_.slug) -ieq $Module }) {
    $identity = $registration.documentationId ?? $registration.slug
    Copy-Item -LiteralPath (Join-Path $siteRoot "input/$identity") -Destination $bundleInputs -Recurse
    $entry = if ($resolvedPlan) { $resolvedPlan.modules[0] } else {
        (& (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $registration.slug -SiteRoot $SiteRoot).modules[0]
    }
    if ($ModuleLockPath) {
        Copy-Item -LiteralPath $ModuleLockPath -Destination (Join-Path $bundleInputs "$identity/module.lock.json")
    }
    foreach ($name in 'manifestPath', 'examplesPath') {
        if ($entry.$name) {
            $entry.$name = [IO.Path]::GetRelativePath($siteRoot, $entry.$name).Replace('\', '/')
        }
    }
    $entry
}
@{ version = 1; modules = @($entries) } | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath (Join-Path $destinationPath plan.json) -Encoding utf8NoBOM
$lock | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath (Join-Path $destinationPath recording-inputs.lock.json)
foreach ($variant in $(if ($Module -in @('all', 'ISpy')) { 'before', 'after' })) {
    $projectPath = Join-Path $destinationPath "input/ISpy/examples/assemblies/$variant/DemoLibrary.csproj"
    & dotnet build $projectPath --configuration Release --output (Join-Path $moduleRoot "ApiFixture/$variant")
    if ($LASTEXITCODE -ne 0) {
        throw "API fixture build failed: $variant"
    }
}
if ($Module -in @('all', 'fullscreen')) {
    $provenance = Get-Content -LiteralPath (Join-Path $siteRoot input/fullscreen/examples/PowerShell.repository.json) -Raw | ConvertFrom-Json
    & (Join-Path $PSScriptRoot New-PowerShellRepositorySnapshot.ps1) -Commit $provenance.commit -Branch master -HistoryDepth $provenance.historyDepth -Destination (Join-Path $moduleRoot PublicGit)
}
foreach ($entry in $entries) {
    if ($Module -ne 'all' -and $entry.slug -ine $Module) {
        continue
    }
    if (-not (Test-Path -LiteralPath (Join-Path $moduleRoot $entry.modulePath))) {
        throw "Restored module artifact is missing: $($entry.slug)"
    }
    foreach ($dependencyPath in $entry.dependencies.PSObject.Properties.Value) {
        if (-not (Test-Path -LiteralPath (Join-Path $moduleRoot $dependencyPath))) {
            throw "Restored dependency is missing: $dependencyPath"
        }
    }
}
$index = Get-ChildItem -LiteralPath $destinationPath -Recurse -File | ForEach-Object {
    [pscustomobject]@{
        path = [IO.Path]::GetRelativePath($destinationPath, $_.FullName).Replace('\', '/')
        sha256 = (Get-FileHash -LiteralPath $_.FullName).Hash.ToLowerInvariant()
    }
}
ConvertTo-Json -InputObject @($index) -Depth 4 | Set-Content -LiteralPath (Join-Path $destinationPath inputs.sha256.json)
$destinationPath
