# x64.se

Astro source for https://github.com/trackd/web, configured for https://x64.se/.
Only the nine selected PowerShell Gallery modules are listed. The checked-in
portable documentation contains 82 cmdlets and 82 primary recordings.

## Build and preview

Use Node 24.22.3 and PowerShell 7 with `-NoProfile`:

```powershell
npm ci --no-audit --no-fund
npm test
npm run build
pwsh.exe -NoProfile -File ./tools/Test-Site.ps1 -Path ./dist
pwsh.exe -NoProfile -File ./tools/Test-AllPages.ps1 -Path ./dist
pwsh.exe -NoProfile -File ./tools/Test-Release.ps1 -Path ./dist
pwsh.exe -NoProfile -File ./tests/Test-RecordingInput.ps1
pwsh.exe -NoProfile -File ./tests/Test-CaptureRetry.ps1
pwsh.exe -NoProfile -File ./tests/Test-RecordingPersistence.ps1
npm run dev -- --host 127.0.0.1
```

The site URL and root base path live in `site.json`. `DOCS_SITE_URL` and
`DOCS_BASE_PATH` can override them for temporary previews. Astro consumes
hash-indexed packages under `documentation/`; building the site never executes
PowerShell examples. All frontend dependencies use `package-lock.json`.

## Frontend dependencies

The only direct npm dependencies are Astro (static site generation) and Sharp
(PNG sharing posters), both pinned as build-time dependencies. Sharp is also
used by Astro; declaring our own import explicitly does not add another copy.
There are no framework integrations, component libraries, search libraries or
Markdown plugins. Search, themes, navigation and help rendering use local code.

The browser player is the checked-in asciinema-player release with a local
Rewind addon. The addon vendors fzstd for Zstandard recording bundles. Versions,
licenses and hashes are retained beside those assets; they are not npm build
dependencies. Player assets load only on recording pages, and the Rewind addon
loads only for recordings that need it.

Dependabot checks npm and pinned GitHub Actions weekly, grouping compatible npm
updates and action updates. Major npm updates remain separate for review.
CI restores the lockfile and runs `npm audit --audit-level=moderate`, content
tests, a complete Astro build and page/resource checks before deployment.
Keep the patched css-what override until Astro/SVGO accept a fixed version
without it. Prefer local code for small site features; retain established
parsers, image codecs and decompression implementations rather than rewriting
them just to reduce the package count.

## Generate documentation and recordings

Run **Refresh documentation recordings** in this repository. Leave the optional
bundle fields empty to restore inputs from `recording-inputs.lock.json`. Select
one configured module or `all`. The Windows job downloads exact Gallery package
versions and PowerShell 7.7.0-rc.1 with SHA-256 verification, verifies the frozen
Rewind artifact, builds the API fixtures, and fetches the pinned public Git
snapshot. The preview runtime is required by the published DnsResolver module.
.NET SDK 10.0.405 is pinned in the workflow.

TerminalSessions is Windows-only. Its module plan and site metadata declare
that restriction, and the recording controller rejects unsupported platforms.
The Ubuntu site job builds static output from saved recordings; it does not
import or execute TerminalSessions.

ISpy's published manifest chooses its binary with a PSEdition expression.
Preparation freezes that existing Core branch to `net10.0/ISpy.dll` so Rewind can
read it as manifest data. All module binaries remain unchanged; `restoration.json`
records the original and normalized manifest digests. An unexpected expression
fails preparation and requires review.

The same preparation and capture can be run locally on Windows:

```powershell
pwsh.exe -NoProfile -File ./tools/Initialize-RecordingInput.ps1 -Destination ./.local/inputs
pwsh.exe -NoProfile -File ./tools/Invoke-RecordingRefresh.ps1 -BundleRoot ./.local/inputs -Destination ./.local/refresh
```

Add `-Module ISpy` to the second command to refresh a single module. Use new
output directories for subsequent runs. `-RecordingPath` supplies a reusable
recording cache. The existing bundle creation tool remains available for
explicit artifact overrides; supplied bundle URLs require a full ZIP digest.

`recording-plan.json` composes nine independent `examples/<module>/plan.json`
files. Every command has its own `<Command>.json` playbook and
`<Command>.example.json` explanation describing the use case and what to notice.
Only reviewed playbooks execute; help examples are never executed automatically.
Each package retains captured source, provenance, presentation clips and raw
captures. Refresh validates all packages before applying them to the site.
Transient filesystem failures are retried up to three times using validated
cached recordings; command and validation failures still stop the job.

