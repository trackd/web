# The recovery example starts with just the exported picture.
[CmdletBinding()]
param()

. (Join-Path $env:REWIND_EXAMPLE_ROOT 'mission.setup.ps1')
Import-Diagram ./route.mmd | Export-Diagram ./capsule.png
