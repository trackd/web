[CmdletBinding()]
param([Parameter(Mandatory)][string]$Path)
$ErrorActionPreference = 'Stop'
$siteRoot = (Resolve-Path $Path).Path
$playerLock = Join-Path (Split-Path $PSScriptRoot -Parent) 'player-assets.lock.json'
$assetRevision = (Get-FileHash -LiteralPath $playerLock).Hash.ToLowerInvariant()
$config = & (Join-Path $PSScriptRoot Get-SiteConfiguration.ps1)
$prefix = (Get-Content (Join-Path $siteRoot build.json) -Raw | ConvertFrom-Json).basePath
$checks = [Collections.Generic.List[object]]::new()
foreach ($module in $config.modules) {
    if ($module.slug -eq 'TerminalSessions') {
        if (($module.platforms -join ',') -cne 'Windows' -or $module.status -cne 'Windows only') {
            throw 'TerminalSessions must declare its Windows-only requirement.'
        }
        if (-not ([IO.File]::ReadAllText((Join-Path $siteRoot TerminalSessions/index.html))).Contains('Windows only')) {
            throw 'TerminalSessions Windows-only requirement is missing from the overview.'
        }
    }
    $packageRoot = Join-Path $siteRoot "documentation/$($module.slug)"
    $package = & (Join-Path $PSScriptRoot Read-DocumentationPackage.ps1) -Path $packageRoot
    if ($package.format -ne 'rewind-docs' -or $package.version -notin @(1, 2, 3)) { throw 'Unsupported documentation package.' }
    foreach ($file in $package.files) {
        $target = [IO.Path]::GetFullPath($file.path, $packageRoot)
        $relative = [IO.Path]::GetRelativePath($packageRoot, $target)
        if ([IO.Path]::IsPathRooted($file.path) -or $relative -eq '..' -or $relative.StartsWith('../') -or $relative.StartsWith('..\')) { throw 'Package resource escapes its root.' }
        if ((Get-FileHash -LiteralPath $target).Hash.ToLowerInvariant() -ne $file.sha256) { throw "Package integrity failed: $($file.path)" }
    }
    foreach ($command in $package.commands) {
        $name = $command.name
        $help = if ($package.version -eq 3) { $command.help } else { Get-Content -LiteralPath (Join-Path $packageRoot $command.help) -Raw | ConvertFrom-Json }
        if (-not $command.primary) { throw "Dedicated example missing: $($module.slug)/$name" }
        $primary = $package.recordings | Where-Object id -EQ $command.primary
        if ($primary.playbook -cne "$name.json") { throw "Dedicated playbook missing: $($module.slug)/$name" }
        if ($package.version -eq 3) {
            $source = $package.sources[$primary.inputs[$primary.playbook]]
            $book = $source | ConvertFrom-Json
            $information = $book.documentation
            if (-not $information) {
                $reference = $primary.inputs["$name.example.json"]
                $information = $package.sources[$reference] | ConvertFrom-Json
            }
        }
        else {
            $informationPath = $primary.sourceRoot + "/$name.example.json"
            if ($informationPath -notin $package.files.path) { throw "Example explanation missing: $($module.slug)/$name" }
            $information = Get-Content -LiteralPath (Join-Path $packageRoot $informationPath) -Raw | ConvertFrom-Json
        }
        if (-not $information.useCase -or -not $information.whatToNotice) { throw "Incomplete example explanation: $($module.slug)/$name" }
        $page = Join-Path $siteRoot "$($module.slug)/cmdlets/$($name.ToLowerInvariant())/index.html"
        $html = Get-Content $page -Raw
        $commandPath = "/$($module.slug)/cmdlets/$($name.ToLowerInvariant())/"
        foreach ($suffix in @('', 'oembed.json')) {
            if (-not $html.Contains($commandPath + $suffix)) { throw "Command preview resource missing: $name/$suffix" }
        }
        $previewPath = Join-Path $siteRoot ($commandPath.TrimStart('/') + 'preview.gif')
        $webpPath = Join-Path $siteRoot ($commandPath.TrimStart('/') + 'preview.webp')
        $posterPath = Join-Path $siteRoot ($commandPath.TrimStart('/') + 'poster.png')
        if (-not (Test-Path -LiteralPath $posterPath -PathType Leaf)) { throw "Missing poster for $name" }
        $hasGif = Test-Path -LiteralPath $previewPath -PathType Leaf
        $hasWebP = Test-Path -LiteralPath $webpPath -PathType Leaf
        if ($hasGif -and $hasWebP) { throw "Duplicate animated previews: $name" }
        $format = if ($hasWebP) { 'webp' } elseif ($hasGif) { 'gif' } else { 'png' }
        $image = if ($format -ceq 'png') { 'poster.png' } else { "preview.$format" }
        $openGraphImages = [regex]::Matches($html, '<meta property="og:image" content="([^"]+)">')
        $twitterImages = [regex]::Matches($html, '<meta name="twitter:image" content="([^"]+)">')
        if ($openGraphImages.Count -ne 1 -or $twitterImages.Count -ne 1 -or
            -not $openGraphImages[0].Groups[1].Value.EndsWith($commandPath + $image, [StringComparison]::Ordinal) -or
            -not $html.Contains("property=`"og:image:type`" content=`"image/$format`"") -or
            $twitterImages[0].Groups[1].Value -cne $openGraphImages[0].Groups[1].Value) {
            throw "Incorrect social preview metadata: $name"
        }
        $embedPath = Join-Path $siteRoot ($commandPath.TrimStart('/') + 'embed/index.html')
        $oembed = Get-Content -LiteralPath (Join-Path $siteRoot ($commandPath.TrimStart('/') + 'oembed.json')) -Raw | ConvertFrom-Json
        if ($oembed.thumbnail_url -cne $openGraphImages[0].Groups[1].Value) { throw "Incorrect oEmbed thumbnail for $name" }
        if (-not (Test-Path -LiteralPath $embedPath) -or -not $oembed.html.Contains($commandPath + 'embed/')) {
            throw "Interactive embed missing: $name"
        }
        if ($html -match 'property="og:video:type" content="text/html"') { throw "HTML player advertised as video: $name" }
        if ($html -match '(?:property="og:url"|rel="canonical")[^>]*?/examples/') { throw "Duplicate sharing URL: $name" }
        if ($html.IndexOf('id="examples"') -gt $html.IndexOf('id="description"')) { throw "Recording must precede long help: $name" }
        foreach ($parameter in $help.parameters) {
            if (-not $parameter.type) { throw "Exported parameter type missing: $name/$($parameter.name)" }
        }
        foreach ($badges in [regex]::Matches($html, '<div class="meta">(.*?)</div>', [Text.RegularExpressions.RegexOptions]::Singleline)) {
            if ($badges.Value -match '<span>\s*</span>') { throw "Empty metadata badge: $name" }
        }
        if (-not $html.Contains('id="parameters"') -or -not $html.Contains('id="syntax"')) { throw "Help sections missing: $name" }
        $associated = @($package.recordings | Where-Object { $_.id -in $command.examples })
        $needsAddon = $false
        foreach ($example in $associated) {
            $meta = $example.metadata
            $graphics = $meta.imageCount -gt 0
            if ($graphics -and $meta.player -ne 'addon') { throw 'Graphics assigned to a plain player.' }
            if ($meta.player -eq 'addon') { $needsAddon = $true }
            if ($meta.kind -eq 'seeded-ui-replay' -and -not $html.Contains('deterministic UI frames')) { throw 'Unlabeled seeded preview.' }
        }
        if ($needsAddon -ne ($html -match '<div\b[^>]*\s(?:data-rewind-addon(?:\s|=|>)|data-deferred-player="addon")')) { throw "Wrong page player assignment: $name" }
        foreach ($asset in 'rewind-addon.min.js', 'rewind-addon.min.css') {
            if (-not $html.Contains("${asset}?v=$assetRevision")) { throw "Wrong player asset revision for $name" }
        }
        $checks.Add(@{name="ReferenceAndPackage_$($module.slug)_$name";passed=$true})
    }
    foreach ($example in $package.recordings) {
        $meta = $example.metadata
        $cast = Join-Path $packageRoot ('recordings/' + $meta.cast)
        if ($meta.exitCode -ne 0 -or (Get-FileHash $cast).Hash.ToLowerInvariant() -ne $meta.sha256) { throw 'Recording integrity failed.' }
        # Rewind exports version 2 packages: compressed media, inline metadata, no raw source casts.
        if ($package.version -notin @(2, 3) -or $meta.cast -notmatch '\.(cast|rewind)\.zst$') { throw 'Published recordings must be compressed resources.' }
    }
}
foreach ($file in Get-ChildItem $siteRoot -Filter *.html -Recurse) {
    foreach ($match in [regex]::Matches([IO.File]::ReadAllText($file.FullName), '(?:href|src)="([^"#]+)"')) {
        $url = $match.Groups[1].Value
        if ($url -cmatch '/Fullscreen(?=[/.?#]|$)') { throw "Noncanonical fullscreen URL: $url" }
        if (-not $url.StartsWith($prefix + '/')) { continue }
        $relative = $url.Substring($prefix.Length).TrimStart('/').Split('?')[0]
        if (-not (Test-Path (Join-Path $siteRoot $relative))) { throw "Broken resource: $url" }
    }
}
$checks.Add(@{name='LocalLinksAndAssets';passed=$true})
$checks.Add(@{name='AllPackageHashesAndRecordings';passed=$true})
$checks | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $siteRoot validation.json) -Encoding utf8NoBOM
Write-Output "PASS $($checks.Count) site checks"
