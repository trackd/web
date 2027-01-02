<#
.SYNOPSIS
Records and packages every module in a site recording plan with Rewind.
.DESCRIPTION
For each module: export its help, use the curated catalog (or discover help
examples), record into a reusable cache and export a validated portable package.
Writes coverage.json. Does not install modules or publish a website.
.PARAMETER PlanPath
Version 1 plan whose modules carry slug, modulePath and manifestPath or
examplesPath. Relative paths resolve against the plan's directory.
.PARAMETER ArtifactRoot
Root containing the exact demonstrated module artifacts and dependencies.
.PARAMETER RecorderRoot
Optional directory holding the pinned Rewind module folder;
otherwise Rewind is imported from PSModulePath.
For Rewind's own examples, the demonstrated package supplies the recorder.
.PARAMETER Destination
New output directory containing packages and coverage.json.
.PARAMETER Module
Optional plan module to record; all by default.
.PARAMETER CommandName
Optional exported command to record again; other examples come from the cache.
.PARAMETER RecordingPath
Reusable recording cache root, separate from the output directory.
.PARAMETER SeedPackagePath
Published package of the selected module. A command refresh restores the cache
from it, so unselected examples keep their published media.
.EXAMPLE
./Invoke-SiteDocumentation.ps1 -PlanPath ./plan.json -ArtifactRoot ./modules -RecorderRoot ./recorder -Destination ./build
.EXAMPLE
Get-Help ./Invoke-SiteDocumentation.ps1 -Full
Re-run with a new destination to retain the previous review outputs.
.OUTPUTS
Coverage objects for each completed module.
.NOTES
Requires PowerShell 7.6+ with Rewind importable. Run in a
profileless process on a supported recorder OS.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$PlanPath,
    [Parameter(Mandatory)]
    [string]$ArtifactRoot,
    [string]$RecorderRoot,
    [Parameter(Mandatory)]
    [string]$Destination,
    [string]$Module,
    [string]$RecordingPath,
    [string]$CommandName,
    [string]$SeedPackagePath
)

