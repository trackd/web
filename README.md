# x64.se

Astro source for [x64.se](https://x64.se), published from `trackd/web`.
The site contains nine PowerShell Gallery modules, 82 command references and
one primary recording per command. Each example publishes one compressed recording:
`.cast.zst` for ordinary output, or `.rewind.zst` for prepared graphics/status.
The module's `rewind-docs.json` contains docs metadata and hashes. Full captures
and intermediate files stay in CI review evidence, rather than the published site.
Captured example inputs are stored once per exact version in
each module package under `examples/_shared/`. Example references preserve their
original input paths; CI reconstructs those paths only in temporary workspaces.

## Build

Use Node 24.22.3 and PowerShell 7 with `-NoProfile`.

```powershell
npm ci --no-audit --no-fund
npm audit --audit-level=moderate
npm test
npm run build
pwsh.exe -NoProfile -File ./tools/Test-Site.ps1 -Path ./dist
pwsh.exe -NoProfile -File ./tools/Test-AllPages.ps1 -Path ./dist
pwsh.exe -NoProfile -File ./tools/Test-Release.ps1 -Path ./dist
npm run dev -- --host 127.0.0.1
```

A site build reads saved packages; it never runs the recorded commands.
`site.json` supplies the public URL and module catalog. Blog posts are in
`content/posts/`; draft posts are excluded from public pages and the RSS feed.

Edit site copy in the page templates, `site.json`, `content/posts/`, and
`examples/<module>/<command>.example.json`. Current documentation pages read
example descriptions from those authored files. They do not require new recordings
for wording changes. Archived packages keep their captured descriptions.

Release notes, module release lists and the blog are rendered during the build.
Visitors read the published HTML without making GitHub API calls. Builds use the
runner's read token and the HTML parser already supplied by Astro. No extra npm
packages or GitHub credentials are shipped to browsers.

CI checks for release-note changes every 30 minutes. It compares release content
with `/release-cache.json` and skips the build if nothing changed. Release-note
notifications publish immediately. If GitHub or a build fails, the last successful
deployment stays available. `/blog/feed.xml` uses the same published data.

Release entries link to `/<module>/releases/<tag>/`. The older
`releases/read/?tag=...` reader uses this site's saved JSON, never GitHub's API.
RSS GUIDs retain the GitHub release URL to avoid duplicate feed entries.

For event-driven updates, configure `DOCS_UPDATE_TOKEN` in each monitored source
repository: a fine-grained token scoped only to `trackd/web`, with Contents write.
Then copy `tools/templates/notify-release-notes.yml` into its `.github/workflows/`.
The reusable notifier handles publication (including prereleases), edits, deletion
and unpublishing. It sends `release-notes`, which refreshes the site without
re-recording examples. The existing Gallery `module-release` notification remains
separate. Repositories must include the listener in their release refs; releases
created with `GITHUB_TOKEN` should call the notifier from their publishing workflow
because GitHub suppresses follow-up release events. Polling covers missed events.

## Refresh recordings

The code is split by responsibility:

| Location | Purpose |
| --- | --- |
| `src/`, `assets/` | Astro pages, site styles and browser interactions |
| `examples/` | Authored recording commands, fixtures and descriptions |
| `documentation/` | Generated help, captured source and compressed recordings |
| `tools/Initialize-RecordingInput.ps1` | Restore locked runtime, modules and fixtures |
| `tools/Invoke-RecordingRefresh.ps1` | Run capture and replace a selected module package |
| `tools/Invoke-SiteDocumentation.ps1` | Connect restored inputs to Rewind's docs commands |
| `tools/Save-RecordingArtifact.ps1` | Validate and commit CI results, removing obsolete outputs |
| `examples/presentation/` | One shared recording profile, palette and PowerShell preference script |
| `.github/workflows/` | Recording dispatch, capture, deployment and release notifications |

Recording, compression and package generation belong to Rewind. Its player assets
are restored from the release lock; this repo contains no player implementation.
`tools/save-docs-version.mjs <module-slug>` archives the current package before
replacing a documentation version. `tests/` and the `Test-*.ps1` tools validate
content, recording workflows and the built site.

Run **Record module** on main. Select a module and leave `command` empty to
refresh its whole package, or enter an exported command such as
`Show-SystemMonitor` to replace just its recording. The other recordings keep
their original media and captured source; they are not rerun or relabeled.

```powershell
gh workflow run record-module.yml --repo trackd/web --ref main -f module=Fullscreen -f command=Show-SystemMonitor
```

**Refresh documentation recordings** is the dispatcher: selecting `all` starts
nine independent module runs. Changes limited to `examples/<module>/` refresh
that module; shared recording inputs, including `examples/presentation/`, refresh
all modules.
Publication follows successful persistence through the explicit
`documentation-recorded` repository event. This supports automated recording
runs with the existing `GITHUB_TOKEN`; staging branches do not publish.

A release workflow
can send a `module-release` repository event with an exact published version,
for example `{"module":"Fullscreen","version":"0.5.0"}`. The site downloads
that Gallery package, validates its identity and locks its hash before recording.
See [the source-repo notification template](tools/templates/notify-documentation.yml).
Call it after Gallery publication, or put its notification step at the end of
the existing release job. Cross-repository dispatch needs a token scoped to
`trackd/web`; the source repository's ordinary `GITHUB_TOKEN` cannot do this.
For automatic release updates, add a job after the source Gallery publish job:

```yaml
documentation:
  needs: publish
  uses: trackd/web/.github/workflows/notify-module-release.yml@main
  with:
    module: TextMate
    version: ${{ needs.publish.outputs.version }}
  secrets:
    docs_update_token: ${{ secrets.DOCS_UPDATE_TOKEN }}
```

Use the source workflow's actual publish job and version output. Pin the reusable
workflow to a reviewed commit if release reproducibility requires it.

TerminalSessions runs on Windows; the other eight modules run on Ubuntu. Each
module run restores its SHA-256 locked package and
required fixtures, records and validates its selected examples, builds the site,
and uploads review evidence. A separate job commits that module's validated
package. Independent module commits can advance main without overwriting each
other. Changes to source inputs or the same module require a fresh run.
Recording jobs have read-only credentials; only persistence can write.

Inputs are in `recording-inputs.lock.json`. Runtime and Gallery packages are
installed on the runner, not checked in. `tools/recording/Rewind.zip` is a
reviewed, hash-pinned temporary recorder until its Gallery release: it holds the
`Rewind` recorder and the `Rewind.Docs` documentation module side by side.
A single-command refresh seeds its cache from the committed package with
`Import-RewindDocumentation`, so every other example keeps its published media. The pinned
PowerShell preview is needed by the published DnsResolver module.
TerminalSessions capture is Windows-only. ISpy preparation freezes its published
manifest's existing Core branch; its binaries are unchanged.

For recordings outside this website, Rewind.Docs needs only a module and a new output
directory. A folder of numbered playbooks is optional:

```powershell
Invoke-RewindDocumentation -Module MyModule -Destination ./build
# Replace individual help examples when needed:
Invoke-RewindDocumentation -Module MyModule -ExamplePath ./examples -Destination ./review
```

Rewind handles help discovery, fixtures, readiness, recording and package export.
Website registration, release tracking and publishing stay in this repository.
The convention-based site path calls this same public command directly. Curated
showcases use Rewind catalogs and playbooks with explicit fixture scripts. Neither
path generates a demo harness or injects code into authored examples. A showcase
folder can be recorded outside the website with `Export-RewindModuleHelp` and
`Invoke-RewindDocumentation -ManifestPath`, then packaged with
`Export-RewindDocumentation`. Catalog IDs and cast names preserve existing links.

New modules need a `site.json` registration (including package, documentation
identity/path and presentation metadata) and one lock command:

```powershell
./tools/Update-RecordingModule.ps1 -Module MyModule -Version 1.0.0
```

No command inventory or recording workflow menu needs editing. Optional
registration fields are `dependencies` (named artifacts such as another module),
`platforms` and `modulePath` when the package layout is not
`<identity>/<package>.psd1`. If there is no curated
`examples/<identity>/rewind.docs.json`, Rewind.Docs discovers the restored module's
help examples. Review those commands before the first recording: help can use
credentials, mutate state or require input. Discovery does not make them safe.
Drop in `examples/<identity>/Get-Thing.1.json` to replace example 1, or use a new
number to add an example. Setup/teardown scripts are relative to that JSON;
the commands being demonstrated stay visible in its steps:

```json
{
  "session": "Interactive",
  "setupScriptPath": "prepare.ps1",
  "steps": [{ "command": "Get-Thing -Name $fixtureName", "holdMilliseconds": 1500 }]
}
```

Curated catalogs list one primary example per command. Commands without examples retain help
without an invented recording; `discovery.json` reports preparation outcomes.
Interactive examples use Rewind's profileless host and PSReadLine; fixture hooks
stay separate from the visible commands. Rewind selects the player and prepares
compressed bundles from captured graphics/status features. The site validates
package integrity and completeness before copying them into documentation.
Capture failures fail the build and retain evidence; examples are never retried
automatically. Keep useful native PowerShell objects and their default
views in examples. Use full TUI layouts and deliberate viewing pauses. Live
metrics should use elapsed time and a readable sampling interval. Presentation
clips preserve elapsed time while excluding setup and cleanup.

The Azure DevOps example remains a labeled seeded UI preview; live recording
is deferred. Disconnect-TerminalSession and Send-TerminalMessage are guarded
examples; Remove-TerminalSession uses WhatIf.

## Player and dependencies

Astro and Sharp are the only direct npm dependencies, both build-time only.
Sharp generates PNG sharing posters. Search, themes, navigation and help
rendering use local code. Dependabot checks npm and Actions weekly; CI checks
vulnerabilities before deployment. Keep the css-what security override until
Astro/SVGO accept a patched version themselves.

`player-assets.lock.json` pins the upstream asciinema release and the compiled
Rewind addon by version, URL and SHA-256. Astro runs
`tools/Restore-PlayerAssets.ps1` before building or starting the dev server.
Downloads stay in ignored `.local/player/`; CI restores them from scratch.
The deployed site gets the original upstream player and one minified addon JS
file and CSS file. The addon includes its decoder, font and cache support.
Public asset URLs stay fixed, and the loader revalidates addon and recording
files. No player source or generated player assets are checked into this repo.

Make addon changes and run its tests in Rewind. Publish a new addon version,
then update the addon URL, archive SHA-256 and manifest SHA-256 in the lock file.
`npm run build` verifies downloads and stages the selected version. Re-running
a recording does not require rebuilding the addon.

While Rewind is private, compiled packages are also distributed as
`rewind-addon-v<version>` release assets in this public repo. This gives CI
read access without a cross-repository token. The ZIP is a release attachment,
not a committed file. Its checksum matches the package built in Rewind.

Direct embeds and command pages share the cache startup. Preview player URLs stay
on the preview origin. The terminal font prefers installed full/PostScript names;
the fallback font is embedded in the compiled stylesheet.

## Publish

Successful **Record module** runs on main save validated packages and trigger
**Documentation** to publish automatically. Runs on staging branches upload
review artifacts and do not persist or deploy. **Documentation** also supports
manual `publish: true` on main. See
[RELEASE.md](RELEASE.md) for deployment and rollback.
