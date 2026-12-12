<#
.SYNOPSIS
Checks the portable inputs used by the module showcases.
.DESCRIPTION
Validates catalog identities, published recording URLs, explicit presentation
fixtures and PowerShell syntax. Optionally compiles authored examples with Rewind.
.PARAMETER RewindModule
Manifest of a built recorder for compilation checks. No recordings are started.
.PARAMETER BaselinePath
Optional pre-migration catalogs for checking preserved commands and interactions.
.EXAMPLE
./tests/Test-ShowcaseInputs.ps1
.EXAMPLE
./tests/Test-ShowcaseInputs.ps1 -RewindModule ../Rewind/Rewind.psd1
.OUTPUTS
A summary of checked modules and examples.
.NOTES
Local checks only; does not install modules or publish content.
#>
[CmdletBinding()]
param([string]$RewindModule, [string]$BaselinePath)
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$temporaryRoot = Join-Path ([IO.Path]::GetTempPath()) ('showcase-inputs-' + [guid]::NewGuid().ToString('N'))
if ($RewindModule) {
    Import-Module $RewindModule -ErrorAction Stop
}
$modules = 0
$examples = 0
try {
    foreach ($directory in Get-ChildItem (Join-Path $siteRoot examples) -Directory) {
        $catalogPath = Join-Path $directory.FullName rewind.docs.json
        if (-not (Test-Path -LiteralPath $catalogPath)) { continue }
        $catalog = Get-Content $catalogPath -Raw | ConvertFrom-Json
        if ($catalog.id -cne $directory.Name -or $catalog.themePath -cne 'presentation/theme.json' -or 'presentation' -notin $catalog.inputPaths) {
            throw "Showcase identity or declared presentation inputs differ: $($directory.Name)"
        }
        $theme = Get-Content (Join-Path $directory.FullName $catalog.themePath) -Raw | ConvertFrom-Json
        if ($theme.palette.Count -ne 256 -or $theme.palette[0] -cne '#3B4252' -or $theme.palette[16] -cne '#000000' -or $theme.palette[255] -cne '#eeeeee') {
            throw "The captured palette changed: $($directory.Name)"
        }
        $published = Get-Content (Join-Path $siteRoot "documentation/$($directory.Name)/rewind-docs.json") -Raw | ConvertFrom-Json
        $baseline = if ($BaselinePath) { Get-Content (Join-Path $BaselinePath "$($directory.Name)/rewind.docs.json") -Raw | ConvertFrom-Json }
        foreach ($example in $catalog.examples) {
            if ($example.id -cnotin $published.recordings.id) {
                throw "A recording URL changed: $($directory.Name)/$($example.id)"
            }
            $bookPath = Join-Path $directory.FullName $example.playbook
            $book = Get-Content $bookPath -Raw | ConvertFrom-Json
            if ($BaselinePath) {
                $original = @($baseline.examples | Where-Object id -CEQ $example.id)
                if ($original.Count -ne 1 -or (ConvertTo-Json $original[0] -Depth 100 -Compress) -cne (ConvertTo-Json $example -Depth 100 -Compress)) {
                    throw "Catalog associations, verification or presentation changed: $($example.id)"
                }
                $previous = Get-Content (Join-Path $BaselinePath "$($directory.Name)/$($example.playbook)") -Raw | ConvertFrom-Json
                if ((ConvertTo-Json $previous.steps -Depth 100 -Compress) -cne (ConvertTo-Json $book.steps -Depth 100 -Compress)) {
                    throw "Commands or interactions changed: $($example.id)"
                }
            }
            if ($book.module) {
                if (-not $book.setupScriptPath -or 'presentation' -notin $book.inputPaths) {
                    throw "An authored example is missing its explicit fixture: $($example.id)"
                }
                if ($RewindModule) {
                    $compiled = Join-Path $temporaryRoot "$($directory.Name)/$($example.id)"
                    Export-RewindExample -Path $bookPath -Destination $compiled
                    if (-not (Test-Path (Join-Path $compiled presentation/Initialize.ps1))) {
                        throw "Rewind did not retain the presentation fixture: $($example.id)"
                    }
                }
            }
            $examples++
        }
        foreach ($script in Get-ChildItem $directory.FullName -Recurse -File -Filter '*.ps1') {
            $tokens = $null
            $parseErrors = $null
            $null = [Management.Automation.Language.Parser]::ParseFile($script.FullName, [ref]$tokens, [ref]$parseErrors)
            if ($parseErrors.Count) { throw "Invalid PowerShell input: $($script.FullName)" }
        }
        $modules++
    }
    . (Join-Path $siteRoot examples/TextMate/presentation/Initialize.ps1)
    if ($PSStyle.Formatting.TableHeader -cne ($PSStyle.Foreground.Cyan + $PSStyle.Bold) -or (Get-PSReadLineOption).KeywordColor -cne "`e[38;2;197;134;192m") {
        throw 'PowerShell and PSReadLine presentation preferences changed.'
    }
    Write-Output "PASS $modules modules, $examples stable recording IDs, palette, syntax and explicit fixtures."
}
finally {
    if (Test-Path -LiteralPath $temporaryRoot) {
        Remove-Item -LiteralPath $temporaryRoot -Recurse -Force
    }
}
