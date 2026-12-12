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
New directory for runtime, modules, plans, examples and integrity evidence.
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
    [string]$Module = 'all'
)

$ErrorActionPreference = 'Stop'
if (-not $IsWindows -and -not $IsLinux) {
    throw 'Recording inputs require a Windows or Linux runner.'
}
if ($Module -eq 'TerminalSessions' -and -not $IsWindows) {
    throw 'TerminalSessions requires a Windows recording runner.'
}
$siteRoot = Split-Path $PSScriptRoot -Parent
$destinationPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if (Test-Path -LiteralPath $destinationPath) {
    throw 'Choose a new input destination.'
}
$lock = Get-Content -LiteralPath (Join-Path $siteRoot recording-inputs.lock.json) -Raw | ConvertFrom-Json
if ($lock.version -ne 1) {
    throw 'Unsupported recording input lock.'
}
$config = Get-Content -LiteralPath (Join-Path $siteRoot site.json) -Raw | ConvertFrom-Json
if (@($lock.packages).Count -ne @($config.modules).Count) {
    throw 'Gallery input lock does not match the site module set.'
}
if ($Module -ne 'all') {
    $resolvedPlan = & (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $Module
    $Module = $resolvedPlan.modules[0].slug
}
$requiredPackages = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
if ($Module -ne 'all') {
    [void]$requiredPackages.Add($Module)
    $selectedPlan = $resolvedPlan
    foreach ($dependencyPath in $selectedPlan.modules[0].dependencies.PSObject.Properties.Value) {
        $dependencyName = ($dependencyPath -split '[/\\]')[0]
        if ($dependencyName -in $config.modules.slug) {
            [void]$requiredPackages.Add($dependencyName)
        }
    }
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
    if ($Module -ne 'all' -and -not $requiredPackages.Contains($package.slug)) {
        continue
    }
    $siteModule = $config.modules | Where-Object { $_.slug -ieq $package.slug -or $_.documentationId -ieq $package.slug }
    if (-not $siteModule -or $siteModule.package -ine $package.name -or $siteModule.version -ne $package.version -or $package.slug -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$') {
        throw 'A locked package does not match its configured Gallery module.'
    }
    $modulePlan = & (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $package.slug
    $manifestPath = [IO.Path]::GetFullPath((Join-Path $moduleRoot $modulePlan.modules[0].modulePath))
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
[IO.Compression.ZipFile]::ExtractToDirectory($recorderPath, (Join-Path $destinationPath Rewind))
Copy-Item -LiteralPath (Join-Path $siteRoot examples) -Destination (Join-Path $destinationPath examples) -Recurse
$modulePlans = foreach ($registration in $config.modules) {
    $modulePlan = & (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $registration.slug
    $entry = $modulePlan.modules[0]
    $relativePlan = "examples/$($entry.slug)/plan.json"
    $planDirectory = Join-Path $destinationPath "examples/$($entry.slug)"
    [void][IO.Directory]::CreateDirectory($planDirectory)
    if ($entry.manifestPath) {
        $entry.manifestPath = [IO.Path]::GetRelativePath((Join-Path $siteRoot "examples/$($entry.slug)"), $entry.manifestPath).Replace('\', '/')
    }
    else {
        $entry.examplesPath = '.'
    }
    $modulePlan | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath (Join-Path $destinationPath $relativePlan) -Encoding utf8NoBOM
    $relativePlan
}
@{ version = 1; modulePlans = @($modulePlans) } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $destinationPath plan.json) -Encoding utf8NoBOM
Copy-Item -LiteralPath (Join-Path $siteRoot recording-inputs.lock.json) -Destination $destinationPath
foreach ($variant in $(if ($Module -in @('all', 'ISpy')) { 'before', 'after' })) {
    $projectPath = Join-Path $destinationPath "examples/ISpy/assemblies/$variant/DemoLibrary.csproj"
    & dotnet build $projectPath --configuration Release --output (Join-Path $moduleRoot "ApiFixture/$variant")
    if ($LASTEXITCODE -ne 0) {
        throw "API fixture build failed: $variant"
    }
}
if ($Module -in @('all', 'Fullscreen')) {
    $provenance = Get-Content -LiteralPath (Join-Path $siteRoot examples/Fullscreen/PowerShell.repository.json) -Raw | ConvertFrom-Json
    & (Join-Path $PSScriptRoot New-PowerShellRepositorySnapshot.ps1) -Commit $provenance.commit -Branch master -HistoryDepth $provenance.historyDepth -Destination (Join-Path $moduleRoot PublicGit)
}
$planIndex = Get-Content -LiteralPath (Join-Path $destinationPath plan.json) -Raw | ConvertFrom-Json
foreach ($modulePlanPath in $planIndex.modulePlans) {
    $modulePlan = Get-Content -LiteralPath (Join-Path $destinationPath $modulePlanPath) -Raw | ConvertFrom-Json
    foreach ($entry in $modulePlan.modules) {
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
}
$index = Get-ChildItem -LiteralPath $destinationPath -Recurse -File | ForEach-Object {
    [pscustomobject]@{
        path = [IO.Path]::GetRelativePath($destinationPath, $_.FullName).Replace('\', '/')
        sha256 = (Get-FileHash -LiteralPath $_.FullName).Hash.ToLowerInvariant()
    }
}
ConvertTo-Json -InputObject @($index) -Depth 4 | Set-Content -LiteralPath (Join-Path $destinationPath inputs.sha256.json)
$destinationPath
