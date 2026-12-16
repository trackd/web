# Give an agent a module to document

Copy this brief and fill in the values you know.

```text
Add <Gallery package> <exact version> from <GitHub repository> to x64.se.
Use <Windows or Linux> for capture. Feature <commands, if any>.
Use synthetic or explicitly public read-only data. Treat publication as a separate handoff.
Follow docs/agent-onboarding.md.
```

## Agent execution order

1. **Identify the artifact.** Confirm the package name, exact version, repository URL, platform, and exported commands from the packaged module. Start PowerShell with `pwsh.exe -NoProfile`. If Gallery does not have the requested version, report the exact missing version. A local artifact can be used to author and test a standalone playbook, while website publication waits for the Gallery package.
2. **Choose the recipe.** For a new registration, follow [Add a module](add-module.md). For a new export, follow [Add a cmdlet](add-cmdlet.md). For a demo on an existing page, follow [Add a custom recording](add-custom-recording.md). For a new version that can reuse all its examples, follow [Bump a module version](bump-module-version.md).
3. **Prove the examples.** For every required export, run the command with safe sample data and decide what the viewer should see. Keep ordinary output in its native format. Use a fixture for local files or host state. For a TUI, exercise the navigation and exit manually first, then translate each action into the [Rewind playbook](https://github.com/trackd/Rewind/blob/main/docs/guide/author-recording-playbook.md). Add a postcondition for actions that claim to save or change something. Review all commands and hooks before capture because they execute on the recording machine.
4. **Capture through the website entry point.** Use `Record-Module.ps1 -Module <identity> -Version <version>` for a new module or release. Use `-CommandName <command>` for revisions to one command on the current package. Stop on a capture failure, inspect the run evidence, fix the fixture or interaction, and rerun. Use the coverage summary to account for every export. Preserve any published recording IDs.
5. **Preview and report.** [Build and validate the site](refresh-and-verify.md#build-and-check-the-site), then exercise the changed recordings in the preview when a browser is available. Report the package identity and version, changed playbooks, captured coverage, the run directory, checks passed, and any playback you could not verify. Keep changes to generated packages out of the source PR. If a PR check needs a package that can only be committed on `main`, include the passing local or branch evidence and describe the maintainer handoff from the relevant recipe.
