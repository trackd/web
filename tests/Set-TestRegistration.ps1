# Internal fixture builder; generates the same standalone inputs as a real module.
param([string]$Root, [object[]]$Module)
[void][IO.Directory]::CreateDirectory((Join-Path $Root input))
'{}' | Set-Content -LiteralPath (Join-Path $Root site.json)
foreach ($registration in $Module) {
    $definition = ($registration | ConvertTo-Json -Depth 30 | ConvertFrom-Json -AsHashtable)
    $identity = $definition.documentationId ?? $definition.slug
    $version = $definition.version ?? '1.0'
    $package = $definition.package ?? $identity
    $definition.package = $package
    [void]$definition.Remove('version')
    [void]$definition.Remove('documentationPath')
    [void]$definition.Remove('documentationVersions')
    $directory = Join-Path $Root "input/$identity"
    [void][IO.Directory]::CreateDirectory($directory)
    $definition | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath (Join-Path $directory module.json)
    @{ version = 1; packages = @(@{ slug = $identity; name = $package; version = $version; url = "https://www.powershellgallery.com/api/v2/package/$package/$version"; sha256 = ('0' * 64) }) } |
        ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $directory module.lock.json)
}
