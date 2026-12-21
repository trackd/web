# Add a cmdlet

In the module repository, export the command and ship its help in the Gallery package. Import the exact module artifact in a profileless PowerShell 7 process. Confirm `Get-Command -Module <ModuleName>` lists the export and `Get-Help <CommandName> -Full` shows its help.

## Write the primary playbook

Put this in `trackd/web/input/<identity>/examples/Get-Widget.json` for a module that exports `Get-Widget`. Replace the command and prose with the real runnable example.

```json
{
  "setupScriptPath": "dependency:Presentation/Initialize.ps1",
  "steps": [
    {
      "command": "Get-Widget",
      "holdMilliseconds": 2000
    }
  ],
  "documentation": {
    "title": "List the available widgets",
    "useCase": "Find a widget before selecting it for a later operation.",
    "whatToNotice": "The output shows each widget with its current status."
  }
}
```

Use the exact exported spelling for `<CommandName>.json`. Keep any existing `documentation.id` when revising a published example. For a second example, fixture, or terminal input, see [Add a custom recording](add-custom-recording.md). Add the command to `showcaseCommands` only if it should be featured.

## Capture and verify

Preview the first version that exports the command with a whole-module run.

```powershell
./tools/Record-Module.ps1 -Module Example -Version 1.2.0
```

Read `results/coverage.json` in the printed run directory. Confirm the export count and primary recording count agree. [Build the site](refresh-and-verify.md#build-and-check-the-site) and open the new command page. Check its synopsis, syntax, parameter types, recording, and example source.

Submit the playbook and fixtures as source changes. Pull request checks recognize newly added primary playbooks while continuing to require published coverage for existing recordings. Include capture evidence and coordinate the source merge and the [whole-module release run](bump-module-version.md).
