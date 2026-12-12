[CmdletBinding()]
param()

if (@($subset).Count -ne 30) {
    throw 'Expected the First 30 filter to return 30 objects.'
}
foreach ($item in $subset) {
    if (-not [object]::ReferenceEquals($item, $records[[int]$item.Name.Substring(7) - 1])) {
        throw 'Chart did not return the original object instance.'
    }
}
$subset | Select-Object -First 5 Name, CpuPercent, MemoryMB
