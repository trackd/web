The demo loader runs inside each recorded PowerShell process, including the
interactive StatusLine child. It sets the shared formatting and PSReadLine colors
without loading a user profile. Explicit colors in module demos remain intact.

`Nord.json` is the supplied Windows Terminal scheme. `New-DemoHarness.ps1` stages
the authored catalog and converts it to Rewind's terminal theme format. ANSI slots
0–15 use Nord; the standard 216-color cube and grayscale ramp remain unchanged.
Cursor and selection fields are retained in the source scheme; the recorder's
theme format currently captures foreground, background and palette only.

The generated loader and palette are declared recording inputs, so cache
fingerprints and downloadable example sources include the theme. Changes in this
directory trigger fresh module recordings in GitHub Actions. Existing recordings
retain the theme they were captured with until refreshed and deployed.

Canonical reusable scripts are also kept in Rewind's `examples/demo/` directory.
