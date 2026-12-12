<#
.SYNOPSIS
Refreshes the Astro site's portable documentation from a reviewed input bundle.
.DESCRIPTION
Runs the bundle's pinned PowerShell runtime and Rewind artifacts, then copies
validated packages into this site. No publishing is performed.
.PARAMETER BundleRoot
Extracted bundle with powershell, Rewind, modules, examples and plan.json.
.PARAMETER Destination
New directory for package outputs and coverage evidence.
.PARAMETER CommandName
Optional command to refresh while retaining the other captured examples.
.PARAMETER RecordingPath
Optional root for reusable per-module recording caches.
.PARAMETER Module
One configured module to refresh, or all to use the plan index.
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
    [string]$CommandName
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
if ($Module -eq 'TerminalSessions' -and -not $IsWindows) {
    throw 'TerminalSessions requires a Windows recording runner.'
}
$siteRoot = Split-Path $PSScriptRoot -Parent
$runtime = Join-Path $bundle $(if ($IsWindows) { 'powershell/pwsh.exe' } else { 'powershell/pwsh' })
$runner = Join-Path $PSScriptRoot Invoke-SiteDocumentation.ps1
$outputDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$planFile = Join-Path $bundle plan.json
if ($CommandName -and $Module -eq 'all') {
    throw 'Select one module when refreshing a command.'
}
if ($Module -ne 'all') {
    $siteConfig = Get-Content -LiteralPath (Join-Path $siteRoot site.json) -Raw | ConvertFrom-Json
    $registration = @($siteConfig.modules | Where-Object { $_.slug -ieq $Module -or $_.documentationId -ieq $Module })
    if ($registration.Count -ne 1) {
        throw 'Choose a configured Gallery module.'
    }
    $Module = if ($registration[0].documentationId) { $registration[0].documentationId } else { $registration[0].slug }
    $planFile = Join-Path $bundle "examples/$Module/plan.json"
}
$arguments = @('-NoProfile', '-File', $runner, '-PlanPath', $planFile, '-ArtifactRoot', (Join-Path $bundle modules), '-RewindModule', (Join-Path $bundle Rewind/Rewind.psd1), '-Destination', $outputDirectory)
if ($CommandName) {
    if ($RecordingPath) {
        throw 'Command refresh restores its cache from the committed package; do not supply RecordingPath.'
    }
    $modulePlan = Get-Content -LiteralPath $planFile -Raw | ConvertFrom-Json
    if ($modulePlan.modules[0].cmdlets -and $CommandName -notin $modulePlan.modules[0].cmdlets.name) {
        throw "Command is not in the module plan: $CommandName"
    }
    $RecordingPath = Join-Path (Split-Path $outputDirectory -Parent) ('command-cache-' + [guid]::NewGuid().ToString('N'))
    & (Join-Path $PSScriptRoot Initialize-RecordingCache.ps1) -PackagePath (Join-Path $siteRoot "documentation/$Module") -Destination (Join-Path $RecordingPath $Module) -DecoderPath (Join-Path $bundle Rewind/ZstdSharp.dll)
    $arguments += @('-CommandName', $CommandName)
}
if ($RecordingPath) {
    $arguments += @('-RecordingPath', $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RecordingPath))
}
& $runtime @arguments
if ($LASTEXITCODE -ne 0) {
    throw 'Recording refresh failed. Retained outputs have not been applied to the site.'
}
$coverage = Get-Content -LiteralPath (Join-Path $outputDirectory coverage.json) -Raw | ConvertFrom-Json
$config = Get-Content -LiteralPath (Join-Path $siteRoot site.json) -Raw | ConvertFrom-Json
foreach ($entry in $coverage) {
    $entry | Add-Member -NotePropertyName slug -NotePropertyValue $entry.Module -Force
    if (-not @($config.modules | Where-Object { $_.slug -ieq $entry.slug -or $_.documentationId -ieq $entry.slug }).Count) {
        throw "Unknown site module: $($entry.slug)"
    }
    $package = Join-Path $outputDirectory "$($entry.slug)/package"
    $index = Get-Content -LiteralPath (Join-Path $package rewind-docs.json) -Raw | ConvertFrom-Json
    if ($CommandName) {
        $catalogPath = if ($modulePlan.modules[0].manifestPath) {
            Join-Path (Split-Path $planFile -Parent) $modulePlan.modules[0].manifestPath
        }
        else {
            Join-Path $outputDirectory "$Module/authored/rewind.docs.json"
        }
        $catalog = Get-Content -LiteralPath $catalogPath -Raw | ConvertFrom-Json
        $selectedIds = @($catalog.examples | Where-Object { $CommandName -in $_.commands } | ForEach-Object id)
        if ($selectedIds.Count -eq 0) {
            throw 'The requested command has no dedicated example.'
        }
        $original = Get-Content -LiteralPath (Join-Path $siteRoot "documentation/$Module/rewind-docs.json") -Raw | ConvertFrom-Json
        foreach ($recording in $original.recordings) {
            $before = if ($recording.metadata -is [string]) { Get-Content -LiteralPath (Join-Path $siteRoot "documentation/$Module/$($recording.metadata)") -Raw | ConvertFrom-Json } else { $recording.metadata }
            $updated = @($index.recordings | Where-Object id -CEQ $recording.id)
            if ($updated.Count -ne 1) { throw 'A recording association was lost during command refresh.' }
            $after = if ($updated[0].metadata -is [string]) { Get-Content -LiteralPath (Join-Path $package $updated[0].metadata) -Raw | ConvertFrom-Json } else { $updated[0].metadata }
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
    $target = Join-Path $siteRoot $siteModule.documentationPath
    [void][IO.Directory]::CreateDirectory($target)
    foreach ($resource in $index.files) {
        $source = Join-Path $package $resource.path
        $destinationFile = Join-Path $target $resource.path
        [void][IO.Directory]::CreateDirectory((Split-Path $destinationFile -Parent))
        $inputStream = [IO.File]::OpenRead($source)
        try {
            $outputStream = [IO.File]::Open($destinationFile, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None)
            try {
                $inputStream.CopyTo($outputStream)
                $outputStream.Flush($true)
            }
            finally {
                $outputStream.Dispose()
            }
        }
        finally {
            $inputStream.Dispose()
        }
        if ((Get-FileHash -LiteralPath $destinationFile).Hash.ToLowerInvariant() -ne $resource.sha256) {
            throw "Copied package resource failed validation: $($entry.slug)/$($resource.path)"
        }
    }
    [IO.File]::WriteAllBytes((Join-Path $target rewind-docs.json), [IO.File]::ReadAllBytes((Join-Path $package rewind-docs.json)))
    $targetRoot = [IO.Path]::GetFullPath($target)
    if ([IO.Path]::GetDirectoryName($targetRoot) -ne [IO.Path]::GetFullPath((Join-Path $siteRoot documentation))) { throw 'Unexpected generated documentation path.' }
    $kept = @($index.files.path) + 'rewind-docs.json'
    foreach ($file in Get-ChildItem -LiteralPath $targetRoot -File -Recurse) {
        $relative = [IO.Path]::GetRelativePath($targetRoot, $file.FullName).Replace('\', '/')
        if ($relative -eq '..' -or $relative.StartsWith('../') -or [IO.Path]::IsPathRooted($relative)) { throw 'Generated file escapes the module package.' }
        if ($relative -cnotin $kept) { Remove-Item -LiteralPath $file.FullName }
    }
    $siteModule.version = $index.module.version
    # Current packages already supply their version routes. Retain older versions.
    $siteModule.documentationVersions = @($siteModule.documentationVersions | Where-Object {
        $archive = Join-Path $siteRoot "$_/rewind-docs.json"
        (Get-Content -LiteralPath $archive -Raw | ConvertFrom-Json).module.version -ne $index.module.version
    })
}
$configText = ($config | ConvertTo-Json -Depth 10).Replace("`r`n", "`n") + "`n"
[IO.File]::WriteAllText((Join-Path $siteRoot site.json), $configText)



