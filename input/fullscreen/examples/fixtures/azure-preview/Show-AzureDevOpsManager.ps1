$ErrorActionPreference = 'Stop'
Add-Type -Path (Join-Path $PSScriptRoot 'AzurePreviewHandler.cs')
$client = [fullscreen.Development.AzureDevOpsClient]::new('atlas-preview', 'fixture', $true, [AzurePreviewHandler]::new())
$backend = [fullscreen.Development.AzureDevOpsBackend]::new($client, 'Atlas', 'Release')
$app = [fullscreen.Development.DeveloperApp]::new(
    $backend, 0, 30, $true, $false, [string[]]@('Stories', 'Tasks', 'Backlog', 'PullRequests')
)
try {
    [fullscreen.Hosting.FullscreenHost]::Run($app, [Threading.CancellationToken]::None)
}
finally {
    $app.Dispose()
}
