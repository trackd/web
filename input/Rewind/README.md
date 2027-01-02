# Rewind on x64.se

Start with [the build recording](examples/Start-Recording.json). It runs
[one script](examples/Build.ps1) twice. The second run adds a terminal
status line. Compare the returned filenames and the player choices.

- [Check the final screen](examples/Test-TerminalSession.json) to see why
  a successful exit code alone can miss a failed assertion.
- [Inspect a terminal reply](examples/Trace-TerminalSession.json) to see
  the cursor position query and the bytes Rewind sends back.
- [Export one chapter](examples/Export-Recording.json) as an animated WebP.
- [Record a documentation example](examples/Invoke-RewindDocs.json) and
  [export the site](examples/Export-RewindSite.json). Both use the same
  [small playbook](examples/Inspect.json) to test the bundled build demo.

The account example uses a disposable installation ID. The stream and upload
examples use `-WhatIf` with a reserved example domain. The current-session
capture uses Windows. Each example runs in its own workspace.

## Record the first release

The registration stays out of the public catalog until Rewind 0.1.0 is
available on PowerShell Gallery. From the website checkout, run the full
capture in PowerShell 7 on Windows.

```powershell
./tools/Record-Module.ps1 -Module Rewind -Version 0.1.0
```

Check `results/coverage.json` in the run directory for 19 commands and 19
primary recordings. Open the Start-Recording page and check the status line
during playback. Open the Export-RewindSite page and check both output paths.
Follow the [site review guide](../../docs/refresh-and-verify.md) for the rest
of the checks.
