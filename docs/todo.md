# Website todo

## Cmdlet link previews

- [x] Generate previews from each command's primary recording. The page and the card use the same source. Keep the existing PNG title card when GIF export fails.
- [x] Support a per-recording marker or timestamp. Show-SystemMonitor uses the populated dashboard after preparation. Verified the first frame at card size.
- [x] Publish one Open Graph image per cmdlet to avoid duplicate previews in Discord. Use the GIF when available and the PNG otherwise. Use the PNG for `twitter:image` and oEmbed.
- [ ] Compare published links in Discord, Signal, Teams, Bluesky and LinkedIn. The original GIF experiment animated in Discord and showed only frame one in Signal and Bluesky.
- [ ] Check the Designer recording's opaque terminal sequence. Its card is available and the page uses the original player until GIF export can render it completely.

## Example commands

- [x] Try the bare Show-SystemMonitor command. It starts on Processes. Retain `-View Dashboard` to open the dashboard and let fullscreen choose the remaining settings. The local recording passed all seven tabs with the locked 0.6.0 module.
- [ ] Refresh both Show-SystemMonitor recordings through CI once the changes are merged. Review remaining long commands in `input/<module>/examples/` against their actual output.
