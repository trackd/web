# Add a module

From the web checkout in `pwsh.exe -NoProfile`, confirm the exact package with `Find-PSResource -Name Example -Version '[1.2.0]' -Repository PSGallery`. Use Windows when the module requires Windows.

1. Create `input/Example/module.json` and `input/Example/examples/`. Use the published casing for the package, input folder, and slug.

   ```json
   {
     "slug": "Example",
     "name": "Example",
     "package": "Example",
     "repository": "https://github.com/owner/Example",
     "description": "Describe what people use the module for."
   }
   ```

   If the URL slug and input folder intentionally differ, set `documentationId` to the input folder and use that identity in recording commands. For Windows-only modules, set `platforms` to `["Windows"]` and `status` to `"Windows only"`. Keep presentation defaults inherited from the site. Declare Gallery dependencies in the registration and pin their exact URL, version, and SHA-256 in this module's lock using the [sixkcd registration](../input/sixkcd/module.json) and [lock](../input/sixkcd/module.lock.json) as examples. Hash the downloaded package archive.

2. Add a [primary playbook](add-cmdlet.md#write-the-primary-playbook) for every exported cmdlet or function. Use [fixtures and interactions](add-custom-recording.md) when needed.
3. Record the whole module.

   ```powershell
   ./tools/Record-Module.ps1 -Module Example -Version 1.2.0
   ```

   A successful run creates `input/Example/module.lock.json` and local output under `output/modules/Example/1.2.0/`. Read `results/coverage.json` in the printed run directory. Every export should have a primary recording. [Build and check the site](refresh-and-verify.md#build-and-check-the-site).

## Hand off to publish

Submit a source PR with the registration, initial lock, playbooks, and fixtures. List the exact version, the export and recording counts, and the pages you previewed. Stage explicit input paths.

**First-package CI gap.** The PR site check reads the committed recording package. A new registration has none, and **Record module** on `main` owns commits of generated packages. Include the passing local or branch recording evidence and hand off to a maintainer. If branch protection blocks the source merge, report the missing-package check and pause. Keep generated output out of the source PR.

Once source is on `main`, [run the exact-version release workflow](bump-module-version.md). The first successful run persists the package and starts the full Pages build. Verify the module overview, one command page, and the exact-version URL.
