# Fullscreen showcases

`rewind.docs.json` selects seventeen examples covering the exported commands.
Playbooks retain visible invocations, navigation, timing and presentation markers.
Referenced pre/post scripts prepare isolated fixtures and check results. Rewind
imports the exact artifact supplied through `-ModulePath`.

Use the [portable Rewind workflow](../README.md) with the Fullscreen catalog and
manifest. `-Only Out-Chart,Show-ObjectTable` selects captures when iterating; a
complete package still requires the other catalog recordings in the cache.

Charts explicitly select SIXEL. Table and designer examples exercise interactions;
file, commander and log examples use private fixtures. The system-monitor tour
collects graph history before touring all seven views. Presentation markers trim
the published recording while retaining the full raw capture in the local cache.

The Git examples use the pinned public PowerShell repository snapshot restored by
the website's input step. GitHub examples read PowerShell/PowerShell and require
the GitHub CLI and network access. Azure DevOps is explicitly labeled as a saved
UI preview, not a live invocation of the cmdlet.
`Show-AzureDevOpsManager.public-pipelines.json` is an unpublished alternative that
records the live cmdlet against public pipelines; it requires an Azure CLI sign-in.
These prerequisites belong to the examples and are not dependencies of Rewind.
