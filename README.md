# x64.se

Astro source for [x64.se](https://x64.se), showcasing PowerShell modules with
Rewind recordings. The website and player stay separate from the PowerShell modules.

## Layout

```text
input/
  defaults.json                 Shared recording preferences
  runtime.lock.json             Pinned PowerShell and recorder
  shared-presentation/          One shared palette and setup script
  Sixel/
    module.json                 Module identity, site copy and dependencies
    module.lock.json            Exact module and dependency packages
    examples/                   Playbooks, descriptions and fixture files
output/
  modules/Sixel/0.7.1/           Generated, portable documentation package
  site/                         Built website; ignored by Git
src/                            Shared Astro templates and components
content/posts/                  Notes
.cache/                         Ignored local recording runs
```

Each module owns its input directory and all its output versions. There is no
second module registration in `site.json`: that file contains site settings only.
The shared runtime lock pins a stable PowerShell release and archive hashes for
reproducible captures. Recordings use `.cast.zst` for ordinary terminal output and `.rewind.zst` for
Rewind graphics and status-line playback.

## Record examples

Use PowerShell 7 with `-NoProfile`:

```powershell
./tools/Record-Module.ps1 -Module Sixel
./tools/Record-Module.ps1 -Module fullscreen -CommandName Out-Chart
./tools/Record-Module.ps1 -Module TextMate -Version 0.4.1
```

Rewind.Docs extracts module help, compiles playbooks, records and validates the
examples, and exports a portable package. The controller restores only the selected
module's sources and explicitly locked dependencies. A command refresh restores
its cache from the existing package and preserves every unselected recording.
The run directory is printed and retained for review; nothing is pushed or published.
Generated module output is ignored locally. Only the GitHub Actions persistence
job commits it, using explicit force-staging after validation. Source pull requests
must not include generated module packages, including edits to tracked recordings.

Each curated example is one `examples/<command>.json` playbook. Its `documentation`
object owns the title, use case, observations and capture overrides. Module and
command names are inferred from the registration and filename; explicit overrides
remain available. Commands and interactions stay visible; setup/teardown scripts
prepare reusable fixtures. No separate catalog or description JSON is required.
Without curated examples, Rewind discovers module help and optional
`examples/Get-Thing.1.json` replacements.

Each version's output contains one normalized index, compressed recordings and
any binary fixtures. Help and captured source text are stored once in that index.
Pages use small playback manifests; starting a recording does not fetch the index.
Capture diagnostics stay in local runs or an explicitly requested external debug
directory. They are never published as player assets.

Recording playback is independent of this documentation workflow. The addon can
load a direct `.cast`, `.cast.zst`, `.rewind` or `.rewind.zst` URL without any docs
package. This site derives optional flat `{cast, sha256}` manifests at build time
for delivery integrity. Neither the browser player nor ordinary recording needs
module help, example catalogs or the documentation exporter.

Add a module by creating `input/<identity>/module.json`:

```json
{
  "slug": "Example",
  "name": "Example",
  "package": "Example",
  "repository": "https://github.com/owner/Example",
  "description": "What the module does."
}
```

Then run `./tools/Record-Module.ps1 -Module Example -Version 1.2.0`. This creates
its package lock and first output. `documentationId` is optional when the input
directory differs from the public slug. Use the published module's exact case:
`fullscreen` uses lowercase input/output identities and `/fullscreen` URLs.
`platforms: ["Windows"]` selects a Windows CI runner. Fixture
modules and repository snapshots belong to that module's declared dependencies.
Dependency package locks remain local to the consuming module, so another module's
release cannot silently change its recording environment.

## Versions

Packages live directly in `output/modules/<identity>/<version>/`. Adding a release
retains older directories automatically; there is no separate archive command or
archive list to maintain. Refreshing the current release replaces only that version.
Archived versions cannot be overwritten by the refresh/persistence controllers.

The site discovers and numerically orders the versions. `/<slug>/` shows the latest;
`/<slug>/versions/<version>/` shows that version's help and recordings. Existing
command, embed and `/documentation/<slug>/...` media URLs are preserved.

Generated packages retain captured source and deduplicated fixture snapshots so
they can be restored independently for partial refreshes. Those snapshots are
historical output, not another place to edit examples. Raw captures, intermediate
files, downloaded runtimes and execution evidence remain outside the published package.
The JSON files contain the package index, one help record per command and captured
playbooks/example descriptions. Captured `.ps1` files are versioned fixture/setup
sources used by the source display and recording-cache restoration; the browser
does not execute them. Edit `input/`, not these historical snapshots. They are
included in integrity checks and must not be deleted independently of the index.
The Azure DevOps example is explicitly a saved-screen preview; the other fullscreen
showcases execute their cmdlets.

## Build and test

Use Node 24.22.3 and PowerShell 7. A site build reads saved packages and never runs
the showcased commands.

```powershell
npm ci --no-audit --no-fund
npm test
./tests/Test-PageLinks.ps1
npm run build
./tools/Test-Site.ps1 -Path ./output/site
./tools/Test-AllPages.ps1 -Path ./output/site
./tools/Test-Release.ps1 -Path ./output/site
npm run dev -- --host 127.0.0.1
```

`tests/Test-ModuleIsolation.ps1` checks module-scoped restoration without downloads.
The workflow tests also exercise real local Git persistence, release version retention,
fixture setup, help defaults, readiness and partial refreshes. Recording jobs retain
review artifacts, and the separate persistence job can write only validated module
outputs and their release locks. Conflicting source edits require a fresh run.

## Automation

**Record module** refreshes a module or one command. Input changes dispatch independent
module runs; shared presentation/default inputs refresh all modules. Editorial-only
JSON changes, generated packages, recorder pins, player assets and harness updates
reuse the existing recordings. Use the manual **Refresh documentation recordings**
workflow to deliberately re-record after a recorder or harness change. Successful persistence sends
`documentation-recorded`, which publishes the site. Staging branches do not publish.

For a newly published Gallery version, run **Record module** on `main` with the
module name and exact version, leaving the command filter empty. For example:

```powershell
gh workflow run record-module.yml --repo trackd/web --ref main -f module=TerminalSessions -f version=0.3.0
```

The run updates the package lock, generates help and recordings under the new
version, commits the validated output and publishes the site. Previous versions
remain available. The site discovers the new output automatically; there is no
separate version index to edit. Merge example changes before starting this run.

A source release can notify the site after its Gallery publication:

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

Use the source workflow's actual publish job and version output. Cross-repository
notifications require a token scoped to `trackd/web` with Contents write. Templates
are in `tools/templates/`. Recording uses read-only credentials; persistence writes
only after validation. The reviewed recorder ZIP contains runtime modules and licenses,
not private Rewind source.

**Refresh release notes** also checks registered GitHub repositories for missing
stable release recordings going back to each module's first documented version.
Once the exact package is available in PowerShell
Gallery, trackd/web queues **Record module** with the existing playbooks. Missing
packages are checked again on the next run. This requires no secrets in the
module repositories. Use **Run workflow** to check manually.

Release notes refresh separately from the documentation build. **Refresh release
notes** checks GitHub hourly. When notes change, it restores the deployed
site and updates release pages, module lists, Notes, feeds and the sitemap. It does
not build Astro, the designer, or recordings. Unchanged notes skip deployment.
Visitors need no GitHub token. A failed refresh leaves the published site in place.

The deployed site carries its release templates and module list, so a refresh uses
the same documentation version. Pages artifacts are retained for 90 days; an exact
Actions cache is reused between runs. Publish a full site once after changing the
refresh format or adding a module. Use the workflow's **force** option to exercise
the release-only deployment path without editing a release.

Optional notifications without a stored token are prepared in
`tools/templates/notify-web-release-notes-oidc.yml`. They use the shared notifier
and the Octo STS GitHub App. This is inactive until the App is installed on
`trackd/web` and `tools/templates/release-notes.sts.yaml` is copied to
`.github/chainguard/release-notes.sts.yaml`. The policy accepts release events from
only the nine monitored repository IDs through the shared notifier. The App asks
for broader installation permissions; the policy issues short-lived Actions-write
tokens. GitHub cannot restrict that permission to one workflow. The notifier keeps
the token internal and dispatches only **Refresh release notes**. Scheduled refresh
works without the App, source workflow changes, or extra secrets.

### Preview the fullscreen browser designer

Pull request builds include the designer in the `documentation-preview` artifact.
Extract the artifact and serve its root directory over localhost.

```powershell
npx --yes http-server@14.1.1 . -p 4321
```

Open `http://localhost:4321/fullscreen/designer/`. The designer is also
included in published builds at `https://x64.se/fullscreen/designer/`.

The preview draws fullscreen's terminal cells in the browser. Enable **Interact**
and click the preview to use its controls. Press Escape to return to layout
selection. Filesystem, monitoring, and PowerShell callbacks run when you launch
the copied script locally.

Use **Import layout** to open a JSON or literal PSD1 layout, or a
fullscreen-generated PS1. Select both files when a script uses a linked
layout. The browser reads the layout without executing or changing the
script. Dynamic layouts can be exported to JSON from fullscreen locally.

From a fullscreen checkout, publish the standalone WebAssembly app with
.NET 10 or later.

```powershell
dotnet publish src/fullscreen.Designer.Web -c Release
```

In this checkout, set the path to its published assets before starting Astro.

```powershell
$env:FULLSCREEN_DESIGNER_DIST = (Resolve-Path ../fullscreen/src/fullscreen.Designer.Web/bin/Release/net10.0/publish/wwwroot).Path
npm run dev
```

Open /fullscreen/designer/ on the local site. The same environment variable
includes the designer in a static build. Select Layout JSON to copy the layout
for Show-TuiDesigner, or use Copy PowerShell to take the generated script.
