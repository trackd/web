<#
.SYNOPSIS
Defines a fictional two-server Remote Desktop farm as real TerminalSessions objects.
.DESCRIPTION
Dot-source after importing TerminalSessions. The objects are built with hashtable casts
against the module's public types, so the module's own format views render them exactly
as they render live results. RDS01, RDS02, CONTOSO and every user, client and address
are fictional; nothing here calls a WTS API or contacts a server.
.OUTPUTS
Sets $farm, $farmClients, $farmInfo and $farmMessages in the caller's scope.
#>
$sampleLogon = [datetime]'2026-12-14T07:30:00'

$farm = @(
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS01'; SessionId = 2; SessionName = 'RDP-Tcp#12'; State = 'Active'; DomainName = 'CONTOSO'; UserName = 'alice'; ClientName = 'CL-ALICE'; IdleTime = [timespan]::FromSeconds(4.2); LogonTime = $sampleLogon.AddHours(24.5) }
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS01'; SessionId = 3; SessionName = 'RDP-Tcp#15'; State = 'Active'; DomainName = 'CONTOSO'; UserName = 'bob'; ClientName = 'CL-BOB'; IdleTime = [timespan]'00:07:12'; LogonTime = $sampleLogon.AddHours(25) }
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS01'; SessionId = 4; SessionName = ''; State = 'Disconnected'; DomainName = 'CONTOSO'; UserName = 'carol'; IdleTime = [timespan]'1.18:12:40'; LogonTime = $sampleLogon.AddDays(-2) }
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS01'; SessionId = 5; SessionName = 'RDP-Tcp#21'; State = 'Active'; DomainName = 'CONTOSO'; UserName = 'dave'; ClientName = 'CL-DAVE'; IdleTime = [timespan]'16:49:05'; LogonTime = $sampleLogon }
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS01'; SessionId = 6; SessionName = ''; State = 'Disconnected'; DomainName = 'CONTOSO'; UserName = 'erin'; IdleTime = [timespan]'3.04:31:00'; LogonTime = $sampleLogon.AddDays(-4) }
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS01'; SessionId = 7; SessionName = 'RDP-Tcp#33'; State = 'Idle'; DomainName = 'CONTOSO'; UserName = 'frank'; ClientName = 'CL-FRANK'; IdleTime = [timespan]'00:42:18'; LogonTime = $sampleLogon.AddHours(26) }
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS02'; SessionId = 2; SessionName = 'RDP-Tcp#4'; State = 'Active'; DomainName = 'CONTOSO'; UserName = 'grace'; ClientName = 'CL-GRACE'; IdleTime = [timespan]::FromSeconds(12.8); LogonTime = $sampleLogon.AddHours(25.25) }
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS02'; SessionId = 3; SessionName = ''; State = 'Disconnected'; DomainName = 'CONTOSO'; UserName = 'heidi'; IdleTime = [timespan]'02:05:51'; LogonTime = $sampleLogon.AddHours(22) }
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS02'; SessionId = 5; SessionName = 'RDP-Tcp#9'; State = 'Active'; DomainName = 'CONTOSO'; UserName = 'ivan'; ClientName = 'CL-IVAN'; IdleTime = [timespan]'01:12:30'; LogonTime = $sampleLogon.AddHours(23.75) }
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS02'; SessionId = 6; SessionName = ''; State = 'Disconnected'; DomainName = 'CONTOSO'; UserName = 'judy'; IdleTime = [timespan]'6.02:14:09'; LogonTime = $sampleLogon.AddDays(-7) }
    [TerminalSessions.SessionInfoExtra]@{ ComputerName = 'RDS02'; SessionId = 7; SessionName = 'RDP-Tcp#11'; State = 'Connected'; ClientName = 'CL-KIOSK' }
)

