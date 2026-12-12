# Rewind addon

Hosted pages embed `loadFreshPlayer` from `cache-bootstrap.js` in their HTML.
It activates the root `player-cache-worker.js` before loading addon CSS and code.
The worker revalidates navigations, addon dependencies/fonts and recording files
without an offline cache or versioned URLs. Restricted browsers refresh the
dependency HTTP cache before starting the player. The site build copies
`cache-worker.js` to the root; standalone offline exports keep their local loader.

The canonical source is Rewind's `web/player/addon`. Apply changes there whenever
editing this copy, including new imports, fonts/licenses and standalone exporter
dependencies, then verify the runtime files match before publishing.

The site uses the unmodified **asciinema-player 3.19.0** for terminal emulation,
playback controls and its clock. This addon owns our integrations; it is not a
second terminal player.

- `index.js`: site initialization for ordinary casts and graphics bundles.
- `player.js`, `images.js`, `bundle.js`: image placement, shell metadata and
  bounded local bundle loading. Loaded only when a recording needs them.
- `terminal-glyphs.js` and CSS: cell-aligned borders and prompt separators.
- `rows.js`: inert recorded text rows, including exact grapheme and cell widths.
- `fonts/`: pinned CaskaydiaCove Nerd Font Mono and license/source metadata;
  text and icons use the same font metrics.
- `vendor/`: the pinned fzstd reader and its source/license metadata.

Playback uses speed 1 and preserves recorded idle time. Both terminal text and
image overlays follow the official player's source-time clock. Graphics bundles
use Rewind's recorded main-display rows so SIXEL cursor movement, transient
prompts and glyph widths agree with the image and status layers. Ordinary casts
retain the official terminal renderer. The bundled terminal font loads before
player initialization, including supplementary-plane Nerd Font icons. Glyph ink
keeps its proportions and borrows available blank padding; constrained glyphs
scale uniformly. Powerline caps and fills share an SVG cell grid rather than
font bearings. Foreground caps retain their place above negative-z images.
Recorded commands
are never executed. Images use local Blob URLs; disposal releases them.

`index.html?src=recording.rewind.zst` remains a standalone bundle viewer. It uses
the same addon and official player. The internal `rewind-enhanced` sidecar format
name remains for bundle compatibility; it does not select a separate renderer.
The unused earlier enhanced-player prototype has been removed from this site.

Known limits include Kitty negative-z overlap with canvas-rendered block glyphs
or cursor fills. Unsupported image operations produce visible warnings. Recorded
rows are rebuilt as text and bounded style spans; recording HTML is never attached.
