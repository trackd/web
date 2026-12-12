# Rewind addon for the official player

Version **official-addon-1**, paired with **unmodified asciinema-player 3.19.0**.
This directory is part of the separate web distribution, never the PowerShell
module payload. Keep its `3.19.0`, `enhanced` and `fonts` siblings: the exporter
uses Enhanced's existing offline graphics conversion and copies the original
pinned official JS/CSS/license without modification.

```powershell
Export-TerminalRecording -Path ./demo.cast.zst -Destination ./demo-site -Player Addon -PlayerAssetPath ./rewind-web/player/addon
```

Serve the generated directory over HTTP(S). All resources and the original decoded
cast are local relative URLs. The module downloads nothing and never executes a
recorded command during export. Export is atomic and refuses existing targets.
Plain/Zstd casts and Rewind bundle inputs use the existing raw reader.

For direct single-file playback, serve the complete web distribution and open
`player/addon/index.html?src=../../recordings/demo.rewind.zst`. The `src` URL is
relative to the viewer page. Both `.rewind` and `.rewind.zst` are recognized by
content; no server extraction or module installation is needed. The addon loads
the embedded original cast into the unmodified official player and shares one
Blob URL per embedded image resource. Download original cast recovers those exact
uncompressed cast bytes. Recorded commands are never executed.

Custom pages can use `data-bundle="./demo.rewind.zst"` instead of `data-cast` and
`data-timeline` on their addon root. Keep the same required child elements below.
Remote sources require CORS; CSP must permit the player's scripts and Blob URLs
for casts/images. Serve over HTTP(S), rather than `file://`.

The locally bundled MIT-licensed fzstd 0.1.1 decoder is pinned with provenance in
`vendor/`. Browser limits are 128 MiB downloaded and decoded, 8 MiB Zstandard
history, 256 frames and 4096 stored ZIP entries. Dictionaries are unsupported.
Embedded PNGs are limited to 32768 pixels per axis and 33554432 pixels total.
Archive paths, duplicate entries, CRCs, versions and resource references are
validated before playback. fzstd does not verify optional Zstandard content
checksums; ZIP CRCs detect damaged derived assets but do not authenticate files.
These are input limits, not a 128 MiB peak-memory guarantee. Decoding uses bounded
buffers on the main thread with periodic yields. Cast-only `.cast.zst` URLs are
not accepted by this bundle input.

The official player owns text/VT, cursor, controls, clock, shortcuts and standard
markers. The addon owns prepared image placements, masks and shell details. SIXEL
uses the declared cell-backed paint/overwrite profile; Kitty uses signed z and
explicit-background rules. Unknown image protocols are counted rather than
guessed. Failed images produce a visible warning while text playback continues.

For isolated light box-drawing glyphs (straight lines, junctions and rounded
corners), the addon replaces font ink with cell-sized CSS masks on the official
text spans. This connects TUI borders across rows regardless of font line gaps,
preserves selectable text and colors, and leaves row spacing/image geometry
unchanged. Only newly rendered rows are inspected; the observer is disconnected
on disposal. Heavy, double and dashed box-drawing styles still use the official
renderer/font behavior. This decoration depends on the pinned official text DOM
and CSS mask support; it does not change the recorded bytes or patch the player.

Powerline U+E0B0–U+E0BF already uses the official player's native cell-sized SVG
renderer. The addon adds inverse triangle separators U+E0D6/U+E0D7 using filled
cell masks, matching Contour's complement-of-triangle convention. They also work
inside ordinary prompt text runs: only runs containing those two fallback glyphs
need small inline wrappers, with original text and cell width retained. No font
or dependency is needed for these separators. Other Powerline Extra symbols
continue through the existing font fallback.

**Unsupported:** Kitty negative-z overlap with canvas-rendered block glyphs or
cursor fills. No fork or renderer patch is required. Other limits include fixed
recorded viewport, status graphics, full native graphics conformance and
cross-protocol overlapping-image parity. Recorded16 ANSI colors use the standard
cube/grayscale; arbitrary extended-palette fidelity is not promised. Idle-time
compression is disabled so source image times stay aligned with the official
clock. Speed remains official-player owned. Images follow animation-frame clock
sampling, not an atomic terminal-render hook.

`images.js` is shared with the research experiment rather than duplicated. Its
geometry depends on pinned official DOM/CSS conventions, which need acceptance
when upgrading that player. Existing C# conversion currently emits a complete
Enhanced timeline; the addon does not render its text HTML. Explicit background
run geometry is parsed inertly only when a deep Kitty mask is needed. A smaller
numeric image/mask sidecar is future optimization work.

The module wrapper `createAddon(root)` expects `data-bundle` or both `data-cast`, `data-timeline`, and
children marked `data-player-host`, `data-health`, `data-shell-details`. It returns
`{ player, dispose }`; the player is the official API. Auto-mounted
`data-rewind-addon` roots emit bubbling `rewind-ready` with that controller.
This preview integration API is provisional. Dispose the addon and its owned
player together; the pinned public player has no listener-removal API. Normal
page teardown is handled automatically. Disposal aborts loading and revokes owned
cast/image Blob URLs; failed initialization also releases them.
Multiple-instance/fullscreen/other-engine
and performance acceptance remain separate work.
