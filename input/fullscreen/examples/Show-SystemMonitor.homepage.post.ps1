try {
    Remove-Job -Job $homepageDiskJob -Force
}
finally {
    . (Join-Path $PSScriptRoot 'Show-SystemMonitor.post.ps1')
}
