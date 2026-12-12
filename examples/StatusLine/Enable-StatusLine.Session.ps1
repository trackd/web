<#
.SYNOPSIS
Opens an isolated interactive prompt and statusline tour.
.PARAMETER Interactive
Internal child-shell mode. The recorder starts the outer script without it.
.EXAMPLE
./Enable-StatusLine.Session.ps1
.NOTES
Creates staged, unstaged and untracked changes only in the recording workspace.
#>
[CmdletBinding()]
param([switch]$Interactive)

. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
if (-not $Interactive.IsPresent) {
    $executable = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
    & $executable -NoProfile -NoLogo -NoExit -File $PSCommandPath -Interactive
    exit $LASTEXITCODE
}
$ErrorActionPreference = 'Stop'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
Import-Module (Join-Path $PSHOME Modules/PSReadLine/PSReadLine.psd1) -ErrorAction Stop
Set-PSReadLineOption -HistorySaveStyle SaveNothing -PredictionSource None -BellStyle None
$repositoryPath = Join-Path $PSScriptRoot atlas-deployment
if (Test-Path -LiteralPath $repositoryPath) {
    throw 'The demo requires a new isolated repository.'
}
[void][IO.Directory]::CreateDirectory((Join-Path $repositoryPath src))
[void][IO.Directory]::CreateDirectory((Join-Path $repositoryPath empty-hooks))
function Invoke-DemoGit {
    # All mutations are confined to the newly created recording fixture.
    param([string[]]$Argument)
    & git -C $repositoryPath -c core.longpaths=true -c core.autocrlf=false -c commit.gpgsign=false -c "core.hooksPath=$repositoryPath/empty-hooks" -c user.name='Atlas Demo' -c user.email=demo@example.invalid @Argument
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not prepare the isolated Git fixture.'
    }
}
[IO.File]::WriteAllText((Join-Path $repositoryPath README.md), "# Atlas deployment`n`nAn isolated prompt demonstration.`n")
[IO.File]::WriteAllText((Join-Path $repositoryPath app.psd1), "@{ Region = 'north'; Replicas = 2 }`n")
[IO.File]::WriteAllText((Join-Path $repositoryPath src/Deploy.ps1), "Get-Date`n")
Invoke-DemoGit -Argument @('init', '--quiet', '--initial-branch=main')
Invoke-DemoGit -Argument @('config', 'core.longpaths', 'true')
Invoke-DemoGit -Argument @('config', 'core.autocrlf', 'false')
Invoke-DemoGit -Argument @('add', 'README.md', 'app.psd1', 'src/Deploy.ps1')
Invoke-DemoGit -Argument @('commit', '--quiet', '-m', 'Create Atlas deployment fixture')
Invoke-DemoGit -Argument @('checkout', '--quiet', '-b', 'feature/prompt-tour')
[IO.File]::AppendAllText((Join-Path $repositoryPath README.md), "`nPending documentation update.`n")
[IO.File]::WriteAllText((Join-Path $repositoryPath app.psd1), "@{ Region = 'north'; Replicas = 3 }`n")
Invoke-DemoGit -Argument @('add', 'app.psd1')
[IO.File]::WriteAllText((Join-Path $repositoryPath TODO.md), "Review release notes.`n")
Set-Location -LiteralPath $repositoryPath

$PromptConfig = @{
    Left = 'Elevation', 'HistoryId', 'Directory', 'Duration'
    ShellIntegration = 'Auto'
    DirectoryDepth = 2
    StartColor = '#0400fdff'
    EndColor = '#ff7b00ff'
    ElevatedColorStart = '#ff7b00ff'
    ElevatedColorEnd = '#cc2200'
    Padding = [string][char]0x2009
    ShellContext = $true
    Rows = 2
    BlockSeparator = $true
    Transient = $true
    TerminalProgress = $true
    ColorSymbolByExitCode = $true
}
Enable-Prompt @PromptConfig
$StatusConfig = @{
    Left = 'Errors', 'StackCount', 'NestedPrompt', 'Runspaces', 'Git'
    Center = 'Weather', 'Uptime'
    Right = 'Cpu', 'SystemMemory'
    StartColor = '#0400fdff'
    EndColor = '#ff7b00ff'
    WeatherLocation = 'Malmö'
    BlendBackground = $true
}
# Force only the terminal capability check for the recorder's headless terminal.
Enable-StatusLine @StatusConfig -Target HostWritable -Force
$ErrorActionPreference = 'Continue'
Clear-Host
Write-Host 'Prompt and statusline ready'
