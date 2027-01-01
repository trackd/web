<#
.SYNOPSIS
As fixtures.setup.ps1, and makes sure that the command line is there.
.DESCRIPTION
The recording runs diagramma, the .NET tool of the package Diagramma.Cli. It is not installed here: a recording must not change
the computer, and must not record another version than the one it is for.
.NOTES
Install the same CLI version as the module before recording.
#>
[CmdletBinding()]
param()

. (Join-Path $PSScriptRoot 'fixtures.setup.ps1')
$moduleVersion = (Get-Command Compare-Diagram -Module Diagramma -ErrorAction Stop).Module.Version.ToString(3)
if (-not (Get-Command -Name diagramma -CommandType Application -ErrorAction Ignore)) {
    throw "Install the comparison tool with dotnet tool install -g Diagramma.Cli --version $moduleVersion"
}
if ((diagramma --version) -ne $moduleVersion -or $LASTEXITCODE -ne 0) {
    throw "This recording requires Diagramma.Cli $moduleVersion."
}
