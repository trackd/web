<#
.SYNOPSIS
Seals reviewed recording inputs into a portable Windows runner bundle.
.DESCRIPTION
Copies modules, examples, Rewind and a selected PowerShell runtime. Produces a
ZIP and SHA256 sidecar. Module acquisition and review happen before this step.
.PARAMETER PlanPath
Plan with paths relative to ArtifactRoot and this site's examples directory.
.PARAMETER ArtifactRoot
Directory containing reviewed, already built module artifacts.
.PARAMETER RewindModule
Exact Rewind manifest to copy with its containing artifact directory.
.PARAMETER PowerShellHome
Windows PowerShell 7 runtime directory containing pwsh.exe. Use 7.7 for DNS.
.PARAMETER Destination
New staging directory; a ZIP and digest are written next to it.
.EXAMPLE
./tools/New-RecordingBundle.ps1 -PlanPath ./recording-plan.json -ArtifactRoot ./modules -RewindModule ./Rewind/Rewind.psd1 -PowerShellHome ./pwsh -Destination ./inputs
.EXAMPLE
Get-Help ./New-RecordingBundle.ps1 -Full
Re-run with a new destination to retain the previous review outputs.
.OUTPUTS
ZIP path and SHA256 digest.
.NOTES
Retains artifact licenses. Does not upload files or install dependencies.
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
    [string]$PowerShellHome,
    [Parameter(Mandatory)]
    [string]$Destination
)

$ErrorActionPreference = 'Stop'
$destinationPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if ((Test-Path -LiteralPath $destinationPath) -or (Test-Path -LiteralPath "$destinationPath.zip")) {
    throw 'Choose a new bundle destination.'
}
$plan = Get-Content -LiteralPath $PlanPath -Raw | ConvertFrom-Json
if ($plan.version -ne 1 -or (@($plan.modules).Count -eq 0 -and @($plan.modulePlans).Count -eq 0)) {
    throw 'Expected a version 1 recording plan.'
}
if (-not (Test-Path -LiteralPath (Join-Path $PowerShellHome pwsh.exe))) {
    throw 'PowerShellHome must contain a Windows pwsh.exe runtime.'
}
$planRoot = Split-Path (Resolve-Path -LiteralPath $PlanPath).Path -Parent
$entries = if ($plan.modulePlans) {
    foreach ($path in $plan.modulePlans) {
        (Get-Content -LiteralPath (Join-Path $planRoot $path) -Raw | ConvertFrom-Json).modules
    }
}
else {
    $plan.modules
}
[void][IO.Directory]::CreateDirectory($destinationPath)
$moduleDestination = Join-Path $destinationPath modules
[void][IO.Directory]::CreateDirectory($moduleDestination)
$artifactFolders = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($entry in $entries) {
    foreach ($path in @($entry.modulePath) + @($entry.dependencies.PSObject.Properties.Value)) {
        if (-not $path) {
            continue
        }
        $folder = $path.Replace('\', '/').Split('/')[0]
        if ($folder -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]*$') {
            throw 'Invalid artifact folder in module plan.'
        }
        [void]$artifactFolders.Add($folder)
    }
}
foreach ($folder in $artifactFolders) {
    Copy-Item -LiteralPath (Join-Path $ArtifactRoot $folder) -Destination (Join-Path $moduleDestination $folder) -Recurse
}
Copy-Item -LiteralPath (Split-Path (Resolve-Path -LiteralPath $RewindModule).Path -Parent) -Destination (Join-Path $destinationPath Rewind) -Recurse
Copy-Item -LiteralPath $PowerShellHome -Destination (Join-Path $destinationPath powershell) -Recurse
$exampleRoot = Join-Path (Split-Path $PSScriptRoot -Parent) examples
$exampleDestination = Join-Path $destinationPath examples
[void][IO.Directory]::CreateDirectory($exampleDestination)
foreach ($entry in $entries) {
    if ($entry.slug -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$') {
        throw 'Invalid module slug in recording plan.'
    }
    Copy-Item -LiteralPath (Join-Path $exampleRoot $entry.slug) -Destination (Join-Path $exampleDestination $entry.slug) -Recurse
}
$modulePlans = if ($plan.modulePlans) {
    foreach ($path in $plan.modulePlans) {
        $target = Join-Path $destinationPath $path
        [pscustomobject]@{ Path = $target; Plan = Get-Content -LiteralPath $target -Raw | ConvertFrom-Json }
    }
}
else {
    @([pscustomobject]@{ Path = (Join-Path $destinationPath plan.json); Plan = $plan })
}
foreach ($modulePlan in $modulePlans) {
    foreach ($entry in $modulePlan.Plan.modules) {
        $moduleFile = Join-Path $destinationPath "modules/$($entry.modulePath)"
        $entry | Add-Member -NotePropertyName sha256 -NotePropertyValue (Get-FileHash -LiteralPath $moduleFile).Hash.ToLowerInvariant() -Force
        if (-not $plan.modulePlans) {
            $entry.manifestPath = "examples/$($entry.slug)/rewind.docs.json"
        }
    }
    $modulePlan.Plan | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $modulePlan.Path
}
$plan | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $destinationPath plan.json)
$index = Get-ChildItem -LiteralPath $destinationPath -Recurse -File | ForEach-Object {
    [pscustomobject]@{
        path = [IO.Path]::GetRelativePath($destinationPath, $_.FullName).Replace('\', '/')
        sha256 = (Get-FileHash -LiteralPath $_.FullName).Hash.ToLowerInvariant()
    }
}
ConvertTo-Json -InputObject @($index) -Depth 4 | Set-Content -LiteralPath (Join-Path $destinationPath inputs.sha256.json)
[IO.Compression.ZipFile]::CreateFromDirectory($destinationPath, "$destinationPath.zip", [IO.Compression.CompressionLevel]::Fastest, $false)
$digest = (Get-FileHash -LiteralPath "$destinationPath.zip").Hash.ToLowerInvariant()
Set-Content -LiteralPath "$destinationPath.zip.sha256" -Value $digest
[pscustomobject]@{ Path = "$destinationPath.zip"; Sha256 = $digest }


