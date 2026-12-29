# GIF assets

These files are used by the preview exporter during the build. They stay outside the public site.

- JetBrains Mono 2.304 supplies the text. See JetBrainsMono.txt.
- [Symbols Nerd Font Mono 3.4.0](https://github.com/ryanoasis/nerd-fonts/tree/v3.4.0/patched-fonts/NerdFontsSymbolsOnly) supplies private-use icons. SymbolsNerdFontMono-LICENSE.txt contains the license.
- [Noto Color Emoji v2.051](https://github.com/googlefonts/noto-emoji/tree/v2.051/fonts) supplies color emoji. NotoEmoji.zip contains 3,944 fully qualified Emoji 17.0 sequences, nine components and the SIL Open Font License. These PNGs were rendered from the Noto-COLRv1.ttf bundled with Contour.

SymbolsNerdFontMono.bin uses RWF3. The original SymbolsNerdFontMono-Regular.ttf has SHA-256 f0f624d9b474bea1662cf7e862d44aebe1ae1f6c7f9cb7a0ca5d0e5ac9561c60.
The bitmap covers 10,377 nonempty private-use glyphs. It omits the Powerline separators drawn by Rewind. Each glyph was centered in a 128×256 canvas, fitted to 120×208 pixels and downsampled to 16×32 with 28% extra coverage.

The source Noto-COLRv1.ttf has SHA-256 0ae57fe58645638523ba35f388d93739d292539a9acb84df5700c81b1e1a28d2.
The Unicode [Emoji 17.0 test data](https://www.unicode.org/Public/17.0.0/emoji/emoji-test.txt) has SHA-256 1d8a944f88d7952f7ef7c5167fef3c67995bcae24543949710231b03a201acda.
Each sequence was centered using its ink bounds at 56 px on a transparent 72×72 canvas, then downsampled to 32×32 with Lanczos3. The ZIP uses lowercase hexadecimal code points separated by hyphens, retaining FE0F only in sequences with a zero-width joiner.
The preview cache includes the ordered font hashes and the emoji archive hash.
