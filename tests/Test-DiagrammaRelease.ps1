<#
.SYNOPSIS
Checks Diagramma release selection without contacting GitHub or NuGet.
.EXAMPLE
./tests/Test-DiagrammaRelease.ps1
.OUTPUTS
A success message.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$resolver = Join-Path $PSScriptRoot ../tools/Get-DiagrammaRelease.ps1
$commit = 'a' * 40
$tag = 'v0.10.0'
$requests = [Collections.Generic.List[string]]::new()
$packageCommit = $commit

function Invoke-RestMethod {
    param($Uri, $Headers, $TimeoutSec)
    if (!$Headers.Accept -or $TimeoutSec -le 0) { throw 'Missing GitHub request settings.' }
    $requests.Add($Uri)
    switch ($Uri) {
        'https://api.github.com/repos/trackd/Diagramma/releases/latest' {
            if (!$tag) {
                $response = [Net.Http.HttpResponseMessage]::new([Net.HttpStatusCode]::NotFound)
                throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('No public release', $response)
            }
            return @{ tag_name = $tag; draft = $false; prerelease = $false }
        }
        'https://api.github.com/repos/trackd/Diagramma/commits/v0.10.0' {
            return @{ sha = $commit }
        }
        default { throw "Unexpected GitHub request $Uri" }
    }
}

function Invoke-WebRequest {
    param($Uri, $TimeoutSec)
    if ($TimeoutSec -le 0) { throw 'Missing NuGet timeout.' }
    if ($Uri -cnotmatch '^https://api\.nuget\.org/v3-flatcontainer/([a-z.]+)/0\.10\.0/\1\.nuspec$') {
        throw "Unexpected NuGet request $Uri"
    }
    $id = $Matches[1]
    $requests.Add($id)
    $xml = @"
<package xmlns="http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd">
  <metadata>
    <id>$id</id><version>0.10.0</version>
    <repository url="https://github.com/trackd/diagramma" commit="$packageCommit" />
  </metadata>
</package>
"@
    @{ RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($xml)) }
}

$pin = & $resolver -Reference $commit
if ($pin.Commit -cne $commit -or $requests.Count) { throw 'Pins must resolve offline.' }
foreach ($current in '0.10.0', '0.11.0') {
    if (& $resolver -Reference latest -CurrentVersion $current) { throw "Rebuilding $current would repeat or downgrade." }
}
if ($requests.Count -ne 2) { throw 'Unchanged releases should skip package checks.' }
$requests.Clear()
$result = & $resolver -Reference latest -CurrentVersion 0.9.0
if ($result.Commit -cne $commit -or $result.Version -cne '0.10.0' -or $requests.Count -ne 8 -or 'diagramma.cli' -notin $requests) {
    throw 'Expected one verified release with six packages.'
}
$packageCommit = 'b' * 40
try {
    & $resolver -Reference latest
    throw 'Accepted a mismatched package.'
}
catch {
    if ($_.Exception.Message -notlike '*does not match the Diagramma release*') { throw }
}
$tag = 'v0.11.0-beta.1'
try {
    & $resolver -Reference latest
    throw 'Accepted a preview.'
}
catch {
    if ($_.Exception.Message -notlike 'Expected a published stable*') { throw }
}
$tag = $null
if (!(Test-Path -LiteralPath "$PSScriptRoot/../input/Diagramma/module.lock.json")) {
    if (& $resolver -Reference latest) { throw 'Expected no library before the first release.' }
}
try {
    & $resolver -Reference latest -CurrentVersion 0.1.0
    throw 'A missing release must not replace a deployed library.'
}
catch [Microsoft.PowerShell.Commands.HttpResponseException] {
    if ([int]$_.Exception.Response.StatusCode -ne 404) { throw }
}
'PASS Diagramma first release, pins, stable upgrades, unchanged versions, package mismatch and preview rejection.'
