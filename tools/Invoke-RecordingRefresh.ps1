<#
.SYNOPSIS
Refreshes the Astro site's portable documentation from a reviewed input bundle.
.DESCRIPTION
Runs the bundle's pinned PowerShell runtime and Rewind artifacts, then copies
validated packages into this site. No publishing is performed.
.PARAMETER BundleRoot
Extracted bundle with powershell, recorder, modules, examples and plan.json.
.PARAMETER Destination
New directory for package outputs and coverage evidence.
.PARAMETER CommandName
Optional command to refresh while retaining the other captured examples.
.PARAMETER RecordingPath
Optional root for reusable per-module recording caches.
.PARAMETER Module
One configured module to refresh, or all to use the plan index.
.PARAMETER SiteRoot
Website checkout whose module output is updated.
.PARAMETER Version
Expected release version when the bundle uses a staged module lock.
.EXAMPLE
./tools/Invoke-RecordingRefresh.ps1 -BundleRoot ./inputs -Destination ./.local/review-1
.EXAMPLE
Get-Help ./Invoke-RecordingRefresh.ps1 -Full
Re-run with a new destination to retain the previous review outputs.
.OUTPUTS
Rewind coverage objects and native process output.
.NOTES
Use Linux or Windows; TerminalSessions requires Windows. Verify bundles before extraction.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$BundleRoot,
    [string]$Destination = './.local/recording-refresh',
    [string]$RecordingPath,
    [string]$Module = 'all',
    [string]$CommandName,
    [string]$SiteRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$Version
)

