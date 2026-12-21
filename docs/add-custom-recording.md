# Add a custom recording to x64.se

Choose what the viewer should learn and which command page should show it. For a primary recording, use `examples/<Exact-CommandName>.json`. For an additional recording, add `examples/<Exact-CommandName>.<purpose>.json` with `documentation.primary: false`. Keep published IDs stable. By default the first part of the filename is the command association. Use a top-level `commands` array when an example intentionally belongs to multiple exports.

Start with the [primary template](add-cmdlet.md#write-the-primary-playbook). Use the [Rewind playbook guide](https://github.com/trackd/Rewind/blob/main/docs/guide/author-recording-playbook.md) for fixtures, readiness, exit, and verification.

- [Get-xkcd](../input/sixkcd/examples/Get-xkcd.json) displays native output and renders an image.
- [Show-ObjectTable](../input/fullscreen/examples/Show-ObjectTable.json) waits for visible UI and navigates with keys.
- [Show-TuiDesigner](../input/fullscreen/examples/Show-TuiDesigner.json) drives mouse interactions and [verifies the saved layout](../input/fullscreen/examples/Show-TuiDesigner.1.verify.ps1).

## Capture and review

Use the locked version. Select one command if the current version already has a package and all changed examples belong to that command. Use the whole-module form for shared fixtures or changes affecting multiple commands.

```powershell
./tools/Record-Module.ps1 -Module fullscreen -CommandName Show-ObjectTable
./tools/Record-Module.ps1 -Module fullscreen
```

Check `results/coverage.json`, then [build and open the command page](refresh-and-verify.md#build-and-check-the-site). Play through the final action. Check the visible invocation, the actions described in the prose, and the source and download links. Verify graphics or status-line playback in a browser when your example uses them.

Submit the playbook and fixtures. Source checks report newly added playbooks as pending captures and ensure all previously published recording IDs remain in the catalog. Publishing requires every recording to be captured. Include the local or staging run and hand off that sequencing to the maintainer. A staging branch **Record module** run produces preview evidence without publishing.
