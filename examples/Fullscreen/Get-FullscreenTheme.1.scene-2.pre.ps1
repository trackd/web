[CmdletBinding()]
param()

[Console]::WriteLine("`e[38;2;88;213;230m" + '$heading = New-TuiControl TextBlock -Id heading -Text ''Deployment approval''
            $name = New-TuiControl TextBox -Id name -Bind name
            $greeting = New-TuiControl TextBlock -Id greeting -Bind name
            $accept = New-TuiControl Button -Id accept -Text ''Approve''
            $root = New-TuiControl VStack -Id root -Child @($heading,$name,$greeting,$accept)
            $layout = New-TuiDefinition -Title ''Approval workflow'' -Root $root -State @{ name = ''Ada'' }
            $layout.Root.Children | Select-Object Id,Type,Text,Bind' + "`e[0m")
