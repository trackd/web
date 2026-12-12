try {
    Get-SftpSession -Name docs | Disconnect-SftpServer
}
finally {
    if ($demoServer -and -not $demoServer.HasExited) {
        $demoServer.StandardInput.Close()
        if (-not $demoServer.WaitForExit(5000)) {
            $demoServer.Kill()
        }
    }
    if ($demoServer) {
        $demoServer.Dispose()
    }
}
