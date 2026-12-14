<#
.SYNOPSIS
Checks the production domain and release inputs after an Astro build.
.DESCRIPTION
Validates x64.se canonical URLs, sitemap and RSS links, excluded module routes,
the Gallery lock, and the frozen recorder digest. Does not contact production.
.PARAMETER Path
Built static site directory.
.EXAMPLE
pwsh.exe -NoProfile -File ./tools/Test-Release.ps1 -Path ./output/site
.EXAMPLE
pwsh.exe -NoProfile -File ./tools/Test-Release.ps1 -Path ./preview
.OUTPUTS
A release check count. Throws on an invalid release artifact.
.NOTES
Use Test-Site.ps1 as well for package integrity and local links.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Path
)
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$buildRoot = (Resolve-Path -LiteralPath $Path).Path
$config = & (Join-Path $PSScriptRoot Get-SiteConfiguration.ps1)
if ($config.url -ne 'https://x64.se' -or $config.basePath -ne '/') {
    throw 'Production must target https://x64.se/.'
}
$runtimeLock = Get-Content -LiteralPath (Join-Path $siteRoot input/runtime.lock.json) -Raw | ConvertFrom-Json
foreach ($module in $config.modules) {
    $identity = if ($module.documentationId) { $module.documentationId } else { $module.slug }
    $lock = & (Join-Path $PSScriptRoot Get-RecordingLock.ps1) -Module $identity
    $package = @($lock.packages | Where-Object slug -EQ $identity)
    if ($package.Count -ne 1 -or $package[0].name -ine $module.package -or $package[0].version -ne $module.version -or $package[0].sha256 -notmatch '^[a-f0-9]{64}$') {
        throw "Release package lock mismatch: $($module.slug)"
    }
}
if ((Get-FileHash -LiteralPath (Join-Path $siteRoot $runtimeLock.recorder.path)).Hash -ine $runtimeLock.recorder.sha256) {
    throw 'Frozen recorder digest mismatch.'
}
foreach ($excluded in 'PSTvnu', 'PSFuzzyMatcher', 'PSHelpspot', 'Codepoint') {
    if ((Test-Path -LiteralPath (Join-Path $buildRoot $excluded)) -or (Test-Path -LiteralPath (Join-Path $buildRoot "documentation/$excluded"))) {
        throw "Excluded module is public: $excluded"
    }
}
foreach ($internalPage in 'browser-review', 'design', 'designs') {
    if (Test-Path -LiteralPath (Join-Path $buildRoot "$internalPage/index.html")) {
        throw "Internal review page is public: $internalPage"
    }
}
$pageCount = 0
foreach ($page in Get-ChildItem -LiteralPath $buildRoot -Recurse -Filter *.html -File) {
    $relativePage = [IO.Path]::GetRelativePath($buildRoot, $page.FullName).Replace('\', '/')
    if ($relativePage.StartsWith('assets/') -or $relativePage.StartsWith('documentation/')) {
        continue
    }
    $html = [IO.File]::ReadAllText($page.FullName)
    if ($html -match 'https://trackd.github.io/testdummy|(?:href|src)="/testdummy(?:/|")') {
        throw "Old deployment URL in $($page.FullName)"
    }
    if ($relativePage -eq 'fullscreen/designer/index.html') {
        if (-not $env:FULLSCREEN_DESIGNER_DIST -or -not $html.Contains('name="robots" content="noindex"')) {
            throw 'The Fullscreen Designer is expected only in opt-in previews and must be marked noindex.'
        }
        continue
    }
    if ($relativePage.EndsWith('/embed/index.html') -and $html.Contains('name="robots" content="noindex"')) {
        continue
    }
    $canonicals = [regex]::Matches($html, '<link\b(?=[^>]*\brel="canonical")(?=[^>]*\bhref="(https://[^"]+)")[^>]*>')
    if ($canonicals.Count -ne 1 -or ([uri]$canonicals[0].Groups[1].Value).Host -ne 'x64.se') {
        throw "Expected one x64.se canonical URL: $($page.FullName)"
    }
    $pageCount++
}
if ($pageCount -eq 0) {
    throw 'No HTML pages were checked.'
}
[xml]$sitemap = Get-Content -LiteralPath (Join-Path $buildRoot sitemap.xml) -Raw
[xml]$feed = Get-Content -LiteralPath (Join-Path $buildRoot blog/feed.xml) -Raw
if (-not ([IO.File]::ReadAllText((Join-Path $buildRoot robots.txt))).Contains('Sitemap: https://x64.se/sitemap.xml')) {
    throw 'robots.txt must advertise the production sitemap.'
}
$urls = @($sitemap.urlset.url.loc) + @($feed.rss.channel.link)
foreach ($address in $urls) {
    $publicUri = [uri]$address
    if ($publicUri.Scheme -ne 'https' -or $publicUri.Host -ne 'x64.se' -or $publicUri.AbsolutePath.StartsWith('/testdummy')) {
        throw "Wrong public release URL: $address"
    }
}
$feedUrls = @($feed.rss.channel.item.link)
foreach ($address in $feedUrls) {
    $feedUri = [uri]$address
    $releaseRepository = @($config.modules | Where-Object {
        $address.StartsWith($_.repository.TrimEnd('/') + '/releases/tag/', [StringComparison]::OrdinalIgnoreCase)
    })
    if ($feedUri.Scheme -ne 'https' -or $feedUri.UserInfo -or
        ($feedUri.Host -ne 'x64.se' -and ($feedUri.Host -ne 'github.com' -or $releaseRepository.Count -ne 1)) -or
        $feedUri.AbsolutePath.StartsWith('/testdummy')) {
        throw "Wrong feed item URL: $address"
    }
}
$urls += $feedUrls
[ordered]@{
    origin = $config.url
    basePath = $config.basePath
    publicHtmlPages = $pageCount
    sitemapAndFeedUrls = $urls.Count
    galleryModules = $config.modules.Count
    recorderSha256 = $lock.recorder.sha256
    passed = $true
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $buildRoot release-validation.json)
Write-Output "PASS release checks: $pageCount HTML pages, $($urls.Count) sitemap/feed URLs, locked inputs and module exclusions"
