<#
.SYNOPSIS
Checks standalone module restoration without network access.
.DESCRIPTION
Restores a module and a locked dependency with an unrelated invalid registration
present. Checks that only selected sources and plan entries enter the bundle.
.EXAMPLE
./tests/Test-ModuleIsolation.ps1
.EXAMPLE
Get-Help ./tests/Test-ModuleIsolation.ps1 -Full
.OUTPUTS
A success message; throws on cross-module coupling or changed authored inputs.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$temporary = Join-Path $siteRoot ('.local/isolation-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temporary)
& (Join-Path $PSScriptRoot Set-TestRegistration.ps1) -Root $temporary -Module @(@{ slug = 'Demo'; package = 'Demo'; dependencies = @{ Helper = 'Helper/Helper.psd1' } })
foreach ($directory in 'input/Demo/examples', 'input/shared-presentation', 'input/Unrelated', 'archive') {
    [void][IO.Directory]::CreateDirectory((Join-Path $temporary $directory))
}
'Not JSON. A different module cannot block this recording.' | Set-Content (Join-Path $temporary input/Unrelated/module.json)
'A fixture belonging to another module.' | Set-Content (Join-Path $temporary input/Unrelated/private.txt)
'# Shared presentation' | Set-Content (Join-Path $temporary input/shared-presentation/Initialize.ps1)
'{"version":1,"columns":80,"rows":24}' | Set-Content (Join-Path $temporary input/shared-presentation/recording-profile.json)
@{ version = 1; dependencies = @{ Presentation = '../input/shared-presentation' }; recordingProfilePath = '../input/shared-presentation/recording-profile.json' } |
    ConvertTo-Json -Depth 10 | Set-Content (Join-Path $temporary input/defaults.json)
'{"steps":[{"command":"Get-Date"}]}' | Set-Content (Join-Path $temporary input/Demo/examples/Get-Demo.1.json)
foreach ($name in 'Demo', 'Helper') {
    "@{ ModuleVersion = '1.0' }" | Set-Content (Join-Path $temporary "archive/$name.psd1")
}
$archive = Join-Path $temporary fixtures.zip
[IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $temporary archive), $archive)
$hash = (Get-FileHash -LiteralPath $archive).Hash.ToLowerInvariant()
$packages = foreach ($name in 'Demo', 'Helper') { @{ slug = $name; name = $name; version = '1.0'; url = "https://fixture.invalid/$name.zip"; sha256 = $hash } }
@{ version = 1; packages = @($packages) } | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $temporary input/Demo/module.lock.json)
@{ version = 1; runtime = @{ url = 'https://fixture.invalid/runtime.zip'; sha256 = $hash }; linuxRuntime = @{ url = 'https://fixture.invalid/runtime.zip'; sha256 = $hash }; recorder = @{ path = 'fixtures.zip'; sha256 = $hash } } |
    ConvertTo-Json -Depth 10 | Set-Content (Join-Path $temporary input/runtime.lock.json)
function Invoke-WebRequest {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Local fixture replaces downloads; no HTTP requests are made.')]
    param([string]$Uri, [string]$OutFile)
    if (-not $Uri.StartsWith('https://fixture.invalid/')) { throw 'Unexpected network request.' }
    Copy-Item -LiteralPath $archive -Destination $OutFile
}
$bundle = Join-Path $temporary bundle
& (Join-Path $siteRoot tools/Initialize-RecordingInput.ps1) -SiteRoot $temporary -Module Demo -Destination $bundle | Out-Null
$plan = Get-Content (Join-Path $bundle plan.json) -Raw | ConvertFrom-Json
if ($plan.modules.Count -ne 1 -or $plan.modules[0].slug -cne 'Demo') { throw 'Bundle contains another module plan.' }
if (Test-Path (Join-Path $bundle input/Unrelated)) { throw 'Bundle copied another module source tree.' }
foreach ($path in 'modules/Demo/Demo.psd1', 'modules/Helper/Helper.psd1', 'input/shared-presentation/Initialize.ps1', 'input/Demo/examples/Get-Demo.1.json') {
    if (-not (Test-Path (Join-Path $bundle $path))) { throw "Required standalone input was not restored: $path" }
}
$index = Get-Content (Join-Path $bundle inputs.sha256.json) -Raw | ConvertFrom-Json
if ($index.path -match 'Unrelated') { throw 'Another module entered the input fingerprint.' }
foreach ($file in $index) {
    if ((Get-FileHash -LiteralPath (Join-Path $bundle $file.path)).Hash -ine $file.sha256) { throw 'Restored input integrity failed.' }
}
foreach ($version in '1.9', '1.10.0-rc.2', '1.10.0-rc.10', '1.10.0') {
    $package = Join-Path $temporary "output/modules/Demo/$version"
    [void][IO.Directory]::CreateDirectory($package)
    @{ module = @{ version = $version } } | ConvertTo-Json | Set-Content (Join-Path $package rewind-docs.json)
}
$registration = (& (Join-Path $siteRoot tools/Get-SiteConfiguration.ps1) -SiteRoot $temporary -Module Demo).modules[0]
if ($registration.documentationPath -cne 'output/modules/Demo/1.10.0' -or ($registration.documentationVersions -join ',') -cne 'output/modules/Demo/1.10.0-rc.10,output/modules/Demo/1.10.0-rc.2,output/modules/Demo/1.9') {
    throw 'Module versions were not ordered numerically with stable releases before prereleases.'
}
$rejected = $false
try {
    & (Join-Path $siteRoot tools/Invoke-RecordingRefresh.ps1) -SiteRoot $temporary -BundleRoot $bundle -Destination (Join-Path $temporary partial) -Module Demo -CommandName Get-Demo
}
catch {
    $rejected = $_.Exception.Message -like 'A release change requires*'
    if (-not $rejected) { throw }
}
if (-not $rejected) { throw 'Partial refresh was allowed to relabel an old recording as a new release.' }
'PASS isolated module, explicitly locked dependency, shared defaults and bounded plan; no downloads.'
