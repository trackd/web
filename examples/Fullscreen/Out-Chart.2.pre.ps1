[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module $env:REWIND_DOCS_MODULE_PATH -ErrorAction Stop
$records = foreach ($index in 1..48) {
    [pscustomobject]@{
        Name = 'worker-{0:00}' -f $index
        CpuPercent = 10 + ($index * 7) % 70
        MemoryMB = 20 + ($index * 11) % 60
    }
}
