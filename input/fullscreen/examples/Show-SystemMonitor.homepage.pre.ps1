. (Join-Path $PSScriptRoot 'Show-SystemMonitor.pre.ps1')

# Keep the visible invocation on the real alias. These defaults shape only this recording.
$PSDefaultParameterValues['Show-SystemMonitor:View'] = 'Dashboard'
$PSDefaultParameterValues['Show-SystemMonitor:GraphType'] = 'Line'
$PSDefaultParameterValues['Show-SystemMonitor:ChartRenderer'] = 'Sixel'

# Pulse real disk activity with a bounded scratch file that is deleted when closed.
$homepageDiskJob = Start-ThreadJob -ScriptBlock {
    $scratchPath = Join-Path ([IO.Path]::GetTempPath()) "ftop-$([guid]::NewGuid().ToString('N')).tmp"
    $options = [IO.FileOptions]::WriteThrough -bor [IO.FileOptions]::DeleteOnClose
    $stream = [IO.FileStream]::new($scratchPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None, 262144, $options)
    try {
        $buffer = [byte[]]::new(262144)
        [Random]::Shared.NextBytes($buffer)
        for ($pulse = 0; $pulse -lt 240; $pulse++) {
            $stream.Position = 0
            $writes = 2 + [int](5 * (1 + [math]::Sin($pulse / 3.0)))
            for ($block = 0; $block -lt $writes; $block++) {
                $stream.Write($buffer, 0, $buffer.Length)
            }
            Start-Sleep -Milliseconds 500
        }
    }
    finally {
        $stream.Dispose()
    }
}
