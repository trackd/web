[CmdletBinding()]
param()

[Console]::WriteLine("`e[38;2;88;213;230m" + '$colors = (Get-FullscreenTheme Monokai).Colors
            $colors.Accent = ''#58d5e6''
            $result = Invoke-Tui -Path ./approval.tui.json -Theme $colors -TickInterval 200 -OnEvent {
                param($tuiEvent,$state)
                if ($tuiEvent.Id -eq ''accept'' -and $tuiEvent.Kind -eq ''Click'') {
                    @{ Close = $true; Value = [pscustomobject]@{ Name = $state.name; Approved = $true } }
                }
            }
            if ($result.Cancelled -or $result.Value.Name -ne ''Alex'' -or -not $result.Value.Approved) { throw ''Approval handler did not return the edited native object.'' }
            $result.Value' + "`e[0m")
