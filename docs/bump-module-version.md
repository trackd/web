# Bump a published module version

A version bump captures help and recordings from a new PowerShell Gallery package. Release notes come from the GitHub release. The site discovers version pages from validated output and keeps older packages at their versioned URLs.

1. Publish the exact package from the module repository and publish the GitHub release using a version tag such as `v1.2.0`.
2. Reuse existing playbooks for a bugfix release when they still demonstrate real behavior. For new exports or changed examples, [add or update the playbooks](add-cmdlet.md) and coordinate the source merge before recording.
3. Preview a new or changed capture from the web checkout in PowerShell 7 with `-NoProfile`.

   ```powershell
   ./tools/Record-Module.ps1 -Module Example -Version 1.2.0
   ```

4. Let the hourly **Refresh release notes** check discover the missing stable GitHub release, or choose **Run workflow** on `main`. If Gallery has not indexed the exact package, the next check tries again. If you already know the version and want its capture immediately, choose **Record module** on `main`, fill in the module and version, and leave the command empty. Use that explicit trigger for prerelease or Gallery-only versions.

   ```powershell
   gh workflow run release-cache.yml --repo trackd/web --ref main -f force=false
   gh workflow run record-module.yml --repo trackd/web --ref main -f module=Example -f version=1.2.0
   ```

   Choose one trigger. Discovery checks stable releases back to the earliest documented version and starts at most one recording per idle module per check.

## Verify publication

- Watch **Record module** through recording, preview, and persistence. Confirm the CI commit contains `output/modules/Example/1.2.0/rewind-docs.json`. Backfilling an older missing version preserves the active lock.
- The `documentation-recorded` event starts **Documentation**. Wait for its Pages deployment and open `/Example/` and `/Example/versions/1.2.0/`. Check command help and play one recording. Confirm an older URL still works.
- Open the module release notes and check the new tag. If you edit those notes later, [refresh only the release content](refresh-and-verify.md#refresh-edited-release-notes).

Fix failing playbooks under `input/<identity>/examples/` and rerun the exact version from current `main`. Review the failed job evidence before changing fixtures. Existing archived packages are immutable.
