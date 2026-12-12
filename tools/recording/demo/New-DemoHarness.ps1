<#
.SYNOPSIS
Stages authored recordings with the shared demo theme.
.DESCRIPTION
Copies the source catalog to a new directory, injects startup into recorded shells,
and converts the Windows Terminal palette to Rewind's full 256-color theme.
.PARAMETER CatalogPath
Authored documentation catalog.
.PARAMETER Destination
New staging directory.
.EXAMPLE
./New-DemoHarness.ps1 -CatalogPath ./examples/TextMate/documentation.json -Destination ./build/authored
.OUTPUTS
The staged catalog path.
.NOTES
Source playbooks are never modified.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$CatalogPath,
    [Parameter(Mandatory)][string]$Destination
)
$ErrorActionPreference = 'Stop'
$catalogFile = (Resolve-Path -LiteralPath $CatalogPath).Path
$sourceDirectory = Split-Path $catalogFile -Parent
$stageDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$relativeDestination = [IO.Path]::GetRelativePath($sourceDirectory, $stageDirectory)
if (Test-Path -LiteralPath $stageDirectory) {
    throw 'Choose a new demo staging directory.'
}
if ($relativeDestination -ne '..' -and -not $relativeDestination.StartsWith('..' + [IO.Path]::DirectorySeparatorChar) -and -not [IO.Path]::IsPathRooted($relativeDestination)) {
    throw 'Demo staging must be outside the authored source directory.'
}
Copy-Item -LiteralPath $sourceDirectory -Destination $stageDirectory -Recurse
$harnessDirectory = Join-Path $stageDirectory 'DemoHarness'
if (Test-Path -LiteralPath $harnessDirectory) {
    throw 'DemoHarness is reserved for shared recording startup.'
}
[void][IO.Directory]::CreateDirectory($harnessDirectory)
foreach ($fileName in 'Nord.json', 'Initialize-DemoSession.ps1') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $fileName) -Destination $harnessDirectory
}
$theme = Get-Content (Join-Path $PSScriptRoot 'Nord.json') -Raw | ConvertFrom-Json
$palette = [Collections.Generic.List[string]]::new()
foreach ($colorName in 'black','red','green','yellow','blue','purple','cyan','white','brightBlack','brightRed','brightGreen','brightYellow','brightBlue','brightPurple','brightCyan','brightWhite') {
    $palette.Add($theme.$colorName)
}
foreach ($red in 0,95,135,175,215,255) {
    foreach ($green in 0,95,135,175,215,255) {
        foreach ($blue in 0,95,135,175,215,255) {
            $palette.Add(('#{0:x2}{1:x2}{2:x2}' -f $red,$green,$blue))
        }
    }
}
foreach ($index in 0..23) {
    $level = 8 + 10 * $index
    $palette.Add(('#{0:x2}{0:x2}{0:x2}' -f $level))
}
@{
    fg = $theme.foreground
    bg = $theme.background
    palette = $palette.ToArray()
} |
    ConvertTo-Json -Depth 10 | Set-Content (Join-Path $harnessDirectory 'terminal-theme.json') -Encoding utf8NoBOM
$stagedCatalog = Join-Path $stageDirectory (Split-Path $catalogFile -Leaf)
$catalogDefinition = Get-Content $stagedCatalog -Raw | ConvertFrom-Json -AsHashtable
$catalogDefinition.themePath = 'DemoHarness/terminal-theme.json'
$catalogDefinition.inputPaths = @(@($catalogDefinition.inputPaths) + 'DemoHarness' | Where-Object { $_ } | Sort-Object -Unique)
$startup = ". (Join-Path `$env:REWIND_EXAMPLE_ROOT 'DemoHarness/Initialize-DemoSession.ps1')"
foreach ($bookFile in Get-ChildItem -LiteralPath $stageDirectory -Filter '*.json' -Recurse -File) {
    $book = Get-Content $bookFile.FullName -Raw | ConvertFrom-Json -AsHashtable
    if ($book.module -and $book.steps) {
        # Each authoring file owns its input root, including discovered examples.
        if ($bookFile.DirectoryName -ne $stageDirectory) {
            $localHarness = Join-Path $bookFile.DirectoryName DemoHarness
            if (-not (Test-Path -LiteralPath $localHarness)) {
                Copy-Item -LiteralPath $harnessDirectory -Destination $localHarness -Recurse
            }
        }
        $previousSetup = $book.setup
        if ($book.setupScriptPath) {
            $setupRelative = [string]$book.setupScriptPath
            $previousSetup = ". (Join-Path `$env:REWIND_EXAMPLE_ROOT '$($setupRelative.Replace("'", "''"))')"
            $book.inputPaths = @(@($book.inputPaths) + $setupRelative)
            [void]$book.Remove('setupScriptPath')
        }
        $book.setup = (@($startup) + @($previousSetup) | Where-Object { $_ }) -join "`n"
        $book.inputPaths = @(@($book.inputPaths) + 'DemoHarness' | Where-Object { $_ } | Sort-Object -Unique)
        $book | ConvertTo-Json -Depth 100 | Set-Content $bookFile.FullName -Encoding utf8NoBOM
    }
    elseif ($book.scriptPath -and $book.steps) {
        $sessionFile = [IO.Path]::GetFullPath($book.scriptPath, $bookFile.DirectoryName)
        $sessionText = [IO.File]::ReadAllText($sessionFile)
        $tokens = $null
        $parseErrors = $null
        $syntax = [Management.Automation.Language.Parser]::ParseInput($sessionText, [ref]$tokens, [ref]$parseErrors)
        if ($parseErrors.Count -or -not $syntax.EndBlock.Statements.Count) {
            throw "Cannot inject demo startup into $sessionFile"
        }
        $initializer = [IO.Path]::GetRelativePath((Split-Path $sessionFile -Parent), (Join-Path $harnessDirectory 'Initialize-DemoSession.ps1')).Replace('\', '/')
        $offset = $syntax.EndBlock.Statements[0].Extent.StartOffset
        $sessionText = $sessionText.Insert($offset, ". (Join-Path `$PSScriptRoot '$initializer')`n")
        [IO.File]::WriteAllText($sessionFile, $sessionText)
    }
}
$catalogDefinition | ConvertTo-Json -Depth 100 | Set-Content $stagedCatalog -Encoding utf8NoBOM
$stagedCatalog