$farmClients = @(
    [TerminalSessions.ClientInfo]@{ ComputerName = 'RDS01'; SessionId = 2; ClientName = 'CL-ALICE'; Domain = 'CONTOSO'; UserName = 'alice'; ClientAddressFamily = 'InterNetwork'; ClientAddress = [ipaddress]'10.20.1.15'; HRes = 1920; VRes = 1080; ColorDepth = 32; ClientBuildNumber = 26100 }
    [TerminalSessions.ClientInfo]@{ ComputerName = 'RDS01'; SessionId = 3; ClientName = 'CL-BOB'; Domain = 'CONTOSO'; UserName = 'bob'; ClientAddressFamily = 'InterNetworkV6'; ClientAddress = [ipaddress]'2001:db8:20::1b'; HRes = 2560; VRes = 1440; ColorDepth = 32; ClientBuildNumber = 26100 }
    [TerminalSessions.ClientInfo]@{ ComputerName = 'RDS01'; SessionId = 5; ClientName = 'CL-DAVE'; Domain = 'CONTOSO'; UserName = 'dave'; ClientAddressFamily = 'InterNetwork'; ClientAddress = [ipaddress]'10.20.1.42'; HRes = 3440; VRes = 1440; ColorDepth = 32; ClientBuildNumber = 22631 }
    [TerminalSessions.ClientInfo]@{ ComputerName = 'RDS02'; SessionId = 2; ClientName = 'CL-GRACE'; Domain = 'CONTOSO'; UserName = 'grace'; ClientAddressFamily = 'InterNetworkV6'; ClientAddress = [ipaddress]'2001:db8:20::2f'; HRes = 1366; VRes = 768; ColorDepth = 24; ClientBuildNumber = 19045 }
    [TerminalSessions.ClientInfo]@{ ComputerName = 'RDS02'; SessionId = 5; ClientName = 'CL-IVAN'; Domain = 'CONTOSO'; UserName = 'ivan'; ClientAddressFamily = 'InterNetwork'; ClientAddress = [ipaddress]'192.168.50.23'; HRes = 1920; VRes = 1200; ColorDepth = 32; ClientBuildNumber = 26100 }
)

$sampleNow = [datetime]'2026-12-16T09:15:00'
$farmInfo = @(
    [TerminalSessions.WTSInfo]@{ ComputerName = 'RDS01'; SessionId = 2; State = 'Active'; WinStationName = 'RDP-Tcp#12'; Domain = 'CONTOSO'; UserName = 'alice'; IncomingBytes = 18734112; OutgoingBytes = 412883040; ConnectTime = $sampleLogon.AddHours(24.5); LastInputTime = $sampleNow.AddSeconds(-4); LogonTime = $sampleLogon.AddHours(24.5); CurrentTime = $sampleNow }
    [TerminalSessions.WTSInfo]@{ ComputerName = 'RDS01'; SessionId = 4; State = 'Disconnected'; WinStationName = ''; Domain = 'CONTOSO'; UserName = 'carol'; IncomingBytes = 2093310; OutgoingBytes = 61092877; ConnectTime = $sampleLogon.AddDays(-2); DisconnectTime = $sampleNow.AddHours(-42.2); LastInputTime = $sampleNow.AddHours(-42.2); LogonTime = $sampleLogon.AddDays(-2); CurrentTime = $sampleNow }
    [TerminalSessions.WTSInfo]@{ ComputerName = 'RDS01'; SessionId = 5; State = 'Active'; WinStationName = 'RDP-Tcp#21'; Domain = 'CONTOSO'; UserName = 'dave'; IncomingBytes = 90411873; OutgoingBytes = 1873009412; ConnectTime = $sampleLogon; LastInputTime = $sampleNow.AddHours(-16.8); LogonTime = $sampleLogon; CurrentTime = $sampleNow }
    [TerminalSessions.WTSInfo]@{ ComputerName = 'RDS02'; SessionId = 5; State = 'Active'; WinStationName = 'RDP-Tcp#9'; Domain = 'CONTOSO'; UserName = 'ivan'; IncomingBytes = 7731904; OutgoingBytes = 203117566; ConnectTime = $sampleLogon.AddHours(23.75); LastInputTime = $sampleNow.AddMinutes(-72); LogonTime = $sampleLogon.AddHours(23.75); CurrentTime = $sampleNow }
)

$farmMessages = @(
    [TerminalSessions.SendMessageResult]@{ ComputerName = 'RDS01'; SessionId = 2; DomainName = 'CONTOSO'; UserName = 'alice'; Success = $true; Response = 'Ok' }
    [TerminalSessions.SendMessageResult]@{ ComputerName = 'RDS01'; SessionId = 3; DomainName = 'CONTOSO'; UserName = 'bob'; Success = $true; Response = 'Timeout' }
    [TerminalSessions.SendMessageResult]@{ ComputerName = 'RDS01'; SessionId = 5; DomainName = 'CONTOSO'; UserName = 'dave'; Success = $true; Response = 'Ok' }
    [TerminalSessions.SendMessageResult]@{ ComputerName = 'RDS02'; SessionId = 2; DomainName = 'CONTOSO'; UserName = 'grace'; Success = $true; Response = 'Timeout' }
    [TerminalSessions.SendMessageResult]@{ ComputerName = 'RDS02'; SessionId = 5; DomainName = 'CONTOSO'; UserName = 'ivan'; Success = $false; Error = ([ComponentModel.Win32Exception]1168).Message; NativeErrorCode = 1168 }
)
