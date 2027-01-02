<#
.SYNOPSIS
Runs a synthetic three-stage build with an optional terminal status line.
.EXAMPLE
./Build.ps1 Status
#>
[CmdletBinding()]
param([ValidateSet('Plain', 'Status')][string]$Display = 'Plain')

$PSStyle.OutputRendering = 'Ansi'
foreach ($stage in 'Compile', 'Test', 'Package') {
    if ($Display -eq 'Status') {
        [Console]::Write("`e[2$~`e[1$}`e[2K`e[36m Atlas build  /  $stage`e[0m`e[0$}")
    }
    Write-Output "`e[32mPASS`e[0m  $stage"
    Start-Sleep -Milliseconds 250
}
Write-Output 'Build complete'
