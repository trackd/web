[CmdletBinding()]
param([Parameter(Mandatory)][string]$Name)
$ErrorActionPreference = 'Stop'
[void][IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot '.signals'))
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
$PSStyle.OutputRendering = 'Ansi'
Import-Module $env:FULLSCREEN_DOCS_MODULE -ErrorAction Stop
$demoRoot = Join-Path $PSScriptRoot '.sandbox'
New-Item $demoRoot -ItemType Directory -Force | Out-Null
Set-Location $demoRoot
$escape = [char]27
$records = foreach ($index in 1..24) {
    [pscustomobject]@{
        Service = @('Atlas API','Beacon worker','Cedar cache','Delta gateway')[$index % 4] + " $index"
        Region = @('North','West','Central')[$index % 3]
        State = if ($index % 5) { 'Healthy' } else { 'Deploying' }
        LatencyMs = 12 + $index * 3
        Replicas = 2 + $index % 4
    }
}
$layout = New-TuiDefinition -Title 'Atlas deployment' -State @{ name = 'Demo operator' }
Start-Sleep -Milliseconds 500
switch ($Name) {
    'Show-ObjectTable' { $records | Show-ObjectTable -Title 'Atlas services · sample data' -Property Service,Region,State,LatencyMs,Replicas }
    'Out-Chart' { $records | Select-Object -First 8 | Out-Chart -XProperty Service -YProperty LatencyMs -GraphType Bars -ChartRenderer Native -Title 'Request latency · synthetic data' }
    'Show-FileManager' {
        New-Item 'docs','src','tests' -ItemType Directory -Force | Out-Null
        Set-Content README.md '# Atlas sample project'
        Set-Content settings.json '{"region":"north","replicas":3}'
        Show-FileManager -Path .
    }
    'Show-Commander' {
        New-Item 'source','release' -ItemType Directory -Force | Out-Null
        Set-Content source/README.md '# Atlas release notes'
        Set-Content source/deploy.ps1 "Write-Output 'Sample deployment'"
        Show-Commander -LeftPath ./source -RightPath ./release
    }
    'Show-LogViewer' {
        $logs = foreach ($index in 1..35) { '2026-01-15T10:{0:00}:00Z {1} Atlas request={2:000} latency={3}ms' -f ($index % 60),@('INFO','INFO','WARN','ERROR')[$index % 4],$index,(12+$index) }
        Set-Content application.log $logs
        Show-LogViewer -Path ./application.log
    }
    'Show-GitManager' {
        $siteRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        Show-GitManager -Path $siteRoot -ReadOnly
    }
    'Show-GitHubManager' { Show-GitHubManager -Repository trackd/fullscreen -View Runs -ReadOnly }
    'Show-TuiDesigner' { $layout | Show-TuiDesigner }
    'Invoke-Tui' { $layout | Invoke-Tui }
    'Get-FullscreenTheme' { Get-FullscreenTheme | Select-Object -First 8 | Format-Table -AutoSize }
    'Get-TuiControl' { Get-TuiControl -Name TextBlock | Format-List }
    'New-TuiControl' {
        $control = New-TuiControl TextBlock -Id status -Text 'Ready to deploy'
        $control | ConvertTo-Json -Depth 5
    }
    'New-TuiDefinition' { $layout | ConvertTo-Json -Depth 7 }
    'Export-TuiDefinition' {
        $layout | Export-TuiDefinition -Path ./atlas.tui.json -Script:$false -Force
        Get-Content ./atlas.tui.json | Select-Object -First 24
    }
    'Import-TuiDefinition' {
        $layout | Export-TuiDefinition -Path ./atlas.tui.json -Script:$false -Force
        Import-TuiDefinition -Path ./atlas.tui.json | ConvertTo-Json -Depth 5
    }
    default { throw "No executable example for $Name" }
}
[IO.File]::WriteAllText((Join-Path $PSScriptRoot '.signals/EXAMPLE_COMPLETE'), '')
Start-Sleep -Seconds 2
