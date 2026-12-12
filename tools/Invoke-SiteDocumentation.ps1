<#
.SYNOPSIS
Builds every module in a reviewed site documentation plan.
.DESCRIPTION
Uses explicit module artifacts and authored catalogs. Writes portable Rewind
packages and a coverage report. Does not install modules or publish a website.
.PARAMETER PlanPath
JSON plan containing modules with slug, modulePath and manifestPath.
.PARAMETER ArtifactRoot
Root containing the exact demonstrated module artifacts and dependencies.
.PARAMETER RewindModule
Manifest of the built Rewind recorder.
.PARAMETER Destination
New output directory containing packages and coverage.json.
.PARAMETER CommandName
Optional exported command to refresh; requires a populated recording cache.
.PARAMETER RecordingPath
Reusable recording cache, separate from the output directory.
.EXAMPLE
./Invoke-SiteDocumentation.ps1 -PlanPath ./plan.json -ArtifactRoot ./modules -RewindModule ./Rewind/Rewind.psd1 -Destination ./build
.EXAMPLE
Get-Help ./Invoke-SiteDocumentation.ps1 -Full
Re-run with a new destination to retain the previous review outputs.
.OUTPUTS
Coverage objects for each completed module.
.NOTES
Requires PowerShell 7.6+. Run in a profileless process on a supported recorder OS.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$PlanPath,
    [Parameter(Mandatory)]
    [string]$ArtifactRoot,
    [Parameter(Mandatory)]
    [string]$RewindModule,
    [Parameter(Mandatory)]
    [string]$Destination,
    [string]$RecordingPath,
    [string]$CommandName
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
if ($plan.modulePlans) {
    $entries = foreach ($relativePlan in $plan.modulePlans) {
        $modulePlanFile = [IO.Path]::GetFullPath($relativePlan, $planRoot)
        $modulePlan = Get-Content -LiteralPath $modulePlanFile -Raw | ConvertFrom-Json
        if ($modulePlan.version -ne 1 -or @($modulePlan.modules).Count -ne 1) {
            throw 'Each module plan must describe exactly one module.'
        }
        $entry = $modulePlan.modules[0]
        if ($entry.manifestPath) {
            $entry.manifestPath = [IO.Path]::GetFullPath($entry.manifestPath, (Split-Path $modulePlanFile -Parent))
        }
        if ($entry.examplesPath) {
            $entry.examplesPath = [IO.Path]::GetFullPath($entry.examplesPath, (Split-Path $modulePlanFile -Parent))
        }
        $entry | Add-Member -NotePropertyName authorRoot -NotePropertyValue (Split-Path $modulePlanFile -Parent)
        $entry
    }
    $plan | Add-Member -NotePropertyName modules -NotePropertyValue @($entries) -Force
}
if ($plan.version -ne 1 -or @($plan.modules).Count -eq 0) {
    throw 'Expected a version 1 plan with at least one module.'
}
$slugs = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$recordingPlatform = if ($IsWindows) { 'Windows' } elseif ($IsLinux) { 'Linux' } else { 'macOS' }
foreach ($entry in $plan.modules) {
    if (-not $entry.PSObject.Properties['recordingProfilePath'] -and $plan.recordingProfilePath) {
        $entry | Add-Member -NotePropertyName recordingProfilePath -NotePropertyValue $plan.recordingProfilePath
    }
    $dependencies = [ordered]@{}
    foreach ($property in $plan.dependencies.PSObject.Properties) {
        $dependencies[$property.Name] = $property.Value
    }
    foreach ($property in $entry.dependencies.PSObject.Properties) {
        $dependencies[$property.Name] = $property.Value
    }
    if ($dependencies.Count) {
        $entry | Add-Member -NotePropertyName dependencies -NotePropertyValue ([pscustomobject]$dependencies) -Force
    }
    if ($entry.slug -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$' -or -not $slugs.Add($entry.slug)) {
        throw 'Invalid or duplicate module slug.'
    }
    if ($entry.slug -eq 'TerminalSessions' -and -not $IsWindows) {
        throw "Module $($entry.slug) requires a Windows recording runner."
    }
    if ($entry.platforms -and $recordingPlatform -notin $entry.platforms) {
        throw "Module $($entry.slug) does not support a $recordingPlatform recording runner."
    }
}
$rewindFile = (Resolve-Path -LiteralPath $RewindModule).Path
Import-Module -Name $rewindFile -ErrorAction Stop
$previousModulePath = $env:PSModulePath
$env:PSModulePath = $artifactDirectory + [IO.Path]::PathSeparator + $previousModulePath
[void][IO.Directory]::CreateDirectory($outputDirectory)
$coverage = [Collections.Generic.List[object]]::new()
try {
    foreach ($entry in $plan.modules) {
        $moduleFile = [IO.Path]::GetFullPath($entry.modulePath, $artifactDirectory)
        $relative = [IO.Path]::GetRelativePath($artifactDirectory, $moduleFile)
        if ([IO.Path]::IsPathRooted($entry.modulePath) -or $relative -eq '..' -or $relative.StartsWith('../') -or $relative.StartsWith('..\')) {
            throw 'Module artifact escapes the artifact root.'
        }
        if ($entry.sha256 -and (Get-FileHash -LiteralPath $moduleFile).Hash -ne $entry.sha256) {
            throw "Module manifest hash mismatch: $($entry.slug)"
        }
        $moduleOutput = Join-Path $outputDirectory $entry.slug
        # Use the public one-call workflow for convention-based modules.
        # Partial refresh keeps the full catalog so cached examples remain in the package.
        if (-not $entry.manifestPath -and -not $CommandName -and -not $entry.only -and -not $entry.cmdlets) {
            $buildParameters = @{
                Module = [IO.Path]::GetFileNameWithoutExtension($moduleFile)
                ModulePath = $moduleFile
                RewindModule = $rewindFile
                Destination = $moduleOutput
                PassThru = $true
            }
            if ($RecordingPath) {
                $buildParameters.RecordingPath = Join-Path $RecordingPath $entry.slug
            }
            if ($entry.examplesPath) {
                $examplesPath = [IO.Path]::GetFullPath($entry.examplesPath, $planRoot)
                if (Test-Path -LiteralPath $examplesPath) {
                    $buildParameters.ExamplePath = $examplesPath
                }
            }
            $dependencies = @{}
            foreach ($property in $entry.dependencies.PSObject.Properties) {
                $dependencies[$property.Name] = [IO.Path]::GetFullPath([string]$property.Value, $artifactDirectory)
            }
            $buildParameters.DependencyPath = $dependencies
            if ($entry.recordingProfilePath) {
                $buildParameters.RecordingProfilePath = [IO.Path]::GetFullPath($entry.recordingProfilePath, $artifactDirectory)
            }
            $build = Invoke-RewindDocumentation @buildParameters
            $catalog = $build.ManifestPath
            $helpPath = $build.HelpPath
            $packagePath = $build.PackagePath
            Copy-Item -LiteralPath $build.DiscoveryPath -Destination (Join-Path $moduleOutput discovery.json)
        }
        else {
            [void][IO.Directory]::CreateDirectory($moduleOutput)
            $helpPath = Join-Path $moduleOutput help
            Export-RewindModuleHelp -ModulePath $moduleFile -Destination $helpPath
            $exportedIdentity = Get-Content -LiteralPath (Join-Path $helpPath source.json) -Raw | ConvertFrom-Json
            foreach ($exportedCommandName in $exportedIdentity.commands) {
                $commandMetadata = Get-Command -Name "$($exportedIdentity.module)\$exportedCommandName"
                $commandHelp = Get-Content -LiteralPath (Join-Path $helpPath "$exportedCommandName.json") -Raw | ConvertFrom-Json
                foreach ($parameter in $commandHelp.parameters) {
                    $expectedType = $commandMetadata.Parameters[$parameter.name].ParameterType.FullName
                    if (-not $parameter.type -or $parameter.type -cne $expectedType) {
                        throw "Exported parameter type differs from command metadata: $exportedCommandName/$($parameter.name)"
                    }
                }
            }
            if ($entry.cmdlets) {
                $moduleIdentity = Get-Content -LiteralPath (Join-Path $helpPath source.json) -Raw | ConvertFrom-Json
                $missing = @($moduleIdentity.commands | Where-Object { $_ -notin $entry.cmdlets.name })
                if ($missing.Count -gt 0 -or @($entry.cmdlets).Count -ne @($moduleIdentity.commands).Count) {
                    throw "Module plan does not cover every exported command: $($entry.slug)"
                }
            }
            if ($entry.manifestPath) {
                $catalog = [IO.Path]::GetFullPath($entry.manifestPath, $planRoot)
            }
            else {
                $discoveryParameters = @{
                    ModulePath = $moduleFile
                    Destination = (Join-Path $moduleOutput discovered)
                    PassThru = $true
                }
                if ($entry.examplesPath) {
                    $examplesPath = [IO.Path]::GetFullPath($entry.examplesPath, $planRoot)
                    if (Test-Path -LiteralPath $examplesPath) {
                        $discoveryParameters.Path = $examplesPath
                    }
                }
                $discovery = Export-RewindExample @discoveryParameters
                $catalog = $discovery.ManifestPath
                Copy-Item -LiteralPath $discovery.DiscoveryPath -Destination (Join-Path $moduleOutput discovery.json)
            }
            $cache = if ($RecordingPath) {
                Join-Path $RecordingPath $entry.slug
            }
            else {
                Join-Path $moduleOutput recordings
            }
            $definition = Get-Content -LiteralPath $catalog -Raw | ConvertFrom-Json
            if ($entry.manifestPath -and $definition.id -cne $entry.slug) {
                throw "Catalog identity mismatch: $($entry.slug)"
            }
            if (@($definition.examples).Count -gt 0) {
                $dependencies = @{}
                foreach ($property in $entry.dependencies.PSObject.Properties) {
                    $dependencies[$property.Name] = [IO.Path]::GetFullPath([string]$property.Value, $artifactDirectory)
                }
                $captureParameters = @{
                    ManifestPath = $catalog
                    HelpPath = $helpPath
                    ModulePath = $moduleFile
                    RewindModule = $rewindFile
                    DependencyPath = $dependencies
                    Destination = $cache
                    Only = $entry.only
                }
                if ($entry.recordingProfilePath) {
                    $captureParameters.RecordingProfilePath = [IO.Path]::GetFullPath($entry.recordingProfilePath, $artifactDirectory)
                }
                if ($CommandName) {
                    if ($CommandName -notin $exportedIdentity.commands) {
                        throw "Command is not exported by the module: $CommandName"
                    }
                    $captureParameters.Only = @($CommandName)
                    $captureParameters.Force = $true
                }
                Invoke-RewindDocumentation @captureParameters
            }
            else {
                [void][IO.Directory]::CreateDirectory($cache)
            }
            $packagePath = Join-Path $moduleOutput package
            Export-RewindDocumentation -ManifestPath $catalog -HelpPath $helpPath -RecordingPath $cache -Destination $packagePath
        }
        if (-not $entry.manifestPath) {
            # Site routing identity is presentation metadata, independent of the captured module.
            $indexPath = Join-Path $packagePath rewind-docs.json
            $index = Get-Content -LiteralPath $indexPath -Raw | ConvertFrom-Json
            $index.id = $entry.slug
            $index | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $indexPath -Encoding utf8NoBOM
        }
        $validation = Test-RewindDocumentation -Path $packagePath -PassThru
        if (-not $validation.IsValid -or -not $validation.IsComplete) {
            if ($validation.IsValid) {
                throw "Documentation package contains unavailable recordings: $($entry.slug)"
            }
            throw ($validation.Errors -join [Environment]::NewLine)
        }
        $package = Get-Content -LiteralPath (Join-Path $packagePath rewind-docs.json) -Raw | ConvertFrom-Json
        $primaryCount = @($package.commands | Where-Object primary).Count
        if ($entry.cmdlets -and $primaryCount -ne @($moduleIdentity.commands).Count) {
            throw "A dedicated recorded example is missing for one or more commands in $($entry.slug)."
        }
        $coverage.Add([pscustomobject]@{
            Module = $entry.slug
            Version = $package.module.version
            Commands = @($package.commands).Count
            Recordings = @($package.recordings).Count
            CommandsWithRecordings = @($package.commands | Where-Object { @($_.examples).Count -gt 0 }).Count
            DedicatedPlaybooks = @($entry.cmdlets).Count
            PrimaryRecordings = $primaryCount
            ModuleManifestSha256 = (Get-FileHash -LiteralPath $moduleFile).Hash.ToLowerInvariant()
            CatalogPath = $catalog
            PackagePath = $packagePath
        })
        ConvertTo-Json -InputObject @($coverage.ToArray()) -Depth 6 | Set-Content -LiteralPath (Join-Path $outputDirectory coverage.json)
    }
    $coverage.ToArray()
}
finally {
    $env:PSModulePath = $previousModulePath
}
