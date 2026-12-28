# Website todo

## Cmdlet link previews

- [x] Generate previews from each command's primary recording. The page and the card use the same source. Keep the existing PNG title card when GIF export fails.
- [x] Support a per-recording marker or timestamp. Show-SystemMonitor uses the populated dashboard after preparation. Verified the first frame at card size.
- [x] Publish one Open Graph image per cmdlet to avoid duplicate previews in Discord. Use the same animated GIF for Open Graph, Twitter and oEmbed. Use the PNG for still previews.
- [ ] Compare published links in Discord, Signal, Teams, Bluesky and LinkedIn. The original GIF experiment animated in Discord and showed only frame one in Signal and Bluesky.
- [x] Check the Designer recording's opaque terminal sequence. The local recorder recognizes Vim's compatibility probe. Both Designer recordings export complete GIFs with the current font fallback.
- [ ] Update the recorder and player pins together when the new versions are ready. Verify the live Designer pages and the GIF switch at 320 pixels. The isolated site build passed on the current page and both archived versions.

## Example commands

- [x] Try the bare Show-SystemMonitor command. It starts on Processes. Retain `-View Dashboard` to open the dashboard and let fullscreen choose the remaining settings. The local recording passed all seven tabs with the locked 0.6.0 module.
- [x] Refresh both `Show-SystemMonitor` recordings (homepage and showcase) through CI. Commit `468eda6` refreshed both.
- [x] Review the remaining long commands in `input/<module>/examples/` against their actual output. The 85 current examples matched the authored commands or script. All 185 scripted commands appeared in recorded input or echoed prompts. For 18 examples over 300 characters, checked output including selected workers, the SFTP hash result and the changing service chart.
