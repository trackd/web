$projectPath = Join-Path $env:REWIND_DOCS_WORKSPACE atlas-release
[void][IO.Directory]::CreateDirectory($projectPath)
Set-Location -LiteralPath $projectPath

$releaseBlock = New-StatusLineBlock -Name Release -ScriptBlock { 'Atlas v2.4' } -Bold
$checksBlock = New-StatusLineBlock -Name Checks -ScriptBlock { '24 checks passed' }
$regionBlock = New-StatusLineBlock -Name Region -ScriptBlock { 'eu-north' }
$branchBlock = New-StatusLineBlock -Name Branch -ScriptBlock { 'release/2.4' }

$glacier = @{
    Left = $releaseBlock, $branchBlock
    Center = $checksBlock
    Right = $regionBlock, 'PowerShell'
    Style = 'Rounded'
    BlendBackground = $true
    StartColor = '#163557'
    EndColor = '#147C77'
}

$dusk = $glacier.Clone()
$dusk.StartColor = '#332651'
$dusk.EndColor = '#9B4A64'

$ember = @{
    Left = $releaseBlock, $branchBlock
    Center = $checksBlock
    Right = $regionBlock, 'PowerShell'
    Style = 'Powerline'
    StartColor = '#6C382A'
    EndColor = '#A86D37'
}

$lagoon = @{
    Left = $releaseBlock, $checksBlock
    Style = 'Rounded'
    StartColor = '#174350'
    EndColor = '#176D66'
}

$ink = @{
    Left = $releaseBlock, $branchBlock
    Right = $regionBlock, 'PowerShell'
    Style = 'Plain'
    IconSet = 'None'
}

$rounded = @{
    Left = 'Directory', $releaseBlock
    Right = 'Status', 'Duration'
    Rows = 2
    ConnectRows = $true
    Style = 'Rounded'
    StartColor = '#40315D'
    EndColor = '#875979'
    ColorSymbolByExitCode = $true
    Symbol = '❯ '
}
