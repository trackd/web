# TextMate documentation workflow

These reviewed examples demonstrate Rewind's built-in docs workflows with a
real second module. They use fictional content and a local PNG. Install TextMate
and Sixel separately; neither is required by Rewind or its default tests.
Actual formatter invocations stay inline in numbered JSON files. Referenced
pre/post scripts prepare fixtures, syntax source and graphics profiles; Rewind
supplies readiness/completion gates. The catalog retains all five examples.

From the Rewind checkout, build both modules, then run in PowerShell 7.6:

```powershell
Import-Module ./output/Rewind/Rewind.psd1
$textMate = (Get-Module -ListAvailable TextMate | Sort-Object Version -Descending | Select-Object -First 1).Path
$sixel = (Get-Module -ListAvailable Sixel | Sort-Object Version -Descending | Select-Object -First 1).Path

Export-RewindModuleHelp -ModulePath $textMate -Destination ./artifacts/textmate-help
Invoke-RewindDocumentation -ManifestPath ./workflows/module-docs/modules/TextMate/rewind.docs.json -HelpPath ./artifacts/textmate-help -Destination ./artifacts/textmate-recordings -ModulePath $textMate -DependencyPath @{Sixel=$sixel} -RewindModule ./output/Rewind/Rewind.psd1 -PlayerAssets ./web/player
Export-RewindDocumentation -ManifestPath ./workflows/module-docs/modules/TextMate/rewind.docs.json -HelpPath ./artifacts/textmate-help -RecordingPath ./artifacts/textmate-recordings -Destination ./artifacts/textmate-package
Test-RewindDocumentation -Path ./artifacts/textmate-package -PassThru
```

Use new help/package destinations on subsequent exports. Recording destinations
are reusable: unchanged verified captures are cached. `-Only Format-Markdown`
selects its document and graphics playbooks. `-Force` refreshes existing captures.
Setup and teardown run around each private workspace. Five playbooks cover four
formatter commands, including Kitty, inline-image and SIXEL output; other commands
are exported as help without fabricated demonstrations. A static site can consume
the package without executing this workflow or installing PowerShell.
