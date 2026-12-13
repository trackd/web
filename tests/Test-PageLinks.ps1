<#
.SYNOPSIS
Checks root and sub-path link auditing without building the website.
.DESCRIPTION
Exercises relative and absolute self-links, fragments and escaping paths with
an isolated temporary site fixture. Does not access external websites.
.EXAMPLE
pwsh.exe -NoProfile -File ./tests/Test-PageLinks.ps1
.OUTPUTS
String confirmation when all cases pass.
.NOTES
Creates and removes a unique fixture under this checkout's ignored .local folder.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$checker = Join-Path $root tools/Test-AllPages.ps1
$parent = [IO.Path]::GetFullPath((Join-Path $root .local))
$fixture = Join-Path $parent ('page-links-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory((Join-Path $fixture fullscreen))
try {
    'body{}' | Set-Content (Join-Path $fixture style.css)
    foreach ($prefix in @('', '/preview', '/docs/v1')) {
        @{
            framework = 'astro'
            siteUrl = 'https://example.test'
            basePath = $prefix
        } | ConvertTo-Json | Set-Content (Join-Path $fixture build.json)
        @"
<title>Home</title><h1 id="home">Home</h1><a href="$prefix/fullscreen/#example">Example</a><link href="https://example.test$prefix/style.css"><a href="https://external.test/not-here">External</a>
"@ | Set-Content (Join-Path $fixture index.html)
        @"
<title>Example</title><h1 id="example">Example</h1><a href="$prefix/#home">Home</a><a href="#example">Self</a>
"@ | Set-Content (Join-Path $fixture fullscreen/index.html)
        $null = & $checker -Path $fixture
        $report = Get-Content (Join-Path $fixture all-pages-validation.json) -Raw | ConvertFrom-Json
        if ($report.pages -ne 2 -or $report.localLinks -ne 4 -or $report.failures.Count -ne 0) {
            throw "Valid links failed under base '$prefix'."
        }
    }
    foreach ($case in @(
            @{
                Link = '/wrong/fullscreen/'
                Expected = 'Local target outside base path'
            }
            @{
                Link = '/docs/v1/missing/'
                Expected = 'Missing local target'
            }
            @{
                Link = '/docs/v1/fullscreen/#missing'
                Expected = 'Missing fragment'
            }
            @{
                Link = '/docs/v1/..%2Foutside.html'
                Expected = 'Escaping local target'
            }
        )) {
        ('<title>Invalid link</title><h1 id="home">Invalid link</h1><a href="' + $case.Link + '">Bad</a>') |
            Set-Content (Join-Path $fixture index.html)
        $rejected = $false
        try {
            $null = & $checker -Path $fixture
        }
        catch {
            if ($_.Exception.Message -notlike '*page review failures') {
                throw
            }
            $rejected = $true
        }
        $report = Get-Content (Join-Path $fixture all-pages-validation.json) -Raw | ConvertFrom-Json
        if (-not $rejected -or $report.failures.Count -ne 1 -or -not @($report.failures | Where-Object issue -Like ($case.Expected + '*')).Count) {
            throw "Invalid link was accepted or misdiagnosed: $($case.Link)"
        }
    }
}
finally {
    if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($fixture)) -ne $parent -or
        -not (Split-Path $fixture -Leaf).StartsWith('page-links-')) {
        throw 'Unexpected link-test cleanup path.'
    }
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
'Root, nested-base and invalid-link checks passed.'
