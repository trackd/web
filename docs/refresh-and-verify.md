# Refresh and verify documentation

Use `pwsh.exe -NoProfile` for the commands in this guide. Run them from the web checkout.

| Change | Action |
| --- | --- |
| A command, timing, interaction, or fixture | Run `./tools/Record-Module.ps1 -Module Example -CommandName Get-Widget` for one command, or omit `-CommandName` for the whole module. |
| A shared recording profile or presentation fixture | Test affected modules on their supported platforms. On `main`, shared input changes fan out across registered modules. |
| A recorder, player, or harness update | Build and test the site. Use **Refresh documentation recordings** when you need fresh captures with the new runtime or harness. |
| Example prose | Edit `documentation` in the playbook. Title, use case, observations, and links use the current text on the latest page. Build and verify the text. |
| A new Gallery version | Follow [Bump a module version](bump-module-version.md). |
| Edited GitHub release notes | Use the hourly or [manual release refresh](#refresh-edited-release-notes). |

For an intentional capture of one existing command on `main`:

```powershell
gh workflow run record-module.yml --repo trackd/web --ref main -f module=fullscreen -f command=Show-ObjectTable
```

Use a branch ref in place of `main` for a review run. The review artifact retains the site preview and recording evidence. A failed refresh leaves the live site on its last successful deployment. For local failures, inspect the run directory and use a fresh `-RunPath` when retrying.

## Choose the link preview

The site uses the recording selected by `commands[].primary`. In the playbook's
`documentation` object, set `preview` to `{"marker":"Dashboard: populated CPU, memory, disk and network histories"}`
or `{"timeSeconds":5}`. Use one selector. A marker must match exactly once.
Without an override the build uses the last `Rewind: Poster` marker, then
the first sustained frame or the longest hold. Editing only `preview` needs
a site build. Recording a new `Poster` action requires a fresh capture.

The build runs the preview exporter pinned by `previewRecorder` in
`input/runtime.lock.json` under PowerShell 7.6 or later. The separate
`recorder` entry supplies the source captures. The preview exporter uses
JetBrains Mono, Symbols Nerd Font Mono and Noto Color Emoji from the [build assets](../tools/recording/fonts/README.md).
The GIF and WebP exports use the initial measured grid. Unmeasured and
headless recordings use 10×20 pixels per cell. The build generates short
looping previews and a still poster. Each cmdlet page shares one image.
Open Graph, X and oEmbed use the same WebP preview, falling back to GIF
when WebP is unavailable or to the poster for a still. Example links use
the same cmdlet URL with a recording fragment and share its preview.
The original recording loads first. Switching to animation loads WebP on
browsers with WebP frame decoding and GIF elsewhere. Both downloads retain
timing and markers. The site only offers complete playback exports. The
generated files stay outside the indexed recording package.

Local builds reuse verified previews from `.local/recording-preview-cache`.
The website workflow restores this directory and saves updated entries on
main. Changing the recording, poster selection, font order, emoji artwork, exporter or renderer
regenerates the affected previews. Missing or damaged files are rebuilt.
The build log reports cache hits and exports. Remove this cache directory
to force a full preview export.

## Build and check the site

Use the Node version from [`.node-version`](../.node-version). A build reads saved packages. Capture first if you need to verify newly recorded behavior.

```powershell
npm ci --no-audit --no-fund
npm test
npm run build
./tools/Test-Site.ps1 -Path ./output/site
./tools/Test-AllPages.ps1 -Path ./output/site
./tools/Test-Release.ps1 -Path ./output/site
npm run preview -- --host 127.0.0.1
```

Open the affected pages at the URL printed by Astro. For playback, exercise play and seek, and check images or status lines where relevant. Report browser checks separately from build and link checks. Keep local package output and diagnostics out of source PRs.

For a Pages change that needs publication without a capture, run **Documentation** on `main` with `publish=true` after the source merges. This full build also seeds the release-refresh baseline.

## Refresh edited release notes

Edit the published release in the source GitHub repository. The website checks hourly. To check now:

```powershell
gh workflow run release-cache.yml --repo trackd/web --ref main -f force=false
```

Watch **Refresh release notes** to completion. Discovery and release-content refresh finish independently. If notes changed, wait for the Pages deployment and open the release page. If the run reports `changed: false`, deployment is skipped. Use `force=true` to exercise the release-only deployment with no content change.
