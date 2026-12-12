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
.PARAMETER DecoderPath
ZstdSharp.dll from the pinned Rewind runtime, for compact packages.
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
    [string]$Destination,
    [string]$DecoderPath
)
$ErrorActionPreference = 'Stop'
$packageRoot = (Resolve-Path -LiteralPath $PackagePath).Path
$cacheRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if (Test-Path -LiteralPath $cacheRoot) {
    throw 'Choose a new recording cache destination.'
}
$index = Get-Content -LiteralPath (Join-Path $packageRoot rewind-docs.json) -Raw | ConvertFrom-Json
if ($index.version -eq 2) {
    if (-not $DecoderPath) { throw 'Compact cache restoration requires the pinned Zstandard decoder.' }
    Add-Type -LiteralPath $DecoderPath
}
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
    foreach ($inputFile in $recording.sharedInputs) {
        $relative = [string]$inputFile.path
        if ([IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.([\\/]|$)' -or
            -not $inputFile.resource.StartsWith('examples/_shared/', [StringComparison]::Ordinal) -or $inputFile.resource -cnotin $index.files.path) {
            throw 'Invalid shared captured input reference.'
        }
        $target = [IO.Path]::GetFullPath((Join-Path $cacheRoot "$snapshot/$relative"))
        $snapshotRoot = [IO.Path]::GetFullPath((Join-Path $cacheRoot $snapshot))
        if (-not $target.StartsWith($snapshotRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Shared input escapes its snapshot.' }
        [void][IO.Directory]::CreateDirectory((Split-Path $target -Parent))
        [IO.File]::Copy((Join-Path $packageRoot $inputFile.resource), $target)
    }
    if ($index.version -eq 2) {
        $metadata = $recording.metadata
        if ($metadata.captureCast -notmatch '^[A-Za-z0-9._-]+\.cast$') { throw 'Invalid cached capture name.' }
        $source = [IO.File]::OpenRead((Join-Path $cacheRoot $metadata.cast))
        $decoded = [IO.MemoryStream]::new()
        $decoder = [ZstdSharp.DecompressionStream]::new($source, 131072, $false, $false)
        try {
            $buffer = [byte[]]::new(65536)
            while (($count = $decoder.Read($buffer, 0, $buffer.Length)) -gt 0) {
                if ($decoded.Length + $count -gt 134217728) { throw 'Recording cache exceeds the decoded size limit.' }
                $decoded.Write($buffer, 0, $count)
            }
            $bytes = $decoded.ToArray()
        }
        finally {
            $decoder.Dispose()
            $decoded.Dispose()
            $source.Dispose()
        }
        if ($metadata.bundle) {
            if ($bytes.Length -lt 16 -or [Text.Encoding]::ASCII.GetString($bytes, 0, 8) -cne "REWIND1`n") { throw 'Invalid Rewind cache container.' }
            $length = [BitConverter]::ToInt64($bytes, 8)
            if ($length -lt 1 -or $length -gt $bytes.Length - 16) { throw 'Invalid embedded cast length.' }
            $raw = [byte[]]::new($length)
            [Array]::Copy($bytes, 16, $raw, 0, $length)
            $bytes = $raw
        }
        $castName = $metadata.captureCast
        $metadata.cast = $castName
        $metadata.sha256 = $metadata.captureSha256
        $castPath = Join-Path $cacheRoot $castName
        [IO.File]::WriteAllBytes($castPath, $bytes)
        if ((Get-FileHash -LiteralPath $castPath).Hash -ine $metadata.sha256) { throw 'Decoded capture hash mismatch.' }
        $metadata.outputFiles = @([pscustomobject]@{path=$castName;sha256=$metadata.sha256})
        if ($metadata.bundle) {
            $metadata.outputFiles += [pscustomobject]@{path=$metadata.bundle;sha256=(Get-FileHash (Join-Path $cacheRoot $metadata.bundle)).Hash.ToLowerInvariant()}
        }
        $metadataPath = Join-Path $cacheRoot ([IO.Path]::ChangeExtension($castName, '.json'))
    }
    else {
        $metadataPath = Join-Path $cacheRoot ([IO.Path]::GetFileName($recording.metadata))
        $metadata = Get-Content -LiteralPath $metadataPath -Raw | ConvertFrom-Json
    }
    $metadata | Add-Member sourceSnapshot $snapshot -Force
    $metadata | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $metadataPath
}
