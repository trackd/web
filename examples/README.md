Each module folder is a portable Rewind showcase. The catalog selects examples
and stable recording IDs; playbooks hold the visible commands and interactions.
Fixture scripts prepare isolated data. The single shared `presentation/` folder
supplies the terminal palette and PowerShell preferences through a recording
profile and a named Rewind dependency. Module folders do not copy this setup.
The root `recording-plan.json` binds those shared inputs once for the website;
every module inherits them. Module-specific dependencies live on its `site.json`
registration.
No website startup script or source rewriting is required.

For example, with Rewind, Rewind.Docs, TextMate and Sixel installed, run this from the repository
root in a new `pwsh -NoProfile` process:

```powershell
Import-Module Rewind.Docs # also loads Rewind
$textMate = (Get-Module TextMate -ListAvailable | Sort-Object Version -Descending | Select-Object -First 1).Path
$sixel = (Get-Module Sixel -ListAvailable | Sort-Object Version -Descending | Select-Object -First 1).Path
Export-RewindModuleHelp -ModulePath $textMate -Destination ./build/help
Invoke-RewindDocumentation -ManifestPath ./examples/TextMate/rewind.docs.json -HelpPath ./build/help -ModulePath $textMate -DependencyPath @{ Sixel = $sixel; Presentation = './examples/presentation' } -RecordingProfilePath ./examples/presentation/recording-profile.json -Destination ./build/recordings
Export-RewindDocumentation -ManifestPath ./examples/TextMate/rewind.docs.json -HelpPath ./build/help -RecordingPath ./build/recordings -Destination ./build/package
Test-RewindDocumentation -Path ./build/package -RequireComplete
```

Use a new build directory for each help/package export. To iterate on one command,
add `-Only Out-Page -Force` to capture while reusing the existing recording cache.
Package export still includes the full catalog, so all other examples must already
be present before a complete-package check can pass.

Edit a playbook's command, readiness condition, key/mouse interactions or fixture
script to replace the demonstration. Keep the catalog's `id` and `cast` values to
preserve published links. The `*.example.json` files supply website explanations;
they do not control recording execution. The website derives everything else from
`site.json` and this folder; the direct Rewind.Docs commands above need neither.
`Invoke-RewindDocumentation -PackagePath ./build/package` combines the capture,
export and complete-package check in one call.

A shared child-session hook can use
`"setupScriptPath": "dependency:Presentation/Initialize.ps1"`. Rewind resolves it
through the named `DependencyPath`, fingerprints the supplied files and executes
the script without copying it into each authored example. Module-specific setup
scripts can dot-source the same file through
`$env:REWIND_DOCS_DEPENDENCY_PRESENTATION`.

New modules can instead use `Invoke-RewindDocumentation -Module MyModule` with
an optional numbered override folder. Use a catalog when choosing tailored
showcases or retaining existing recording identities.
