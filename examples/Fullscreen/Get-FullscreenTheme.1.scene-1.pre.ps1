[CmdletBinding()]
param()

[Console]::WriteLine("`e[38;2;88;213;230m" + 'Get-FullscreenTheme -Name Monokai,''Light*'' | Select-Object Name
            Get-TuiControl -Name TextBlock,Button,VStack | Select-Object Name,Description
            (Get-TuiControl FTable).PropertyDetails | Select-Object -First 5 Name,Type,DefaultValue
            Get-TuiControl -Name ''*View'',''*Monitor'' | Select-Object Name' + "`e[0m")
