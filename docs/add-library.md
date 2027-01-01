# Add a .NET library

A library has an overview, a guide and an API reference, in the frame that the modules have. All of them come from one JSON file and from Markdown in the library's own repository; no page is written here.

1. In the library's repository:

   - A folder with the guide: one Markdown file per page, and `index.md` with a line for each page, `- [Title](file.md): What it tells.` Pictures are in `images/`.
   - Optionally a C# script that writes the API reference as Markdown into the folder it is given. `index.md` has a `##` heading per task, with its types as links; those to start from are in a list. Give it only the packages that are published. A type's page begins with `# Name`, ``Package `P`, namespace `N` ``, what the type is, and its declaration in a `csharp` block. Members are `###` headings under `##` groups. Copy `tools/reference` of Diagramma, which makes this from the assemblies and their XML docs.

2. Create `content/libraries/<name>.json` after [Diagramma's](../content/libraries/diagramma.json). Choose one lowercase name for the whole library family at `/lib/<name>/`. List related NuGet packages together. A PowerShell module can share the name because its pages start at the site root.

   | Key | What it is |
   | --- | --- |
   | `name`, `tagline`, `description`, `repository`, `requires`, `license` | Shown on the overview and the front page |
   | `status` | A note at the top of the overview, if there is one |
   | `package`, `source.versionProject` | The main NuGet ID and the project whose Release version supplies the overview and install command. For a manual version, omit `versionProject` and supply `version` and `install`. |
   | `example` | A short program, the picture it makes, and the page to go on with |
   | `packages` | The NuGet packages, each with its page of the guide |
   | `guides` | The groups of the menu. Every page of the guide is in one |
   | `source` | Where the guide and the script are in the library's repository |
   | `module` | The slug of its PowerShell module on this site, if it has one |
   | `moduleRedirects` | Former guide slugs that lead to the module home. Leave them out of `guides` and keep the redirects when the upstream files are retired. |
   | `editorBuild` | The variable that has the folder of a live editor, if it has one at `/lib/<name>/editor/` |

3. Copy the content, and look at it.

   ```powershell
   node tools/sync-library.mjs <name> <path of the checkout>
   node --test tests/library.test.mjs
   npm run dev
   ```

4. Add a job like `diagramma` to `.github/workflows/site.yml`, and the generated content folder to `.gitignore`.

A page that is missing from the menu, or in it twice, stops the build and is named.

## Preview Diagramma

Use the checkout of the intended release and the SDK selected by its
`global.json`. The automated build requires a public GitHub release and all
six matching NuGet packages.

From the website checkout, preview the guide and the editor together.

```powershell
$source = (Resolve-Path ../Diagramma).Path
node tools/sync-library.mjs diagramma $source
if ($LASTEXITCODE) { throw 'Documentation generation failed.' }
Push-Location $source
try {
    dotnet publish src/Diagramma.Editor.Web -c Release
    if ($LASTEXITCODE) { throw 'Editor publish failed.' }
    $env:DIAGRAMMA_EDITOR_DIST = (Resolve-Path src/Diagramma.Editor.Web/bin/Release/net10.0-netwasm/publish/wwwroot).Path
}
finally {
    Pop-Location
}
npm test
npm run build
```

Follow [site verification](refresh-and-verify.md). Confirm the hosting layer
sends a Content-Security-Policy response header with `frame-ancestors 'self'`
for the editor and its embedded app. The wrapper must be allowed to load
the app from the same origin. Check a shared diagram link in a fresh browser.

## Automatic Diagramma documentation

Edit XML comments in the C# source and Markdown in Diagramma's `docs/guide`.
The website runs `tools/reference/MakeReference.cs` against the five public
library assemblies and their compiler XML files. The CLI has a guide page.
The same checkout supplies the editor, guide, API pages and MSBuild version.
If generation fails, the previous local preview stays in place.

The hourly release workflow follows stable Diagramma releases automatically.
Use the web repository's Actions variable `DIAGRAMMA_REF` to override it.

| Value | Behavior |
| --- | --- |
| Unset | Same as `latest`. Before the first public release there are no library or editor pages. |
| Full 40-character commit | Build that exact revision. Scheduled updates are off. |
| `latest` | Follow the latest published stable GitHub release tagged `vX.Y.Z`. Enable scheduled website publication for newer releases. |

Each full Pages publication writes `/lib/diagramma/release.json` with the
deployed version and commit. The hourly workflow compares that version
with GitHub. For a first or newer release it checks all six NuGet manifests against the tag's
commit before requesting a full site build. The build rechecks the release
and requires the project version to match. A draft does not trigger an
update. Missing or inconsistent packages fail verification and the next
hourly run retries. Run `./tests/Test-DiagrammaRelease.ps1` to check the
selection logic offline.

The library overview, guides and editor share `/lib/diagramma/`. The API
reference at `/lib/diagramma/reference/` groups types by task, package and
namespace. Use `/lib/diagramma/editor/` for links from the gallery.

## PowerShell help and recordings

The PowerShell module uses `input/Diagramma` and the standard module URLs
under `/Diagramma/`, including `/Diagramma/cmdlets/show-diagram/`.
Rewind extracts cmdlet help from the installed Gallery package, including
its MAML help XML. Update the module's help in Diagramma before packaging.
The registration declares `firstVersion` as `0.1.0`. Discovery checks public
GitHub releases and waits for each exact Gallery version. The first successful
recording supplies the lock and documentation package together. Until then,
the site omits the module from navigation and bulk recording runs.

Use PowerShell 7.6 or newer for a manual recording. The playbooks use the Gallery module.

```powershell
Find-PSResource -Name Diagramma -Version '[0.1.0]' -Repository PSGallery -ErrorAction Stop
./tools/Record-Module.ps1 -Module Diagramma -Version 0.1.0
```

Check for 12 exports and 26 recordings. Each command has a three-scene lunar
showcase with a `.moon` recording ID. The 14 additional examples include the
approval check and the shop demonstrations. Check the two rover charts,
the jetpack shortcut, the radio exchange and the SVG returned by the local
server. Review playback and the generated lock. The recording workflow owns
the generated package and triggers a full site publication after saving it.

Keep the published ID `Compare-Diagram.cli` for existing links. Its example uses Compare-Diagram. Put CLI examples in the command-line guide in the Diagramma repository.
