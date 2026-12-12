. (Join-Path $PSScriptRoot 'use-case.pre.ps1')
$env:REWIND_STATUS_PHASE = Join-Path $env:REWIND_DOCS_WORKSPACE 'status-phase.txt'
[IO.File]::WriteAllText($env:REWIND_STATUS_PHASE, 'Ready')
$phaseBlock = New-StatusLineBlock -Name Release -ScriptBlock {
    'Release: ' + [IO.File]::ReadAllText($env:REWIND_STATUS_PHASE)
} -Foreground '#70e1c4' -Background '#142836' -Bold -IntervalMilliseconds 1000
