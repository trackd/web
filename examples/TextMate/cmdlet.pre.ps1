. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
$fixtureRoot = Join-Path $env:REWIND_DOCS_WORKSPACE 'highlighting-fixture'
[void][IO.Directory]::CreateDirectory($fixtureRoot)
$grammarPath = Join-Path $fixtureRoot widget.tmLanguage.json
$themePath = Join-Path $fixtureRoot mint-theme.json
@{
    name = 'Widget configuration'
    scopeName = 'source.widget'
    fileTypes = @('widget')
    patterns = @(@{ name = 'keyword.control.widget'; match = '\b(deploy|region)\b' })
} | ConvertTo-Json -Depth 6 | Set-Content $grammarPath
@{
    name = 'Documentation Mint'
    settings = @(
        @{ settings = @{ background = '#101820'; foreground = '#e3eaf3' } }
        @{ scope = 'keyword'; settings = @{ foreground = '#70e1c4' } }
        @{ scope = 'string'; settings = @{ foreground = '#e8c282' } }
    )
} | ConvertTo-Json -Depth 6 | Set-Content $themePath
$source = @'
function Get-Greeting {
    param([string]$Name)
    "Hello, $Name"
}
'@
$markdown = @'
# Atlas release

> A deployment briefing you can read without leaving PowerShell.

| Service | Status |
| --- | --- |
| api | Ready |
| worker | Healthy |

- Review the deployment
- Keep the previous package

## Verify the rollout

```powershell
$health = Invoke-RestMethod https://example.test/health
if ($health.ready) {
    'Ready for traffic'
}
```

**One document:** headings, a table, a quote and highlighted source.
'@
$longMarkdown = '# Deployment checklist' + [Environment]::NewLine + ((1..60 | ForEach-Object { "- Step $_ : verify the fictional service" }) -join [Environment]::NewLine)
