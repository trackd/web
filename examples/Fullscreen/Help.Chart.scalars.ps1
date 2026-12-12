[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$env:TERM = 'xterm-256color'
$env:COLORTERM = 'truecolor'
Import-Module fullscreen -RequiredVersion 0.5.0
$records = foreach ($index in 1..48) {
    [pscustomobject]@{
        Name = 'worker-{0:00}' -f $index
        CpuPercent = 10 + ($index * 7) % 70
        MemoryMB = 20 + ($index * 11) % 60
    }
}
1,4,-2,7,3 | Out-Chart -GraphType Line -Title 'Samples' -ChartRenderer Sixel
Start-Sleep -Seconds 1
