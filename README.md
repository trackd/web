# x64.se

Astro source for [x64.se](https://x64.se), showcasing PowerShell modules with
Rewind recordings. The website and player stay separate from the PowerShell modules.

## Workflows

- [Give an agent a module to document](docs/agent-onboarding.md)
- [Add a module](docs/add-module.md)
- [Add a cmdlet](docs/add-cmdlet.md)
- [Add a custom recording](docs/add-custom-recording.md)
- [Bump a module version](docs/bump-module-version.md)
- [Refresh recordings, build the site, or update release notes](docs/refresh-and-verify.md)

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

## Diagramma documentation

The hourly release check follows `trackd/Diagramma` from version `0.1.0`.
The standard module workflow records the cmdlets and reads their Gallery help.
The library workflow verifies all six NuGet packages against the release commit,
generates the C# reference from compiler XML, and builds the Mermaid editor.
See [library documentation and local preview](docs/add-library.md).

## Optional release notifications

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

Optional notifications without a stored token are prepared in
`tools/templates/notify-web-release-notes-oidc.yml`. They use the shared notifier
and the Octo STS GitHub App. This is inactive until the App is installed on
`trackd/web` and `tools/templates/release-notes.sts.yaml` is copied to
`.github/chainguard/release-notes.sts.yaml`. The policy accepts release events from
only the ten monitored repository IDs through the shared notifier. The App asks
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
