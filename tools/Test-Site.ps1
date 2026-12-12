[CmdletBinding()]
param([Parameter(Mandatory)][string]$Path)
$ErrorActionPreference = 'Stop'
$sourceRoot = Split-Path $PSScriptRoot -Parent
$siteRoot = (Resolve-Path $Path).Path
$config = Get-Content (Join-Path $sourceRoot site.json) -Raw | ConvertFrom-Json
$prefix = (Get-Content (Join-Path $siteRoot build.json) -Raw | ConvertFrom-Json).basePath
$checks = [Collections.Generic.List[object]]::new()
foreach ($module in $config.modules) {
    if ($module.slug -eq 'TerminalSessions') {
        $plan = Get-Content -LiteralPath (Join-Path $sourceRoot examples/TerminalSessions/plan.json) -Raw | ConvertFrom-Json
        if (($module.platforms -join ',') -cne 'Windows' -or ($plan.modules[0].platforms -join ',') -cne 'Windows' -or $module.status -cne 'Windows only') {
            throw 'TerminalSessions must declare its Windows-only requirement.'
        }
        if (-not ([IO.File]::ReadAllText((Join-Path $siteRoot TerminalSessions/index.html))).Contains('Windows only')) {
            throw 'TerminalSessions Windows-only requirement is missing from the overview.'
        }
    }
    $packageRoot = Join-Path $siteRoot "documentation/$($module.slug)"
    $package = Get-Content (Join-Path $packageRoot rewind-docs.json) -Raw | ConvertFrom-Json
    if ($package.format -ne 'rewind-docs' -or $package.version -notin @(1, 2)) { throw 'Unsupported documentation package.' }
    foreach ($file in $package.files) {
        $target = [IO.Path]::GetFullPath($file.path, $packageRoot)
        $relative = [IO.Path]::GetRelativePath($packageRoot, $target)
        if ([IO.Path]::IsPathRooted($file.path) -or $relative -eq '..' -or $relative.StartsWith('../') -or $relative.StartsWith('..\')) { throw 'Package resource escapes its root.' }
        if ((Get-FileHash -LiteralPath $target).Hash.ToLowerInvariant() -ne $file.sha256) { throw "Package integrity failed: $($file.path)" }
    }
    foreach ($command in $package.commands) {
        $name = $command.name
        $help = Get-Content -LiteralPath (Join-Path $packageRoot $command.help) -Raw | ConvertFrom-Json
        if (-not $command.primary) { throw "Dedicated example missing: $($module.slug)/$name" }
        $primary = $package.recordings | Where-Object id -EQ $command.primary
        if ($primary.playbook -cne "$name.json") { throw "Dedicated playbook missing: $($module.slug)/$name" }
        $informationPath = $primary.sourceRoot + "/$name.example.json"
        if ($informationPath -notin $package.files.path) { throw "Example explanation missing: $($module.slug)/$name" }
        $information = Get-Content -LiteralPath (Join-Path $packageRoot $informationPath) -Raw | ConvertFrom-Json
        if ($information.command -cne $name -or -not $information.useCase -or -not $information.whatToNotice) { throw "Incomplete example explanation: $($module.slug)/$name" }
        $page = Join-Path $siteRoot "$($module.slug)/cmdlets/$($name.ToLowerInvariant())/index.html"
        $html = Get-Content $page -Raw
        $commandPath = "/$($module.slug)/cmdlets/$($name.ToLowerInvariant())/"
        foreach ($suffix in @('', 'poster.png', 'embed/', 'oembed.json')) {
            if (-not $html.Contains($commandPath + $suffix)) { throw "Command preview resource missing: $name/$suffix" }
        }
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
            $meta = if ($example.metadata -is [string]) { Get-Content (Join-Path $packageRoot $example.metadata) -Raw | ConvertFrom-Json } else { $example.metadata }
            $graphics = $meta.imageCount -gt 0
            if ($graphics -and $meta.player -ne 'addon') { throw 'Graphics assigned to a plain player.' }
            if ($meta.player -eq 'addon') { $needsAddon = $true }
            if ($meta.kind -eq 'seeded-ui-replay' -and -not $html.Contains('deterministic UI frames')) { throw 'Unlabeled seeded preview.' }
        }
        if ($needsAddon -ne $html.Contains('data-rewind-addon')) { throw "Wrong page player assignment: $name" }
        $checks.Add(@{name="ReferenceAndPackage_$($module.slug)_$name";passed=$true})
    }
    foreach ($example in $package.recordings) {
        $meta = if ($example.metadata -is [string]) { Get-Content (Join-Path $packageRoot $example.metadata) -Raw | ConvertFrom-Json } else { $example.metadata }
        $cast = Join-Path $packageRoot ('recordings/' + $meta.cast)
        if ($meta.exitCode -ne 0 -or (Get-FileHash $cast).Hash.ToLowerInvariant() -ne $meta.sha256) { throw 'Recording integrity failed.' }
        if ($package.version -eq 2) {
            if ($meta.cast -notmatch '\.(cast|rewind)\.zst$') { throw 'Published recordings must be compressed.' }
            continue
        }
        if ($meta.presentation) {
            $raw = Join-Path $packageRoot ('recordings/' + $meta.presentation.sourceCast)
            if ((Get-FileHash $raw).Hash.ToLowerInvariant() -ne $meta.presentation.sourceSha256) { throw 'Raw recording changed.' }
            $elapsed = 0.0
            $lines = Get-Content $cast
            $version = ($lines[0] | ConvertFrom-Json).version
            foreach ($line in $lines | Select-Object -Skip 1) {
                $event = $line | ConvertFrom-Json
                if ([double]$event[0] -lt 0) { throw 'Negative event time.' }
                if ($version -eq 3) { $elapsed += [double]$event[0] } else { $elapsed = [double]$event[0] }
            }
            if ([Math]::Abs($elapsed - $meta.presentation.duration) -gt 0.000001) { throw 'Presentation duration mismatch.' }
        }
        if ([IO.File]::ReadAllText($cast) -match 'EXAMPLE_COMPLETE|HELP_3_COMPLETE|HELP_MOUSE_COMPLETE|DESIGNER_MOUSE_COMPLETE|DESIGNER_SAVED_ADDED_CONTROL|\.signals/') { throw 'Internal control labels in recording.' }
    }
}
foreach ($file in Get-ChildItem $siteRoot -Filter *.html -Recurse) {
    foreach ($match in [regex]::Matches([IO.File]::ReadAllText($file.FullName), '(?:href|src)="([^"#]+)"')) {
        $url = $match.Groups[1].Value
        if (-not $url.StartsWith($prefix + '/')) { continue }
        $relative = $url.Substring($prefix.Length).TrimStart('/').Split('?')[0]
        if (-not (Test-Path (Join-Path $siteRoot $relative))) { throw "Broken resource: $url" }
    }
}
$checks.Add(@{name='LocalLinksAndAssets';passed=$true})
$checks.Add(@{name='AllPackageHashesAndRecordings';passed=$true})
$checks | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $siteRoot validation.json) -Encoding utf8NoBOM
Write-Host "PASS $($checks.Count) site checks"
