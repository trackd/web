. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$fixtureRoot = Join-Path $env:REWIND_DOCS_WORKSPACE 'transfer-fixture'
$localFolder = Join-Path $fixtureRoot local
$downloadFolder = Join-Path $fixtureRoot downloaded
$remoteRoot = Join-Path $fixtureRoot remote
foreach ($directory in @($localFolder, $downloadFolder, (Join-Path $remoteRoot reports), (Join-Path $remoteRoot upload))) {
    [void][IO.Directory]::CreateDirectory($directory)
}
@'
Region,Sales
north,42
south,31
'@ | Set-Content (Join-Path $localFolder sales.csv)
Set-Content (Join-Path $remoteRoot reports/status.txt) 'Deployment complete. All checks passed.'
@'
Region,Sales
north,42
'@ | Set-Content (Join-Path $remoteRoot reports/sales.csv)
Set-Content (Join-Path $remoteRoot upload/stale.tmp) 'Disposable fixture'
Set-Content (Join-Path $remoteRoot upload/run.sh) 'echo ready'
$fixtureServer = Start-SftpTestServer -Root $remoteRoot
$connectionOptions = @{
    HostName = $fixtureServer.HostName
    Port = $fixtureServer.Port
    Credential = $fixtureServer.Credential
    HostKeyFingerprint = $fixtureServer.HostKeyFingerprint
}
$fixtureSession = Connect-SftpServer @connectionOptions -Name docs
$fixtureTunnel = $null
Set-Location $localFolder
