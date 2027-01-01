<#
.SYNOPSIS
Resolves a Diagramma commit for the website build.
.DESCRIPTION
Accepts an explicit pin or verifies that the latest stable GitHub release
and every registered NuGet package identify the same source commit.
.PARAMETER Reference
A full commit SHA or latest.
.PARAMETER CurrentVersion
Return nothing when the deployed version is already current or newer.
.EXAMPLE
./tools/Get-DiagrammaRelease.ps1 -Reference latest -CurrentVersion 0.1.0
.OUTPUTS
A commit and optional release version.
.NOTES
GH_TOKEN is only sent to GitHub. No package code is loaded.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^(latest|[0-9a-f]{40})$')]
    [string]$Reference,

    [string]$CurrentVersion
)
$ErrorActionPreference = 'Stop'
if ($Reference -ne 'latest') {
    return [pscustomobject]@{ Commit = $Reference; Version = '' }
}

$config = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '../content/libraries/diagramma.json') | ConvertFrom-Json
$github = 'https://api.github.com/repos/trackd/Diagramma'
$githubHeaders = @{ Accept = 'application/vnd.github+json' }
if ($env:GH_TOKEN) {
    $githubHeaders.Authorization = "Bearer $env:GH_TOKEN"
}
try {
    $release = Invoke-RestMethod -Uri "$github/releases/latest" -Headers $githubHeaders -TimeoutSec 20
}
catch [Microsoft.PowerShell.Commands.HttpResponseException] {
    # GitHub returns 404 before the first public stable release.
    if ([int]$_.Exception.Response.StatusCode -eq 404 -and !$CurrentVersion -and
        !(Test-Path -LiteralPath "$PSScriptRoot/../input/Diagramma/module.lock.json")) {
        return
    }
    throw
}
if ($release.draft -or $release.prerelease -or $release.tag_name -cnotmatch '^v(\d+\.\d+\.\d+)$') {
    throw 'Expected a published stable Diagramma release tagged vX.Y.Z.'
}
$version = $Matches[1]
if ($CurrentVersion -and [version]$CurrentVersion -ge [version]$version) {
    return
}
$commit = (Invoke-RestMethod -Uri "$github/commits/v$version" -Headers $githubHeaders -TimeoutSec 20).sha
if ($commit -cnotmatch '^[0-9a-f]{40}$') {
    throw "Invalid commit for Diagramma v$version."
}
foreach ($package in $config.packages) {
    $id = $package.name.ToLowerInvariant()
    $address = "https://api.nuget.org/v3-flatcontainer/$id/$version/$id.nuspec"
    $response = Invoke-WebRequest -Uri $address -TimeoutSec 20
    $document = [xml]::new()
    $response.RawContentStream.Position = 0
    $document.Load($response.RawContentStream)
    $metadata = $document.package.metadata
    if ($metadata.id -ine $id -or $metadata.version -cne $version -or
        $metadata.repository.url -ine $config.repository -or $metadata.repository.commit -cne $commit) {
        throw "$id $version does not match the Diagramma release at $commit."
    }
}
[pscustomobject]@{ Commit = $commit; Version = $version }
