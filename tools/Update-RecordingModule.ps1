<#
.SYNOPSIS
Locks a registered module release for reproducible documentation recording.
.DESCRIPTION
Downloads an explicit Gallery version, verifies its package identity and saves
the SHA-256 lock and site version. Does not install or execute the package.
.PARAMETER Module
Registered site slug or documentation identity.
.PARAMETER Version
Exact published Gallery version; never inferred from an untrusted download URL.
.PARAMETER SiteRoot
Site checkout to update. Defaults to this script's repository.
.EXAMPLE
./tools/Update-RecordingModule.ps1 -Module TextMate -Version 0.4.1 -WhatIf
.EXAMPLE
./tools/Update-RecordingModule.ps1 -Module fullscreen -Version 0.5.0
.OUTPUTS
The locked package identity and digest.
.NOTES
Source release notifications and GitHub credentials belong to the site workflow.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$Module,
    [Parameter(Mandatory)]
    [ValidatePattern('^\d+\.\d+(?:\.\d+){0,2}(?:-[A-Za-z0-9][A-Za-z0-9.-]*)?$')]
    [string]$Version,
    [string]$SiteRoot = (Split-Path $PSScriptRoot -Parent)
)
$ErrorActionPreference = 'Stop'
$plan = & (Join-Path $PSScriptRoot Get-RecordingPlan.ps1) -Module $Module -SiteRoot $SiteRoot
$identity = $plan.modules[0].slug
$configPath = Join-Path $SiteRoot site.json
$lockPath = Join-Path $SiteRoot recording-inputs.lock.json
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
$registration = $config.modules | Where-Object { $_.slug -ieq $Module -or $_.documentationId -ieq $Module }
$lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json
if ($lock.version -ne 1) {
    throw 'Unsupported recording input lock.'
}
if (-not $PSCmdlet.ShouldProcess("$identity $Version", 'Download and lock Gallery release')) {
    return
}
$archive = Join-Path ([IO.Path]::GetTempPath()) ('web-gallery-' + [guid]::NewGuid().ToString('N') + '.nupkg')
$packageUrl = "https://www.powershellgallery.com/api/v2/package/$($registration.package)/$Version"
try {
    Invoke-WebRequest -Uri $packageUrl -OutFile $archive
    $zip = [IO.Compression.ZipFile]::OpenRead($archive)
    try {
        $specs = @($zip.Entries | Where-Object { $_.FullName -notmatch '[/\\]' -and $_.FullName.EndsWith('.nuspec') })
        if ($specs.Count -ne 1) {
            throw 'Gallery package must contain one root nuspec.'
        }
        $stream = $specs[0].Open()
        $settings = [Xml.XmlReaderSettings]::new()
        $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
        $settings.XmlResolver = $null
        $reader = [Xml.XmlReader]::Create($stream, $settings)
        try {
            $document = [Xml.XmlDocument]::new()
            $document.XmlResolver = $null
            $document.Load($reader)
            $metadata = $document.SelectSingleNode('/*[local-name()="package"]/*[local-name()="metadata"]')
            $packageName = $metadata.SelectSingleNode('*[local-name()="id"]').InnerText
            $packageVersion = $metadata.SelectSingleNode('*[local-name()="version"]').InnerText
            if ($packageName -ine $registration.package -or $packageVersion -ine $Version) {
                throw 'Gallery package identity differs from the requested release.'
            }
        }
        finally {
            $reader.Dispose()
            $stream.Dispose()
        }
    }
    finally {
        $zip.Dispose()
    }
    $package = [pscustomobject]@{
        slug = $identity
        name = $registration.package
        version = $Version
        url = $packageUrl
        sha256 = (Get-FileHash -LiteralPath $archive).Hash.ToLowerInvariant()
    }
    $lock.packages = @($lock.packages | Where-Object slug -INE $identity) + @($package)
    $registration.version = $Version
    $galleryPath = Join-Path $SiteRoot content/gallery-packages.json
    if (Test-Path -LiteralPath $galleryPath) {
        $gallery = Get-Content -LiteralPath $galleryPath -Raw | ConvertFrom-Json
        $gallery.packages = @($gallery.packages | Where-Object name -INE $registration.package) + @([pscustomobject]@{
            name = $registration.package
            version = $Version
            url = "https://www.powershellgallery.com/packages/$($registration.package)/$Version"
        })
        $gallery.verifiedAt = [DateTimeOffset]::UtcNow.ToString('O')
        $gallery | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $galleryPath -Encoding utf8NoBOM
    }
    $lock | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $lockPath -Encoding utf8NoBOM
    $config | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $configPath -Encoding utf8NoBOM
    $package
}
finally {
    if ([IO.File]::Exists($archive)) {
        [IO.File]::Delete($archive)
    }
}