The workflow runs when recording inputs/playbooks change on main, or through
manual/repository dispatch. It uploads the generated site and review evidence.
After all checks pass, a separate persistence job commits the indexed
`documentation/` artifacts and `site.json` back to main. This retains generated
help, casts, enhanced bundles, source snapshots and provenance in the repository.
Capture jobs have read-only credentials; only the persistence job can write.
It skips unchanged output and rejects a refresh if main has advanced rather
than overwriting newer source. Runtime/module downloads and `dist/` are not
committed. Non-main runs retain downloadable artifacts without writing to main.
Generated package bytes are preserved by `.gitattributes`, keeping hash checks
valid across Windows recording and Linux site-build checkouts.
An explicit manual main-branch run with `publish: true` deploys only after the
recordings have been saved successfully. Repository dispatch events are
`module-release` and `recording-inputs-ready`.
A module-release refresh uses the checked-in lock: update and review the package
version, digest, Gallery publication evidence and plans in a PR first.

The recorder is temporarily checked in at `tools/recording/Rewind.zip`, with
its digest and upstream location recorded in the lock. It includes its runtime
dependencies and their licenses; no private checkout is needed. Replace it and
the lock digest together after validating a recorder release. Once Rewind is
published, replace this temporary restore source with a pinned published
package and remove the checked-in ZIP. It is not claimed
to be reproducibly built from an upstream commit. Gallery modules and runtime
versions are deliberately not resolved to latest during CI.

## Example data and limits

Git and GitHub demos use `PowerShell/PowerShell` read-only. Git snapshots contain
fifty commits at the revision in `examples/Fullscreen/PowerShell.repository.json`;
cleanup checks that tracked files remain unchanged. GitHub API calls use the
runner's read-only `GH_TOKEN`; no comments, reviews or remote changes are sent.
SFTP examples use an isolated loopback test server and disposable data. API
comparison examples use the checked-in before/after C# fixture source.

Live Azure DevOps recording is deferred and its seeded preview is labeled. The broken seeded SystemMonitor preview has been removed. The primary SystemMonitor tours five live tabs with full navigation. Disconnect-TerminalSession and
Send-TerminalMessage use explicitly guarded examples without executing those
operations; Remove-TerminalSession uses WhatIf.

## Content and versions

Blog posts live in `content/posts/`; draft posts are excluded from public pages
and the RSS feed at `/blog/feed.xml`. Modules have command references, release
notes, version links and comparisons. Package indices and all resource hashes
are verified before rendering. Module publication evidence is in
`content/gallery-packages.json`. Update it alongside the input lock when adding
or upgrading a published module. PSTvnu, PSFuzzyMatcher, PSHelpspot and Codepoint
are excluded.

To retain older help before replacing a current package:

```powershell
node tools/save-docs-version.mjs TextMate
```

Archived packages live in `documentation-versions/` and are registered in
`site.json`. Existing snapshots of the same version cannot be overwritten with
different content. Permanent version links retain their matching recordings.

## Release

See [RELEASE.md](RELEASE.md) for the Pages, domain and deployment steps.
The **Documentation** workflow validates pushes and PRs. Deployment is an
explicit manual run on main with `publish: true` and the `github-pages`
environment. No DNS credentials are needed in recording jobs.

## Recording review

There is one primary recording per cmdlet. Extended Fullscreen tours retain full navigation and visit multiple views. Authored display commands preserve native PowerShell objects and registered formatting; they do not project output with Select-Object or serialize it to JSON. StatusLine uses explicit RGB block colors and preview configurations. Parameter types are exported from live command metadata and verified against that metadata before capture.

Test-AllPages checks every generated route, local resource and fragment, including versioned references, sharing pages and embeds. Both GitHub workflows run it. A structural pass does not replace browser review: inspect playback across each recording's timeline and check graphics at their rendered size after refreshing captures.

Share the normal command URL. Its first curated recording appears before the detailed help and supplies the Open Graph and oEmbed preview. Recording links use anchors on that same page. The player-only `/cmdlets/<command>/embed/` endpoint is for embedding; there are no separate example sharing pages. To change the preview, choose the strongest recording as `primary` in the module's documentation catalog.

Page titles and navigation headings have no permalink controls. Documentation, help comparisons and blog articles enable section permalinks; the controls appear on hover or keyboard focus (and remain visible on touch devices). Existing section IDs are retained for navigation and shared fragment URLs.

The original Sixel diagram and 21-frame animation can be regenerated on Windows with `pwsh.exe -NoProfile -File ./examples/Sixel/New-DocumentationImage.ps1`.

