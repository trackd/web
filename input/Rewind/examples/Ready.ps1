<#
.SYNOPSIS
Waits for the playbook to acknowledge a ready terminal.
.EXAMPLE
Run with the Gate.json native playbook.
#>
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
[Console]::WriteLine('Atlas is ready')
Send-PlaybookSignal -Name ready
$null = [Console]::ReadLine()
[Console]::WriteLine('Enter received')
