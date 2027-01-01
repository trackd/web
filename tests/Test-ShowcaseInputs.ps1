<#
.SYNOPSIS
Checks the portable inputs used by the module showcases.
.DESCRIPTION
Validates catalog identities, published recording URLs, explicit presentation
fixtures and PowerShell syntax. Optionally compiles authored examples with Rewind.Docs.
.PARAMETER RecorderRoot
Directory holding built Rewind and Rewind.Docs modules, for compilation checks.
No recordings are started.
.PARAMETER BaselinePath
Optional pre-migration catalogs for checking preserved commands and interactions.
.EXAMPLE
./tests/Test-ShowcaseInputs.ps1
.EXAMPLE
./tests/Test-ShowcaseInputs.ps1 -RecorderRoot ../Rewind/output
.OUTPUTS
A summary of checked modules and examples.
.NOTES
Local checks only; does not install modules or publish content.
#>
[CmdletBinding()]
param([string]$RecorderRoot, [string]$BaselinePath)
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$temporaryRoot = Join-Path ([IO.Path]::GetTempPath()) ('showcase-inputs-' + [guid]::NewGuid().ToString('N'))
$config = & (Join-Path $siteRoot tools/Get-SiteConfiguration.ps1) -IncludePending
if ($config.modules | Where-Object { $_.dependencies.Presentation -or $_.recordingProfilePath }) {
    throw 'Module registrations must inherit presentation settings rather than repeating them.'
}
if ($RecorderRoot) {
    $env:PSModulePath = (Resolve-Path -LiteralPath $RecorderRoot).Path + [IO.Path]::PathSeparator + $env:PSModulePath
    Import-Module Rewind.Docs -ErrorAction Stop
}
$modules = 0
$examples = 0
$pending = 0
$sourcePreview = $env:DOCS_SOURCE_PREVIEW -eq 'true'
$sharedRoot = Join-Path $siteRoot input/shared-presentation
$theme = Get-Content (Join-Path $sharedRoot theme.json) -Raw | ConvertFrom-Json
if ($theme.palette.Count -ne 256 -or $theme.palette[0] -cne '#3B4252' -or $theme.palette[16] -cne '#000000' -or $theme.palette[255] -cne '#eeeeee') {
    throw 'The shared captured palette changed.'
}
try {
    foreach ($registration in $config.modules) {
        $identity = $registration.documentationId ?? $registration.slug
        $directory = Get-Item -LiteralPath (Join-Path $siteRoot "input/$identity/examples")
        $catalogPath = Join-Path $directory.FullName rewind.docs.json
        if ($RecorderRoot -and @((Get-ChildItem $directory.FullName -Filter '*.json') | Where-Object { (Get-Content $_.FullName -Raw | ConvertFrom-Json).documentation }).Count) {
            $prepared = Export-RewindExample -Path $directory.FullName -Destination (Join-Path $temporaryRoot "$identity-catalog") -PassThru
            $catalog = Get-Content $prepared.ManifestPath -Raw | ConvertFrom-Json
        }
        elseif (Test-Path -LiteralPath $catalogPath) { $catalog = Get-Content $catalogPath -Raw | ConvertFrom-Json }
        else {
            # Build-only validation does not load the recorder. Derive associations
            # from the single authored owner rather than maintaining a second catalog.
            $examplesFound = foreach ($file in Get-ChildItem $directory.FullName -Filter '*.json') {
                $book = Get-Content $file.FullName -Raw | ConvertFrom-Json
                if ($book.documentation) { [pscustomobject]@{ id = $book.documentation.id ?? $file.BaseName; playbook = $file.Name } }
            }
            $catalog = [pscustomobject]@{id = $identity; examples = @($examplesFound)}
        }
        if ($catalog.id -cne $identity -or $catalog.themePath -or (Test-Path (Join-Path $directory.FullName presentation))) {
            throw "Showcase identity differs or shared presentation was copied: $($identity)"
        }
        $plan = & (Join-Path $siteRoot tools/Get-RecordingPlan.ps1) -Module $identity
        if ($plan.modules[0].dependencies.Presentation -cne '../input/shared-presentation' -or $plan.modules[0].recordingProfilePath -cne '../input/shared-presentation/recording-profile.json') {
            throw 'Showcases must reference the one shared dependency and recording profile.'
        }
        $awaitingRelease = $registration.firstVersion -and !$registration.version -and !(Test-Path "$siteRoot/output/modules/$identity")
        $published = if ($awaitingRelease) { @{ recordings = @() } }
        else { Get-Content (Join-Path $siteRoot "$($registration.documentationPath)/rewind-docs.json") -Raw | ConvertFrom-Json }
        foreach ($recording in $published.recordings) {
            if ($recording.id -cnotin $catalog.examples.id) {
                throw "A published recording URL was removed: $identity/$($recording.id)"
            }
        }
        $baseline = if ($BaselinePath) { Get-Content (Join-Path $BaselinePath "$($identity)/rewind.docs.json") -Raw | ConvertFrom-Json }
        foreach ($example in $catalog.examples) {
            if ($example.id -cnotin $published.recordings.id) {
                if (-not $sourcePreview -and !$awaitingRelease) {
                    throw "Recording has not been captured: $identity/$($example.id)"
                }
                $pending++
                Write-Output "Pending capture for new recording: $($identity)/$($example.id)"
            }
            $bookPath = Join-Path $directory.FullName $example.playbook
            $book = Get-Content $bookPath -Raw | ConvertFrom-Json
            if ($BaselinePath) {
                $original = @($baseline.examples | Where-Object id -CEQ $example.id)
                if ($original.Count -ne 1 -or (ConvertTo-Json $original[0] -Depth 100 -Compress) -cne (ConvertTo-Json $example -Depth 100 -Compress)) {
                    throw "Catalog associations, verification or presentation changed: $($example.id)"
                }
                $previous = Get-Content (Join-Path $BaselinePath "$($identity)/$($example.playbook)") -Raw | ConvertFrom-Json
                if ((ConvertTo-Json $previous.steps -Depth 100 -Compress) -cne (ConvertTo-Json $book.steps -Depth 100 -Compress)) {
                    throw "Commands or interactions changed: $($example.id)"
                }
            }
            if ($book.module -or ($book.documentation -and @($book.steps | Where-Object command).Count)) {
                if (-not $book.setupScriptPath -or 'presentation' -in $book.inputPaths) {
                    throw "An authored example is missing its explicit fixture: $($example.id)"
                }
                if ($RecorderRoot) {
                    $compiled = Join-Path $temporaryRoot "$($identity)/$($example.id)"
                    Export-RewindExample -Path $bookPath -Destination $compiled
                    if (Test-Path (Join-Path $compiled presentation/Initialize.ps1)) {
                        throw "Rewind copied the shared dependency into an example: $($example.id)"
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
    . (Join-Path $sharedRoot Initialize.ps1)
    if ($PSStyle.Formatting.TableHeader -cne ($PSStyle.Foreground.Cyan + $PSStyle.Bold) -or (Get-PSReadLineOption).KeywordColor -cne "`e[38;2;197;134;192m") {
        throw 'PowerShell and PSReadLine presentation preferences changed.'
    }
    Write-Output "PASS $modules modules, $($examples - $pending) stable recording IDs, $pending new recording inputs, one shared presentation dependency, palette and syntax."
}
finally {
    if (Test-Path -LiteralPath $temporaryRoot) {
        Remove-Item -LiteralPath $temporaryRoot -Recurse -Force
    }
}
