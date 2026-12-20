[CmdletBinding()]
param()

if (-not $result.Text.Contains('# Review the rollout before release.') -or -not $result.Modified -or $result.WasSaved) {
    throw 'Vim editing did not return the expected unsaved change.'
}
