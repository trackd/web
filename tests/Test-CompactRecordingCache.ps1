<#
.SYNOPSIS
Checks compact package restoration for single-command recording refreshes.
.EXAMPLE
pwsh -NoProfile -File ./tests/Test-CompactRecordingCache.ps1
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$temporary = Join-Path $root ('.local/compact-cache-test-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $temporary -Force
try {
    $archive = [IO.Compression.ZipFile]::OpenRead((Join-Path $root 'tools/recording/Rewind.zip'))
    # Windows holds loaded assemblies open until this PowerShell process exits.
    # Keep the decoder in the ignored runtime cache, outside the disposable fixture.
    $runtimeKey = (Get-FileHash (Join-Path $root 'tools/recording/Rewind.zip')).Hash
    $decoderRoot = Join-Path $root ".local/compact-decoder/$runtimeKey"
    $null = New-Item -ItemType Directory -Path $decoderRoot -Force
    $decoder = Join-Path $decoderRoot 'ZstdSharp.dll'
    try { if (-not (Test-Path -LiteralPath $decoder)) { [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry('ZstdSharp.dll'), $decoder) } }
    finally { $archive.Dispose() }
    foreach ($module in @('TerminalSessions', 'Sixel')) {
        $package = Join-Path $root "documentation/$module"
        $cache = Join-Path $temporary $module
        & (Join-Path $root 'tools/Initialize-RecordingCache.ps1') -PackagePath $package -Destination $cache -DecoderPath $decoder
        $index = Get-Content (Join-Path $package 'rewind-docs.json') -Raw | ConvertFrom-Json
        foreach ($recording in $index.recordings) {
            $published = $recording.metadata
            $meta = Get-Content (Join-Path $cache ([IO.Path]::ChangeExtension($published.captureCast, '.json'))) -Raw | ConvertFrom-Json
            if ($meta.cast -cne $published.captureCast -or $meta.sha256 -cne $published.captureSha256) { throw 'Restored cache changed capture identity.' }
            foreach ($file in $meta.outputFiles) {
                if ((Get-FileHash (Join-Path $cache $file.path)).Hash -ine $file.sha256) { throw 'Restored media differs from captured bytes.' }
            }
            if (-not (Test-Path (Join-Path $cache $meta.sourceSnapshot))) { throw 'Captured source snapshot was not restored.' }
            foreach ($inputFile in $meta.inputFingerprint.files | Where-Object role -EQ example) {
                if ((Get-FileHash (Join-Path $cache "$($meta.sourceSnapshot)/$($inputFile.path)")).Hash -ine $inputFile.sha256) { throw 'Restored shared input differs from its captured version.' }
            }
        }
    }
}
finally {
    if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($temporary)) -ne [IO.Path]::GetFullPath((Join-Path $root '.local')) -or -not (Split-Path $temporary -Leaf).StartsWith('compact-cache-test-')) { throw 'Unexpected cache test path.' }
    Remove-Item -LiteralPath $temporary -Recurse -Force
}
'Compact plain and Rewind packages restore their captured source and media.'
