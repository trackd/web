<#
.SYNOPSIS
Restores captured inputs and media for a single-command documentation refresh.
.DESCRIPTION
Validates every committed package hash and restores the original captured input
snapshots. Unselected commands keep their original media and source provenance.
.PARAMETER PackagePath
Existing portable module documentation package.
.PARAMETER Destination
New capture cache directory.
.EXAMPLE
./tools/Initialize-RecordingCache.ps1 -PackagePath ./documentation/ISpy -Destination ./.local/cache/ISpy
.EXAMPLE
Get-Help ./tools/Initialize-RecordingCache.ps1 -Full
.OUTPUTS
None. Throws for invalid input or an existing destination.
.NOTES
Does not execute recordings or install modules.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$PackagePath,
    [Parameter(Mandatory)]
    [string]$Destination
)
$ErrorActionPreference = 'Stop'
$packageRoot = (Resolve-Path -LiteralPath $PackagePath).Path
$cacheRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if (Test-Path -LiteralPath $cacheRoot) {
    throw 'Choose a new recording cache destination.'
}
$index = Get-Content -LiteralPath (Join-Path $packageRoot rewind-docs.json) -Raw | ConvertFrom-Json
foreach ($resource in $index.files) {
    $source = [IO.Path]::GetFullPath($resource.path, $packageRoot)
    $relative = [IO.Path]::GetRelativePath($packageRoot, $source)
    if ([IO.Path]::IsPathRooted($resource.path) -or $relative -eq '..' -or $relative.StartsWith('../') -or $relative.StartsWith('..\')) {
        throw 'Recording cache source escapes its package.'
    }
    if ((Get-FileHash -LiteralPath $source).Hash -ine $resource.sha256) {
        throw 'Recording cache source hash mismatch.'
    }
}
[void][IO.Directory]::CreateDirectory($cacheRoot)
foreach ($resource in $index.files) {
    if ($resource.path.StartsWith('recordings/', [StringComparison]::Ordinal)) {
        $relative = $resource.path.Substring('recordings/'.Length)
        $target = Join-Path $cacheRoot $relative
        [void][IO.Directory]::CreateDirectory((Split-Path $target -Parent))
        [IO.File]::Copy((Join-Path $packageRoot $resource.path), $target)
    }
}
foreach ($recording in $index.recordings) {
    if ($recording.id -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$' -or $recording.sourceRoot -cne "examples/$($recording.id)") {
        throw 'Unsupported captured source location.'
    }
    $snapshot = ".rewind-docs/sources/$($recording.id)"
    foreach ($resource in $index.files) {
        if ($resource.path.StartsWith($recording.sourceRoot + '/', [StringComparison]::Ordinal)) {
            $relative = $resource.path.Substring($recording.sourceRoot.Length + 1)
            $target = Join-Path $cacheRoot "$snapshot/$relative"
            [void][IO.Directory]::CreateDirectory((Split-Path $target -Parent))
            [IO.File]::Copy((Join-Path $packageRoot $resource.path), $target)
        }
    }
    $metadataPath = Join-Path $cacheRoot ([IO.Path]::GetFileName($recording.metadata))
    $metadata = Get-Content -LiteralPath $metadataPath -Raw | ConvertFrom-Json
    $metadata | Add-Member sourceSnapshot $snapshot -Force
    $metadata | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $metadataPath
}
