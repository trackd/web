<#
.SYNOPSIS
Exports the primary recordings for website previews with the pinned Rewind module.
.DESCRIPTION
Reads a JSON array from standard input. Each item supplies source, sha256,
destination and optional preview settings. Returns one result per recording.
.PARAMETER GifFontPath
Ordered bitmap fonts for animated previews. The first font containing a glyph wins.
.PARAMETER GifEmojiPath
Local directory or ZIP containing emoji PNGs.
.EXAMPLE
Get-Content ./preview-plan.json -Raw | pwsh -NoProfile -File ./tools/Export-RecordingPreviews.ps1
.OUTPUTS
JSON with the animation paths, poster position, warnings or a per-recording error.
.NOTES
The originals remain in the documentation package. Input events are opt-in.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string[]]$GifFontPath,

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$GifEmojiPath
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$lock = (Get-Content -LiteralPath (Join-Path $root input/runtime.lock.json) -Raw | ConvertFrom-Json)
$lock = $lock.previewRecorder ?? $lock.recorder
$archive = Join-Path $root $lock.path
if ((Get-FileHash -LiteralPath $archive).Hash -ine $lock.sha256) {
    throw 'Recorder integrity failed.'
}
$cache = Join-Path $root ".local/recorder/$($lock.sha256)"
if (-not (Test-Path -LiteralPath $cache)) {
    [IO.Compression.ZipFile]::ExtractToDirectory($archive, $cache)
}
# Verify the extracted runtime before importing anything from the cache.
# A matching archive hash alone cannot detect an old or replaced DLL.
$package = [IO.Compression.ZipFile]::OpenRead($archive)
try {
    $expected = @($package.Entries | Where-Object Name)
    $files = @(Get-ChildItem -LiteralPath $cache -File -Recurse -Force)
    if ($files.Count -ne $expected.Count) {
        throw 'Cached recorder file count differs from the locked archive.'
    }
    foreach ($entry in $expected) {
        $path = Join-Path $cache $entry.FullName
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "Cached recorder is missing $($entry.FullName)."
        }
        $stream = $entry.Open()
        try {
            $expectedHash = (Get-FileHash -InputStream $stream).Hash
        }
        finally {
            $stream.Dispose()
        }
        if ((Get-FileHash -LiteralPath $path).Hash -cne $expectedHash) {
            throw "Cached recorder integrity failed for $($entry.FullName)."
        }
    }
}
finally {
    $package.Dispose()
}
$env:PSModulePath = $cache + [IO.Path]::PathSeparator + $env:PSModulePath
Import-Module (Join-Path $cache Rewind/Rewind.psd1) -ErrorAction Stop
# The frozen preview recorder predates the short cmdlet names.
if (-not (Get-Command Rewind\Get-Recording -ErrorAction Ignore)) {
    Set-Alias -Name Get-Recording -Value Rewind\Get-TerminalRecording -Scope Local
    Set-Alias -Name Export-Recording -Value Rewind\Export-TerminalRecording -Scope Local
}
$request = [Console]::In.ReadToEnd() | ConvertFrom-Json -NoEnumerate
if ($request -is [array]) {
    $plan = $request
}
else {
    $plan = $request.plan
    $GifFontPath = $request.fonts
    $GifEmojiPath = $request.emoji
}
if ($GifFontPath) {
    $GifFontPath = @((Resolve-Path -LiteralPath $GifFontPath).Path)
}
if ($GifEmojiPath) {
    $GifEmojiPath = (Resolve-Path -LiteralPath $GifEmojiPath).Path
}
$results = foreach ($item in $plan) {
    try {
        if ((Get-FileHash -LiteralPath $item.source).Hash -ine $item.sha256) {
            throw 'Recording integrity failed.'
        }
        $timeline = Get-Recording -Path $item.source -AsTimeline
        $selection = $item.preview
        $position = $selection.timeSeconds
        if ($selection.marker) {
            $matchesForMarker = @($timeline.Markers | Where-Object Label -CEQ $selection.marker)
            if ($matchesForMarker.Count -ne 1) {
                throw "Expected one preview marker named '$($selection.marker)'."
            }
            $position = $matchesForMarker[0].TimeSeconds
        }
        elseif ($null -eq $position) {
            $poster = $timeline.Markers | Where-Object Label -CEQ 'Rewind: Poster' | Select-Object -Last 1
            if ($poster) { $position = $poster.TimeSeconds }
        }
        $export = @{ Path = $item.source; Destination = $item.destination; Format = 'Gif' }
        if ($GifFontPath) {
            $export.GifFontPath = $GifFontPath
        }
        if ($GifEmojiPath) {
            $export.GifEmojiPath = $GifEmojiPath
        }
        if ($null -ne $position) {
            $export.PosterTimeSeconds = [Math]::Min([double]$position, [Math]::Max(0, $timeline.DurationSeconds - 0.02))
        }
        $warnings = @()
        Export-Recording @export -WarningVariable warnings -WarningAction SilentlyContinue
        $webpWarnings = @()
        if ($item.webpDestination) {
            $export.Format = 'WebP'
            $export.Destination = $item.webpDestination
            try {
                Export-Recording @export -WarningVariable webpWarnings -WarningAction SilentlyContinue
            }
            catch {
                $webpWarnings = @($_.Exception.Message)
            }
        }
        [pscustomobject]@{
            key = $item.key
            position = $position
            webp = [bool]($item.webpDestination -and (Test-Path -LiteralPath $item.webpDestination -PathType Leaf))
            webpWarnings = @($webpWarnings | ForEach-Object { $_.ToString() })
            warnings = @($warnings | ForEach-Object { $_.ToString() })
        }
    }
    catch {
        [pscustomobject]@{ key = $item.key; error = $_.Exception.Message }
    }
}
ConvertTo-Json -InputObject @($results) -Depth 5 -Compress
