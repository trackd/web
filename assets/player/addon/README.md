# Rewind addon

The site uses the unmodified **asciinema-player 3.19.0** for terminal emulation,
playback controls and its clock. This addon owns our integrations; it is not a
second terminal player.

- `index.js`: site initialization for ordinary casts and graphics bundles.
- `player.js`, `images.js`, `bundle.js`: image placement, shell metadata and
  bounded local bundle loading. Loaded only when a recording needs them.
- `terminal-glyphs.js` and CSS: cell-aligned borders and prompt separators.
- `fonts/`: licensed symbol-font fallback.
- `vendor/`: the pinned fzstd reader and its source/license metadata.

Playback uses speed 1 and preserves recorded idle time. Both terminal text and
image overlays follow the official player's source-time clock. Recorded commands
are never executed. Images use local Blob URLs; disposal releases them.

`index.html?src=recording.rewind.zst` remains a standalone bundle viewer. It uses
the same addon and official player. The internal `rewind-enhanced` sidecar format
name remains for bundle compatibility; it does not select a separate renderer.
The unused earlier enhanced-player prototype has been removed from this site.

Known limits include Kitty negative-z overlap with canvas-rendered block glyphs
or cursor fills. Unsupported image operations produce visible warnings. Glyph
corrections rely on the pinned official text DOM and preserve selectable text.
