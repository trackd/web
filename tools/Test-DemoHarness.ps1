<#
.SYNOPSIS
Checks shared demo startup and staged recording inputs.
.DESCRIPTION
Exercises real authored and interactive playbooks in an isolated temporary folder.
.EXAMPLE
./tools/Test-DemoHarness.ps1
.OUTPUTS
A success message.
.NOTES
Run in a fresh profileless PowerShell process.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$siteRoot = Split-Path $PSScriptRoot -Parent
$temporaryRoot = Join-Path ([IO.Path]::GetTempPath()) ('demo-theme-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temporaryRoot)
$harness = Join-Path $PSScriptRoot 'recording/demo'
. (Join-Path $harness 'Initialize-DemoSession.ps1')
if ($PSStyle.Formatting.TableHeader -cne ($PSStyle.Foreground.Cyan + $PSStyle.Bold) -or
    $PSStyle.Formatting.FormatAccent -cne ($PSStyle.Foreground.Cyan + $PSStyle.Bold) -or
    $PSStyle.Formatting.CustomTableHeaderLabel -cne ($PSStyle.Foreground.Cyan + $PSStyle.Bold + $PSStyle.Italic)) {
    throw 'PowerShell formatting styles differ from the demo configuration.'
}
$readLine = Get-PSReadLineOption
if ($readLine.KeywordColor -cne "`e[38;2;197;134;192m" -or $readLine.SelectionColor -cne "`e[48;2;38;79;120m") {
    throw 'PSReadLine did not accept the requested colors.'
}
foreach ($moduleName in 'TextMate', 'StatusLine') {
    $catalog = & (Join-Path $harness 'New-DemoHarness.ps1') -CatalogPath (Join-Path $siteRoot "examples/$moduleName/rewind.docs.json") -Destination (Join-Path $temporaryRoot $moduleName)
    $stagedRoot = Split-Path $catalog -Parent
    $definition = Get-Content $catalog -Raw | ConvertFrom-Json
    $theme = Get-Content (Join-Path $stagedRoot $definition.themePath) -Raw | ConvertFrom-Json
    if ($theme.palette.Count -ne 256 -or $theme.palette[0] -cne '#3B4252' -or
        $theme.palette[6] -cne '#88C0D0' -or $theme.palette[16] -cne '#000000' -or
        $theme.palette[231] -cne '#ffffff' -or $theme.palette[255] -cne '#eeeeee' -or
        $theme.bg -cne '#2E3440' -or $theme.fg -cne '#EBECF0' -or 'DemoHarness' -notin $definition.inputPaths) {
        throw 'Staged terminal palette or recording inputs differ.'
    }
    if ($moduleName -eq 'TextMate') {
        $book = Get-Content (Join-Path $stagedRoot 'Format-PowerShell.json') -Raw | ConvertFrom-Json
        if ($book.setup -notmatch 'Initialize-DemoSession' -or $book.setup -notmatch 'cmdlet.pre.ps1' -or
            'cmdlet.pre.ps1' -notin $book.inputPaths -or 'DemoHarness' -notin $book.inputPaths -or $book.setupScriptPath) {
            throw 'Authored setup or dependency capture was lost.'
        }
    }
    else {
        $sessionFile = Join-Path $stagedRoot 'Enable-StatusLine.Session.ps1'
        $tokens = $null
        $parseErrors = $null
        $syntax = [Management.Automation.Language.Parser]::ParseFile($sessionFile, [ref]$tokens, [ref]$parseErrors)
        if ($parseErrors.Count -or $syntax.ParamBlock.Parameters.Count -ne 1 -or
            $syntax.EndBlock.Statements[0].Extent.Text -notmatch 'Initialize-DemoSession') {
            throw 'Interactive loader must run after param and before the child launch.'
        }
    }
}
Write-Output 'Demo harness checks passed: formatting, PSReadLine, 256-color palette, authored setup, interactive child startup.'
