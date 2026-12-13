<#
.SYNOPSIS
Checks that the pinned Rewind.Docs restores published packages as recording caches
for single-command refreshes.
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
    # Windows holds loaded assemblies open until this PowerShell process exits.
    # Keep the pinned recorder in the ignored runtime cache, outside the disposable fixture.
    $recorderZip = Join-Path $root 'tools/recording/Rewind.zip'
    $recorder = Join-Path $root ".local/recorder/$((Get-FileHash $recorderZip).Hash)"
    if (-not (Test-Path -LiteralPath $recorder)) { [IO.Compression.ZipFile]::ExtractToDirectory($recorderZip, $recorder) }
    $env:PSModulePath = $recorder + [IO.Path]::PathSeparator + $env:PSModulePath
    Import-Module Rewind.Docs -ErrorAction Stop
    foreach ($module in @('TerminalSessions', 'Sixel', 'fullscreen')) {
        $registration = (& (Join-Path $root tools/Get-SiteConfiguration.ps1) -Module $module).modules[0]
        $package = Join-Path $root $registration.documentationPath
        $cache = Join-Path $temporary $module
        Import-RewindDocumentation -Path $package -Destination $cache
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
