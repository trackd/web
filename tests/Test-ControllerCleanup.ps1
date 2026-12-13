<#
.SYNOPSIS
Checks module-search-path restoration when the recorder cannot be imported.
.EXAMPLE
./tests/Test-ControllerCleanup.ps1
.OUTPUTS
A success message.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$temporary = Join-Path ([IO.Path]::GetTempPath()) ('rewind-controller-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $temporary
try {
    @{ version = 1; modules = @(@{ slug = 'Probe'; modulePath = 'Probe/Probe.psd1' }) } |
        ConvertTo-Json -Depth 4 | Set-Content (Join-Path $temporary plan.json)
    $probe = Join-Path $temporary probe.ps1
    @'
param($Controller, $Root)
$ErrorActionPreference = 'Stop'
$env:PSModulePath = $Root
$before = $env:PSModulePath
$failed = $false
try {
    & $Controller -PlanPath (Join-Path $Root plan.json) -ArtifactRoot $Root -RecorderRoot $Root -Destination (Join-Path $Root output)
}
catch {
    $failed = $true
}
if (-not $failed -or $env:PSModulePath -cne $before -or (Test-Path (Join-Path $Root output))) {
    throw 'Recorder import failure leaked module paths or created output.'
}
'@ | Set-Content $probe
    $shell = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
    & $shell -NoProfile -File $probe -Controller (Join-Path $siteRoot tools/Invoke-SiteDocumentation.ps1) -Root $temporary
    if ($LASTEXITCODE -ne 0) {
        throw 'Controller cleanup regression failed.'
    }
}
finally {
    $resolved = [IO.Path]::GetFullPath($temporary)
    $parent = [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath())
    if ([IO.Path]::GetDirectoryName($resolved) -ne $parent -or -not ([IO.Path]::GetFileName($resolved)).StartsWith('rewind-controller-', [StringComparison]::Ordinal)) {
        throw 'Unexpected controller test cleanup path.'
    }
    Remove-Item -LiteralPath $temporary -Recurse -Force
}
'PASS module paths and outputs restored after recorder import failure.'
