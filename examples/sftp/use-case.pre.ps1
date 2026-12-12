$root = Join-Path $env:REWIND_DOCS_WORKSPACE 'server-root'
[void][IO.Directory]::CreateDirectory((Join-Path $root reports))
Set-Content -LiteralPath (Join-Path $root reports/status.txt) -Value 'Deployment complete. All checks passed.'
$serverStart = [Diagnostics.ProcessStartInfo]::new((Get-Command dotnet).Source)
$password = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(18))
foreach ($argument in @((Join-Path $env:REWIND_EXAMPLE_ROOT 'server/sftp.TestServer.Host.dll'), '--root', $root, '--user', 'demo', '--password', $password)) {
    $serverStart.ArgumentList.Add($argument)
}
$serverStart.RedirectStandardInput = $true
$serverStart.RedirectStandardOutput = $true
$serverStart.UseShellExecute = $false
$demoServer = [Diagnostics.Process]::Start($serverStart)
$ready = $demoServer.StandardOutput.ReadLineAsync()
if (-not $ready.Wait(30000) -or -not $ready.Result) {
    $demoServer.Kill()
    throw 'The loopback documentation server did not start.'
}
$connection = $ready.Result | ConvertFrom-Json
$credential = [pscredential]::new('demo', (ConvertTo-SecureString $password -AsPlainText -Force))
$null = Connect-SftpServer -HostName 127.0.0.1 -Port $connection.port -Credential $credential -HostKeyFingerprint $connection.fingerprint -Name docs
