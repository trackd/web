[CmdletBinding()]
param()

[Console]::WriteLine("`e[38;2;88;213;230m" + '$layout | Export-TuiDefinition -Path ./approval.tui.psd1
            $companionHash = (Get-FileHash ./approval.tui.ps1).Hash
            $layout | Export-TuiDefinition -Path ./approval.tui.json -Script:$false
            $layout | Export-TuiDefinition -Path ./linked.ps1 -LinkedLayout
            $layout | Export-TuiDefinition -Path ./approval.tui.psd1 -Force -WhatIf
            $saved = $layout | Export-TuiDefinition -Path ./approval.tui.psd1 -Force -PassThru
            if ((Get-FileHash ./approval.tui.ps1).Hash -ne $companionHash) { throw ''Layout update changed the companion script.'' }
            Get-ChildItem -Filter ''*.tui.psd1'' -File | Import-TuiDefinition | Select-Object Title,Version
            $generated = ./linked.ps1 -DefinitionOnly
            if ($generated.Title -ne ''Approval workflow'') { throw ''Generated script did not load its linked layout.'' }
            $imported = Import-TuiDefinition -Path ./approval.tui.json
            $copy = $imported | New-TuiDefinition
            $copy.Title = ''Independent copy''
            if ($imported.Title -eq $copy.Title) { throw ''Cloning mutated the original definition.'' }
            [pscustomobject]@{ Original = $imported.Title; Copy = $copy.Title; CompanionPreserved = $true }' + "`e[0m")
