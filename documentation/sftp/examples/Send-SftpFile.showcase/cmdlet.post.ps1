try {
    if ($fixtureTunnel) {
        Remove-SshTunnel -Tunnel $fixtureTunnel -ErrorAction SilentlyContinue
    }
    Get-SftpSession | Where-Object Name -EQ docs | Disconnect-SftpServer
}
finally {
    if ($fixtureServer) {
        $fixtureServer | Stop-SftpTestServer
    }
}