$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion -lt [version]'7.6') {
    throw 'PowerShell 7.6 or newer is required.'
}
$planFile = (Resolve-Path -LiteralPath $PlanPath).Path
$planRoot = Split-Path $planFile -Parent
$artifactDirectory = (Resolve-Path -LiteralPath $ArtifactRoot).Path
$outputDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if (Test-Path -LiteralPath $outputDirectory) {
    throw 'Choose a new documentation destination.'
}
$plan = Get-Content -LiteralPath $planFile -Raw | ConvertFrom-Json
$entries = @($plan.modules | Where-Object { -not $Module -or $_.slug -ieq $Module })
if ($plan.version -ne 1 -or $entries.Count -eq 0) {
    throw 'Expected a version 1 plan with at least one selected module.'
}
if (($CommandName -or $SeedPackagePath) -and $entries.Count -ne 1) {
    throw 'Select one module when refreshing a command.'
}
if ($SeedPackagePath -and -not $RecordingPath) {
    throw 'Seeding a recording cache requires RecordingPath.'
}
$platform = if ($IsWindows) { 'Windows' } elseif ($IsLinux) { 'Linux' } else { 'macOS' }
foreach ($entry in $entries) {
    if ($entry.slug -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$') {
        throw 'Invalid module slug.'
    }
    if ($entry.platforms -and $platform -notin $entry.platforms) {
        throw "Module $($entry.slug) does not support a $platform recording runner."
    }
}
$previousModulePath = $env:PSModulePath
try {
    if ($RecorderRoot) {
        $env:PSModulePath = (Resolve-Path -LiteralPath $RecorderRoot).Path + [IO.Path]::PathSeparator + $env:PSModulePath
    }
    function Resolve-ArtifactPath([string]$Path, [switch]$Contained) {
        $full = [IO.Path]::GetFullPath($Path, $artifactDirectory)
        if (-not $Contained) { return $full }
        $relative = [IO.Path]::GetRelativePath($artifactDirectory, $full)
        if ([IO.Path]::IsPathRooted($Path) -or $relative -eq '..' -or $relative.StartsWith('..' + [IO.Path]::DirectorySeparatorChar)) {
            throw "Module artifact escapes the artifact root: $Path"
        }
        $full
    }
    # Rewind cannot load two builds of its own assemblies in one process.
    $recorder = if ($entries.Count -eq 1 -and $entries[0].slug -ieq 'Rewind') {
        Resolve-ArtifactPath $entries[0].modulePath -Contained
    }
    else {
        'Rewind'
    }
    Import-Module $recorder -ErrorAction Stop
    $env:PSModulePath = $artifactDirectory + [IO.Path]::PathSeparator + $env:PSModulePath
    [void][IO.Directory]::CreateDirectory($outputDirectory)
    $coverage = [Collections.Generic.List[object]]::new()
    foreach ($entry in $entries) {
        $moduleFile = Resolve-ArtifactPath $entry.modulePath -Contained
        $moduleOutput = Join-Path $outputDirectory $entry.slug
        if ($entry.slug -ieq 'Rewind' -and $entries.Count -gt 1) {
            # A mixed plan already has the pinned recorder loaded. Isolate the
            # self-recording so other modules still use the site pin.
            $isolated = Join-Path $outputDirectory '.rewind-self'
            $arguments = @('-NoProfile', '-NonInteractive', '-File', $PSCommandPath,
                '-PlanPath', $planFile, '-ArtifactRoot', $artifactDirectory,
                '-Destination', $isolated, '-Module', $entry.slug)
            if ($RecordingPath) { $arguments += @('-RecordingPath', $RecordingPath) }
            & (Get-Process -Id $PID).Path @arguments | Out-Host
            if ($LASTEXITCODE -ne 0) { throw 'Rewind self-recording failed.' }
            $self = (Get-Content (Join-Path $isolated coverage.json) -Raw | ConvertFrom-Json)[0]
            $source = Join-Path $isolated $entry.slug
            Move-Item -LiteralPath $source -Destination $moduleOutput
            $self.PackagePath = Join-Path $moduleOutput package
            $self.CatalogPath = $self.CatalogPath.Replace($source, $moduleOutput)
            $coverage.Add($self)
            continue
        }
        $helpPath = Join-Path $moduleOutput help
        $packagePath = Join-Path $moduleOutput package
        Export-RewindHelp -ModulePath $moduleFile -Destination $helpPath
        $commands = (Get-Content -LiteralPath (Join-Path $helpPath source.json) -Raw | ConvertFrom-Json).commands
        if ($CommandName -and $CommandName -cnotin $commands) {
            throw "Command is not exported by the module: $CommandName"
        }
        if ($entry.manifestPath) {
            $catalog = [IO.Path]::GetFullPath($entry.manifestPath, $planRoot)
        }
        elseif ($entry.authoredCatalog) {
            $examples = [IO.Path]::GetFullPath($entry.examplesPath, $planRoot)
            $prepared = Export-RewindExample -Path $examples -Destination (Join-Path $moduleOutput authored) -PassThru
            $catalog = $prepared.ManifestPath
        }
        else {
            # Discover help examples and numbered overrides; the site slug is the package identity.
            $discovery = @{ ModulePath = $moduleFile; Destination = (Join-Path $moduleOutput discovered); PassThru = $true }
            $examples = $entry.examplesPath ? [IO.Path]::GetFullPath($entry.examplesPath, $planRoot) : $null
            if ($examples -and (Test-Path -LiteralPath $examples)) {
                $discovery.Path = $examples
            }
            $discovered = Export-RewindExample @discovery
            $catalog = $discovered.ManifestPath
            $definition = Get-Content -LiteralPath $catalog -Raw | ConvertFrom-Json
            $definition.id = $entry.slug
            $definition | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $catalog -Encoding utf8NoBOM
            Copy-Item -LiteralPath $discovered.DiscoveryPath -Destination (Join-Path $moduleOutput discovery.json)
        }
        $dependencies = @{}
        foreach ($property in $entry.dependencies.PSObject.Properties) {
            $dependencies[$property.Name] = Resolve-ArtifactPath $property.Value
        }
        $cache = $RecordingPath ? (Join-Path $RecordingPath $entry.slug) : (Join-Path $moduleOutput recordings)
        if ($SeedPackagePath) {
            Import-RewindPackage -Path $SeedPackagePath -Destination $cache
        }
        $recording = @{
            ManifestPath = $catalog
            HelpPath = $helpPath
            ModulePath = $moduleFile
            DependencyPath = $dependencies
            Destination = $cache
            PackagePath = $packagePath
        }
        if ($entry.recordingProfilePath) {
            $recording.RecordingProfilePath = Resolve-ArtifactPath $entry.recordingProfilePath
        }
        if ($CommandName) {
            # The package still holds the whole catalog: unselected examples come from the cache.
            $recording.Include = $CommandName
            $recording.Force = $true
        }
        Invoke-RewindDocs @recording
        $package = Get-Content -LiteralPath (Join-Path $packagePath rewind-docs.json) -Raw | ConvertFrom-Json
        if ($package.id -cne $entry.slug) {
            throw "Catalog identity mismatch: $($entry.slug)"
        }
        $primary = @($package.commands | Where-Object primary)
        if (($entry.manifestPath -or $entry.authoredCatalog) -and $primary.Count -ne @($commands).Count) {
            throw "A curated showcase needs one primary recording per exported command: $($entry.slug)"
        }
        $coverage.Add([pscustomobject]@{
                Module = $entry.slug
                Version = $package.module.version
                Commands = @($package.commands).Count
                Recordings = @($package.recordings).Count
                CommandsWithRecordings = @($package.commands | Where-Object { @($_.examples).Count -gt 0 }).Count
                PrimaryRecordings = $primary.Count
                ModuleManifestSha256 = (Get-FileHash -LiteralPath $moduleFile).Hash.ToLowerInvariant()
                CatalogPath = $catalog
                PackagePath = $packagePath
            })
    }
    ConvertTo-Json -InputObject @($coverage.ToArray()) -Depth 6 | Set-Content -LiteralPath (Join-Path $outputDirectory coverage.json)
    $coverage.ToArray()
}
finally {
    $env:PSModulePath = $previousModulePath
}
