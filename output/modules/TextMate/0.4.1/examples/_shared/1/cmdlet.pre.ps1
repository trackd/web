. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$fixtureRoot = Join-Path $env:REWIND_DOCS_WORKSPACE 'atlas-showcase'
[void][IO.Directory]::CreateDirectory($fixtureRoot)

$grammarPath = Join-Path $fixtureRoot orbit.tmLanguage.json
$orbitFile = Join-Path $fixtureRoot relay.orbit
@{
    name = 'Orbit flight plan'
    scopeName = 'source.orbit'
    fileTypes = @('orbit')
    patterns = @(
        @{ name = 'comment.line.number-sign.orbit'; match = '#.*$' }
        @{ name = 'string.quoted.double.orbit'; match = '"[^"]*"' }
        @{ name = 'keyword.control.orbit'; match = '\b(launch|relay|hold|land)\b' }
        @{ name = 'constant.numeric.orbit'; match = '\b\d+\b' }
    )
} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $grammarPath

$flightPlan = @'
# Atlas night flight
launch "Kestrel" at 21
relay "North Ridge" on 12
hold 30 seconds
land "Harbor"
'@
Set-Content -LiteralPath $orbitFile -Value $flightPlan

$mintPath = Join-Path $fixtureRoot mint-theme.json
$emberPath = Join-Path $fixtureRoot ember-theme.json
foreach ($palette in @(
    @{ Name = 'AtlasMint'; Path = $mintPath; Keyword = '#72E6BF'; String = '#FFE08A'; Number = '#BCA7FF' }
    @{ Name = 'AtlasEmber'; Path = $emberPath; Keyword = '#FF897A'; String = '#A8D9FF'; Number = '#F9BD73' }
)) {
    @{
        name = $palette.Name
        settings = @(
            @{ settings = @{ background = '#101820'; foreground = '#E3EAF3' } }
            @{ scope = 'keyword, storage'; settings = @{ foreground = $palette.Keyword } }
            @{ scope = 'string'; settings = @{ foreground = $palette.String } }
            @{ scope = 'constant.numeric, variable'; settings = @{ foreground = $palette.Number } }
        )
    } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $palette.Path
}

$source = @"
function Get-RelayStatus {
    param([string]`$Name, [int]`$LatencyMs)

    [pscustomobject]@{
        Relay   = `$Name
        Status  = if (`$LatencyMs -lt 150) { 'Ready' } else { 'Hold' }
        Latency = `$LatencyMs
    }
}
"@
$scriptFile = Join-Path $fixtureRoot Get-RelayStatus.ps1
Set-Content -LiteralPath $scriptFile -Value $source

$csharpFile = Join-Path $fixtureRoot Relay.cs
@"
public readonly record struct Relay(string Name, int LatencyMs)
{
    public string Status => LatencyMs switch
    {
        < 150 => "Ready",
        < 300 => "Hold",
        _     => "Offline"
    };
}
"@ | Set-Content -LiteralPath $csharpFile

$geometry = @"
public static double RangeKm(double altitudeKm)
{
    const double earthRadiusKm = 6371;
    return Math.Sqrt(altitudeKm * (2 * earthRadiusKm + altitudeKm));
}
"@

$manifest = @"
{
  "mission": "Atlas",
  "relays": ["Harbor", "North Ridge"],
  "latencyBudgetMs": 150,
  "automaticRollback": true
}
"@
$routeFile = Join-Path $fixtureRoot route.yaml
@"
# Keep the backup relay warm
mission: Atlas
routing:
  primary: Harbor
  backup: North Ridge
  retryLimit: 3
  failover: true
"@ | Set-Content -LiteralPath $routeFile

$briefing = @"
# Atlas / 2.8 release brief

> Route traffic to Harbor first. Keep North Ridge warm.

| Relay       | Traffic | Readiness |
| ----------- | ------: | --------- |
| Harbor      |     10% | Ready     |
| North Ridge |      0% | Standby   |

**Go/no-go:** Hold traffic if p95 latency exceeds **150 ms**.
"@
$runbook = @"
## Check relay health

```powershell
`$relay = Get-RelayStatus -Name Harbor -LatencyMs 84
if (`$relay.Status -eq 'Ready') {
    'Open the next traffic gate'
}
```

- [x] Confirm the backup relay is reachable
- [ ] Review the latency gate
"@
$releaseGuide = $briefing + @"

## 01 / Stage the release

Deploy the candidate to Harbor and keep the existing version active.
Route 10% of incoming traffic to the new relay for five minutes.

"@ + $runbook + @"

## 02 / Expand to the backup

Compare error rates for both relays before raising the traffic share.

| Metric        | Target    | Action if exceeded |
| ------------- | --------- | ------------------ |
| p95 latency   | < 150 ms  | Hold rollout       |
| Error rate    | < 0.5%    | Start rollback     |
| Relay timeout | < 2 s     | Route to standby   |

### Traffic gates

| Share | Watch for                  | Decision maker |
| ----: | -------------------------- | -------------- |
|   10% | Latency and error baseline | Relay operator |
|   25% | Saturation on both relays  | Release lead   |
|   50% | Successful route failover  | Incident lead  |
|  100% | Stable requests by region  | Release lead   |

### Before expanding

- Capture a baseline from both relays.
- Keep the candidate and previous versions warm.
- Check that the rollback route still accepts traffic.

## 03 / Rollback checklist

1. Drain traffic from Harbor.
2. Restore the previous route table.
3. Confirm North Ridge can serve the full load.

> Repeat the health check before reopening traffic.

## 04 / Verify rollback

Check both relay dashboards against the pre-release baseline.
Record the final traffic split and update the handover notes.
"@

$relayEvents = @(
    'Harbor|INFO|Candidate relay warmed'
    'Harbor|PASS|Health checks passed'
    'Harbor|INFO|Route table loaded'
    'Harbor|PASS|TLS handshake verified'
    'Harbor|PASS|Synthetic request returned 200'
    'North Ridge|INFO|Standby capacity reserved'
    'Harbor|INFO|Traffic gate opened at 10%'
    'Harbor|INFO|p95 latency 91 ms'
    'Harbor|INFO|p95 latency 104 ms'
    'North Ridge|PASS|Standby heartbeat received'
    'Harbor|INFO|p95 latency 129 ms'
    'Harbor|INFO|p95 latency 143 ms'
    'North Ridge|INFO|Backup route active'
    'Harbor|WARN|p95 latency reached 182 ms'
    'Harbor|WARN|Holding traffic at 10%'
    'North Ridge|PASS|Standby capacity confirmed'
    'Harbor|WARN|p95 latency reached 205 ms'
    'Harbor|INFO|Starting rollback'
    'North Ridge|INFO|Receiving diverted traffic'
    'North Ridge|PASS|Live requests returning 200'
    'Harbor|INFO|Draining candidate connections'
    'Harbor|PASS|Candidate traffic drained'
    'Harbor|INFO|Previous routing table restored'
    'Harbor|PASS|Baseline health checks passed'
    'Harbor|INFO|Reopening traffic gate'
    'North Ridge|PASS|Standby route retained'
    'Harbor|INFO|p95 latency 93 ms after rollback'
    'Harbor|PASS|p95 latency back at 84 ms'
)
$eventColors = @{
    INFO = $PSStyle.Foreground.BrightCyan
    PASS = $PSStyle.Foreground.BrightGreen
    WARN = $PSStyle.Foreground.BrightYellow
}
