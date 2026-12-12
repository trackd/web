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
$subset = $records | Out-Chart -XProperty Name -YProperty CpuPercent -PassThru -Title 'Choose original worker objects' -ChartRenderer Sixel
if (@($subset).Count -ne 30) { throw 'Expected the First 30 filter to return 30 objects.' }
foreach ($item in $subset) {
    if (-not [object]::ReferenceEquals($item, $records[[int]$item.Name.Substring(7) - 1])) {
        throw 'Chart did not return the original object instance.'
    }
}
$subset | Select-Object -First 5 Name,CpuPercent,MemoryMB
Start-Sleep -Seconds 1
