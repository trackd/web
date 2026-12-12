. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$repositoryPath = Join-Path $env:REWIND_DOCS_WORKSPACE 'demo-project'
[void][IO.Directory]::CreateDirectory($repositoryPath)
Set-Content -LiteralPath (Join-Path $repositoryPath README.md) -Value '# Fictional documentation project'
& git -c core.longpaths=true -c init.defaultBranch=main init --quiet $repositoryPath
if ($LASTEXITCODE -ne 0) {
    throw 'Could not initialize the fictional prompt repository.'
}
& git -C $repositoryPath config core.longpaths true
if ($LASTEXITCODE -ne 0) {
    throw 'Could not configure long paths in the fictional prompt repository.'
}
Set-Location -LiteralPath $repositoryPath
$projectBlock = New-StatusLineBlock -Name Project -ScriptBlock { 'Atlas release' } -Foreground '#70e1c4' -Background '#142836' -Bold
$directoryBlock = New-StatusLineBlock -Kind Directory -Foreground '#e3eaf3' -Background '#233449'
$clockBlock = New-StatusLineBlock -Name Clock -ScriptBlock { Get-Date -Format 'HH:mm:ss' } -Foreground '#e8c282' -Background '#233449'
$promptStart = [Drawing.Color]::FromArgb(112, 225, 196)
$promptEnd = [Drawing.Color]::FromArgb(88, 166, 255)
$statusPreview = [StatusLine.StatusBarConfiguration]::new()
$statusPreview.Left = @($projectBlock, $directoryBlock)
$statusPreview.Right = @($clockBlock)
$statusPreview.StartColor = $promptStart
$statusPreview.EndColor = $promptEnd
$promptPreview = [StatusLine.PromptConfiguration]::new()
$promptPreview.Left = @($projectBlock, $directoryBlock)
$promptPreview.Right = @($clockBlock)
$promptPreview.StartColor = $promptStart
$promptPreview.EndColor = $promptEnd
$promptPreview.Symbol = '>'
$statusBlock = New-StatusLineBlock -Kind Status -Foreground '#ff7b72' -Background '#142836' -Bold
$durationBlock = New-StatusLineBlock -Kind Duration -Foreground '#e8c282' -Background '#233449' -MinimumDurationMilliseconds 1000
$promptPreview.Right = @($statusBlock, $durationBlock, $clockBlock)
$promptPreview.ColorSymbolByExitCode = $true
