<#
.SYNOPSIS
Applies the shared demo formatting and interactive input colors.
.DESCRIPTION
Dot-source inside each recorded PowerShell process. The recording catalog supplies
the Nord terminal palette separately; this script configures PowerShell itself.
.EXAMPLE
. ./presentation/Initialize.ps1
.OUTPUTS
None.
.NOTES
Uses the bundled PSReadLine when available. Does not load a user profile.
#>
$PSStyle.OutputRendering = 'Ansi'
$PSStyle.Formatting.TableHeader = $PSStyle.Foreground.Cyan + $PSStyle.Bold
$PSStyle.Formatting.CustomTableHeaderLabel = $PSStyle.Foreground.Cyan + $PSStyle.Bold + $PSStyle.Italic
$PSStyle.Formatting.FormatAccent = $PSStyle.Foreground.Cyan + $PSStyle.Bold
$demoReadLineManifest = Join-Path $PSHOME 'Modules/PSReadLine/PSReadLine.psd1'
if (Test-Path -LiteralPath $demoReadLineManifest) {
    Import-Module $demoReadLineManifest -ErrorAction Stop
    Set-PSReadLineOption -Colors @{
        ContinuationPrompt = '#5a5a5a'
        Keyword = '#c586c0'
        Emphasis = '#ff0000'
        InlinePrediction = 'Gray'
        Selection = '{0}[48;2;38;79;120m' -f [char]27
        Type = '#4ec9b0'
        Variable = '#7cdcfe'
        String = '#ce9178'
        Comment = '#608b4e'
        Number = '#93cea8'
        Error = '#8b0000'
        ListPrediction = '{0}[0m{0}[38;2;78;201;176m' -f [char]27
    }
}
