<#
.SYNOPSIS
Checks every generated HTML page and its local links, resources and fragments.
.DESCRIPTION
Reviews the built release, including pinned versions, share pages and embeds.
Does not execute recordings or contact external sites.
.PARAMETER Path
The generated Astro output directory.
.PARAMETER ReportPath
Optional report destination outside the published site.
.EXAMPLE
pwsh.exe -NoProfile -File ./tools/Test-AllPages.ps1 -Path ./output/site
.OUTPUTS
A page and link count; a JSON report is written in the build directory.
.NOTES
Use browser playback review alongside this structural check.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Path, [string]$ReportPath)
$ErrorActionPreference = 'Stop'
$buildRoot = (Resolve-Path -LiteralPath $Path).Path
$documents = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::OrdinalIgnoreCase)
$failures = [Collections.Generic.List[object]]::new()
$results = [Collections.Generic.List[object]]::new()
$build = Get-Content -LiteralPath (Join-Path $buildRoot build.json) -Raw | ConvertFrom-Json
$prefix = [uri]::UnescapeDataString(([string]$build.basePath).Trim('/'))
$siteUrl = [uri]($build.siteUrl ?? 'https://x64.se')
$originPath = $siteUrl.GetLeftPart([UriPartial]::Authority) + '/'
if ($prefix) {
    $originPath += $prefix + '/'
}
$origin = [uri]$originPath
foreach ($page in Get-ChildItem -LiteralPath $buildRoot -Recurse -Filter *.html -File) {
    $relative = [IO.Path]::GetRelativePath($buildRoot, $page.FullName).Replace('\', '/')
    if ($relative.StartsWith('documentation/') -or $relative.StartsWith('assets/')) {
        continue
    }
    $documents[$page.FullName] = [IO.File]::ReadAllText($page.FullName)
}
$linksChecked = 0
# The API sidebar links to every type on every page. Resolve each local
# path once, but check each link's fragment against the target document.
$resolvedFiles = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
foreach ($entry in $documents.GetEnumerator()) {
    $relative = [IO.Path]::GetRelativePath($buildRoot, $entry.Key).Replace('\', '/')
    $html = $entry.Value
    $pageUri = [uri]::new($origin, $relative.Replace('index.html', ''))
    $title = [regex]::Match($html, '<title>(.*?)</title>', 'Singleline').Groups[1].Value
    if ([string]::IsNullOrWhiteSpace($title)) {
        $failures.Add(@{ page = $relative; issue = 'Missing title' })
    }
    $redirect = $html -match 'http-equiv="refresh"'
    if (-not $redirect -and -not $relative.EndsWith('/embed/index.html') -and $html -notmatch '<h1\b') {
        $failures.Add(@{ page = $relative; issue = 'Missing primary heading' })
    }
    if ($html -match '\sdata-(?:official-player|rewind-addon)(?=[\s=>])' -and
        ($html -notmatch '<script\b[^>]*\bsrc="[^"]*/asciinema-player\.min\.js"' -or
         $html -notmatch '<link\b[^>]*\bhref="[^"]*/asciinema-player\.css"')) {
        $failures.Add(@{ page = $relative; issue = 'Recording page is missing player assets' })
    }
    $ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($match in [regex]::Matches($html, '\bid="([^"]+)"')) {
        $id = [Net.WebUtility]::HtmlDecode($match.Groups[1].Value)
        if (-not $ids.Add($id)) {
            $failures.Add(@{ page = $relative; issue = "Duplicate ID: $id" })
        }
    }
    $pageLinks = 0
    foreach ($match in [regex]::Matches($html, '\b(?:href|src)="([^"]+)"')) {
        $value = [Net.WebUtility]::HtmlDecode($match.Groups[1].Value)
        if ($value -match '^(?:data:|mailto:|tel:|javascript:|blob:)') {
            continue
        }
        $targetUri = [uri]::new($pageUri, $value)
        if ($targetUri.Authority -ne $origin.Authority) {
            continue
        }
        $targetPath = [uri]::UnescapeDataString($targetUri.AbsolutePath).TrimStart('/')
        if ($prefix) {
            if ($targetPath -ceq $prefix) {
                $targetPath = ''
            }
            elseif ($targetPath.StartsWith($prefix + '/', [StringComparison]::Ordinal)) {
                $targetPath = $targetPath.Substring($prefix.Length + 1)
            }
            else {
                $failures.Add(@{ page = $relative; issue = "Local target outside base path: $value" })
                continue
            }
        }
        $target = [IO.Path]::GetFullPath($targetPath, $buildRoot)
        $part = [IO.Path]::GetRelativePath($buildRoot, $target)
        if ($part -eq '..' -or $part.StartsWith('..\') -or $part.StartsWith('../') -or [IO.Path]::IsPathRooted($part)) {
            $failures.Add(@{ page = $relative; issue = "Escaping local target: $value" })
            continue
        }
        if (-not $resolvedFiles.ContainsKey($target)) {
            $file = if ([IO.Directory]::Exists($target)) { [IO.Path]::Combine($target, 'index.html') } else { $target }
            $resolvedFiles[$target] = if ([IO.File]::Exists($file)) { $file } else { '' }
        }
        $target = $resolvedFiles[$target]
        $pageLinks++
        $linksChecked++
        if (-not $target) {
            $failures.Add(@{ page = $relative; issue = "Missing local target: $value" })
            continue
        }
        if ($targetUri.Fragment -and $target.EndsWith('.html')) {
            $fragment = [uri]::UnescapeDataString($targetUri.Fragment.TrimStart('#'))
            $targetHtml = if ($documents.ContainsKey($target)) {
                $documents[$target]
            }
            else {
                [IO.File]::ReadAllText($target)
            }
            $attribute = 'id="' + [Net.WebUtility]::HtmlEncode($fragment) + '"'
            if (-not $targetHtml.Contains($attribute)) {
                $failures.Add(@{ page = $relative; issue = "Missing fragment: $value" })
            }
        }
    }
    $results.Add(@{ page = $relative; title = [Net.WebUtility]::HtmlDecode($title); localLinks = $pageLinks })
}
[ordered]@{
    pages = $results.Count
    localLinks = $linksChecked
    failures = $failures.ToArray()
    results = $results.ToArray()
} | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $(if ($ReportPath) { $ReportPath } else { Join-Path $buildRoot all-pages-validation.json })
if ($failures.Count) {
    $failures | ForEach-Object { [pscustomobject]$_ } | Format-Table page, issue -Wrap
    throw "$($failures.Count) page review failures"
}
Write-Output "PASS $($results.Count) pages and $linksChecked local links/resources/fragments"
