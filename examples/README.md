Each module folder is a portable Rewind showcase. The catalog selects examples
and stable recording IDs; playbooks hold the visible commands and interactions.
Fixture scripts prepare isolated data, while `presentation/` supplies the terminal
palette and PowerShell preferences through normal Rewind inputs and setup hooks.
No website startup script or source rewriting is required.

For example, with Rewind, TextMate and Sixel installed, run this from the repository
root in a new `pwsh -NoProfile` process:

```powershell
Import-Module Rewind
$textMate = (Get-Module TextMate -ListAvailable | Sort-Object Version -Descending | Select-Object -First 1).Path
$sixel = (Get-Module Sixel -ListAvailable | Sort-Object Version -Descending | Select-Object -First 1).Path
Export-RewindModuleHelp -ModulePath $textMate -Destination ./build/help
Invoke-RewindDocumentation -ManifestPath ./examples/TextMate/rewind.docs.json -HelpPath ./build/help -ModulePath $textMate -DependencyPath @{ Sixel = $sixel } -Destination ./build/recordings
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
they do not control recording execution. Per-module `plan.json` files describe the
website's pinned artifacts and coverage expectations and are unnecessary for the
direct Rewind commands above.

New modules can instead use `Invoke-RewindDocumentation -Module MyModule` with
an optional numbered override folder. Use a catalog when choosing tailored
showcases or retaining existing recording identities.