$ErrorActionPreference = 'Stop'
$bundle = (Resolve-Path -LiteralPath $BundleRoot).Path
$inputIndex = Get-Content -LiteralPath (Join-Path $bundle inputs.sha256.json) -Raw | ConvertFrom-Json
if (@($inputIndex).Count -eq 0) {
    throw 'Recording input index is empty.'
}
foreach ($resource in $inputIndex) {
    $filePath = [IO.Path]::GetFullPath((Join-Path $bundle $resource.path))
    $relative = [IO.Path]::GetRelativePath($bundle, $filePath)
    if ([IO.Path]::IsPathRooted($relative) -or $relative -eq '..' -or $relative.StartsWith('..' + [IO.Path]::DirectorySeparatorChar)) {
        throw 'Recording input escapes its bundle.'
    }
    if ((Get-FileHash -LiteralPath $filePath).Hash -ine $resource.sha256) {
        throw "Recording input integrity failed: $($resource.path)"
    }
}
if (-not $IsWindows -and -not $IsLinux) {
    throw 'Recording refresh requires Windows or Linux.'
}
$runtime = Join-Path $bundle $(if ($IsWindows) { 'powershell/pwsh.exe' } else { 'powershell/pwsh' })
$runner = Join-Path $PSScriptRoot Invoke-SiteDocumentation.ps1
$outputDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if ($Version -and ($CommandName -or $Module -eq 'all')) { throw 'A release update records one whole module.' }
if ($CommandName -and $Module -eq 'all') {
    throw 'Select one module when refreshing a command.'
}
$arguments = @('-NoProfile', '-File', $runner, '-PlanPath', (Join-Path $bundle plan.json), '-ArtifactRoot', (Join-Path $bundle modules), '-RecorderRoot', (Join-Path $bundle recorder), '-Destination', $outputDirectory)
if ($Module -ne 'all') {
    $Module = (& (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $Module -SiteRoot $SiteRoot).modules[0].slug
    $arguments += @('-Module', $Module)
}
if ($CommandName) {
    if ($RecordingPath) {
        throw 'Command refresh restores its cache from the committed package; do not supply RecordingPath.'
    }
    # Rewind.Docs restores the committed package as the cache; only the command is recorded again.
    $RecordingPath = Join-Path (Split-Path $outputDirectory -Parent) ('command-cache-' + [guid]::NewGuid().ToString('N'))
    $registration = (& (Join-Path $PSScriptRoot Get-SiteConfiguration.ps1) -SiteRoot $SiteRoot -Module $Module).modules[0]
    $seedIndex = Get-Content -LiteralPath (Join-Path $SiteRoot "$($registration.documentationPath)/rewind-docs.json") -Raw | ConvertFrom-Json
    if ($seedIndex.module.version -cne $registration.version) {
        throw 'A release change requires a whole-module recording; do not relabel unselected recordings.'
    }
    $arguments += @('-CommandName', $CommandName, '-SeedPackagePath', (Join-Path $siteRoot $registration.documentationPath))
}
if ($RecordingPath) {
    $arguments += @('-RecordingPath', $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RecordingPath))
}
& $runtime @arguments
if ($LASTEXITCODE -ne 0) {
    throw 'Recording refresh failed. Retained outputs have not been applied to the site.'
}
$coverage = Get-Content -LiteralPath (Join-Path $outputDirectory coverage.json) -Raw | ConvertFrom-Json
$config = & (Join-Path $PSScriptRoot Get-SiteConfiguration.ps1) -SiteRoot $SiteRoot -Module $(if ($Module -ne 'all') { $Module })
foreach ($entry in $coverage) {
    $entry | Add-Member -NotePropertyName slug -NotePropertyValue $entry.Module -Force
    if (-not @($config.modules | Where-Object { $_.slug -ieq $entry.slug -or $_.documentationId -ieq $entry.slug }).Count) {
        throw "Unknown site module: $($entry.slug)"
    }
    $package = Join-Path $outputDirectory "$($entry.slug)/package"
    $index = & (Join-Path $PSScriptRoot Read-DocumentationPackage.ps1) -Path $package
    if ($CommandName) {
        $catalog = Get-Content -LiteralPath $entry.CatalogPath -Raw | ConvertFrom-Json
        $selectedIds = @($catalog.examples | Where-Object { $CommandName -in $_.commands } | ForEach-Object id)
        if ($selectedIds.Count -eq 0) {
            throw 'The requested command has no dedicated example.'
        }
        $registration = $config.modules | Where-Object { ($_.documentationId ?? $_.slug) -ieq $Module }
        $original = & (Join-Path $PSScriptRoot Read-DocumentationPackage.ps1) -Path (Join-Path $siteRoot $registration.documentationPath)
        foreach ($recording in $original.recordings) {
            $updated = @($index.recordings | Where-Object id -CEQ $recording.id)
            if ($updated.Count -ne 1) { throw 'A recording association was lost during command refresh.' }
            $before, $after = $recording.metadata, $updated[0].metadata
            if ($recording.id -in $selectedIds) {
                if ($before.runId -eq $after.runId) {
                    throw 'The selected recording was not refreshed.'
                }
            }
            elseif ($before.sha256 -cne $after.sha256 -or $before.runId -cne $after.runId) {
                throw 'An unselected recording changed during command refresh.'
            }
        }
    }
    $siteModule = $config.modules | Where-Object { $_.slug -ieq $entry.slug -or $_.documentationId -ieq $entry.slug }
    if ($index.module.version -cne ($Version ? $Version : $siteModule.version) -or $index.id -cne $entry.slug) { throw 'Generated package differs from the selected locked module.' }
    $target = Join-Path $siteRoot "output/modules/$($entry.slug)/$($index.module.version)"
    if ((Test-Path -LiteralPath (Join-Path $target rewind-docs.json)) -and $index.module.version -cne (Split-Path $siteModule.documentationPath -Leaf)) {
        throw 'Refusing to overwrite an archived module version.'
    }
    [void][IO.Directory]::CreateDirectory($target)
    foreach ($resource in $index.files) {
        $source = Join-Path $package $resource.path
        $destinationFile = Join-Path $target $resource.path
        [void][IO.Directory]::CreateDirectory((Split-Path $destinationFile -Parent))
        Copy-Item -LiteralPath $source -Destination $destinationFile -Force
        if ((Get-FileHash -LiteralPath $destinationFile).Hash.ToLowerInvariant() -ne $resource.sha256) {
            throw "Copied package resource failed validation: $($entry.slug)/$($resource.path)"
        }
    }
    Copy-Item -LiteralPath (Join-Path $package rewind-docs.json) -Destination $target -Force
    $targetRoot = [IO.Path]::GetFullPath($target)
    if ([IO.Path]::GetDirectoryName($targetRoot) -ne [IO.Path]::GetFullPath((Join-Path $siteRoot "output/modules/$($entry.slug)"))) { throw 'Unexpected generated documentation path.' }
    $kept = @($index.files.path) + 'rewind-docs.json'
    foreach ($file in Get-ChildItem -LiteralPath $targetRoot -File -Recurse) {
        $relative = [IO.Path]::GetRelativePath($targetRoot, $file.FullName).Replace('\', '/')
        if ($relative -eq '..' -or $relative.StartsWith('../') -or [IO.Path]::IsPathRooted($relative)) { throw 'Generated file escapes the module package.' }
        if ($relative -cnotin $kept) { Remove-Item -LiteralPath $file.FullName }
    }
}
