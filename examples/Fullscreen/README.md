# Fullscreen documentation examples

`rewind.docs.json` catalogs thirty real cmdlet examples. Playbooks retain input,
navigation, timing and presentation markers. Numbered JSON files keep actual
invocations inline; referenced pre/post scripts hold fictional Atlas fixtures
and checks. Scripts can be reused across examples. Rewind imports the exact
module artifact selected by the build, through `REWIND_DOCS_MODULE_PATH`.

From `workflows/module-docs`, start with a local subset:

```powershell
$fullscreen = (Get-Module -ListAvailable Fullscreen | Sort-Object Version -Descending | Select-Object -First 1).Path
./Invoke-DocumentationBuild.ps1 -ManifestPath ./modules/Fullscreen/rewind.docs.json -ModulePath $fullscreen -RewindModule /absolute/path/to/Rewind/Rewind.psd1 -PlayerAssets /absolute/path/to/web/player -Destination ./output/fullscreen -Only Out-Chart,Show-ObjectTable -PassThru
```

The chart examples explicitly select SIXEL, including changing samples and
interactive field selection. Table and designer playbooks exercise mouse input;
file, commander and log examples operate on private generated fixtures. Captures
are trimmed between showcase markers, with raw recordings retained separately.

`Show-GitManager` creates an eight-commit Atlas repository, local branches, a tag
and a worktree during setup. It requires Git and uses no remote. The child Git
commands ignore ambient Git directory/index/config selectors and hooks. Teardown
removes only the fixture carrying its ownership marker. To supply another
read-only repository, set `FULLSCREEN_DOCS_GIT_REPO` through the build's
`-Environment`; that repository is neither created nor removed by the hooks.
The catalog labels its default generated Git data as synthetic. When selecting
another repository, update those examples' `dataSource` to `local-repository`
in your manifest so the exported provenance describes the selected data.

The three `Show-GitHubManager` examples read the public PowerShell/PowerShell
repository. They require a configured GitHub CLI and network access. Select local
commands with `-Only` when those prerequisites are unavailable. These service
examples are not part of local offline acceptance.

System-monitor and Azure DevOps help remains in exported documentation without a
fabricated replay. Their former seeded ANSI recordings are not part of this
catalog. Real runtime or consumer-owned service fixtures can be added later.
