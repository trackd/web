$ErrorActionPreference = 'Stop'
$escape = [char]27
foreach ($name in @('processes','services','network','gpu','disks','users','dashboard')) {
    [Console]::Write("$escape[2J$escape[H")
    [Console]::Write([IO.File]::ReadAllText((Join-Path $PSScriptRoot "seeded-frames/$name.ansi")))
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot '.signals/SEEDED_READY'), '')
    Start-Sleep -Seconds 2
}
[IO.File]::WriteAllText((Join-Path $PSScriptRoot '.signals/EXAMPLE_COMPLETE'), '')
Start-Sleep -Seconds 1
