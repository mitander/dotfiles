"""Fit every Flume file symbol into the same terminal cell, retaining its codepoint."""

import sys
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.boundsPen import ControlBoundsPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

FAMILY = "Flume File Icons"
# 1000 units per em. Maple Mono advances 600. Leave side bearings, and
# center on the same baseline-relative axis as the original Nonicons subset.
ADVANCE = 600
INK = 560
CENTER_Y = 367
# Match Maple Mono's line metrics. Ghostty normalizes this symbol-only fallback by
# line height. A shorter line box enlarges wide icons into the separator cell.
ASCENT = 1020
DESCENT = -300
# Keys are upstream outline names. Values are the glyphs already emitted by the apps.
# One folder silhouette: the tree's disclosure arrow already shows open/closed state.
SYMBOLS = {
    "file-directory": "",
    "gear": "",
    "book": "󰂺",
    "lock": "",
    # The catalog's WGSL codepoint has no outline in Symbols Nerd Font 3.5.
    "file-code": "",
    "c": "",
    "c-plusplus": "",
    "c-sharp": "󰌛",
    "css": "",
    "dart": "",
    "elixir": "",
    "elm": "",
    "go": "",
    "graphql": "",
    "html": "",
    "java": "",
    "javascript": "",
    "kotlin": "",
    "lua": "",
    "perl": "",
    "php": "",
    "prisma": "",
    "python": "",
    "r": "󰟔",
    "react": "",
    "rust": "",
    "scala": "",
    "svelte": "",
    "swift": "",
    "terraform": "",
    "typescript": "",
    "vim": "",
    "vue": "",
}


def fit_outline(glyphs, name: str):
    outline = DecomposingRecordingPen(glyphs)
    glyphs[name].draw(outline)
    bounds = ControlBoundsPen(None)
    outline.replay(bounds)
    if bounds.bounds is None:
        raise ValueError(f"empty artwork: {name}")
    left, bottom, right, top = bounds.bounds
    scale = INK / max(right - left, top - bottom)
    dx = (ADVANCE - scale * (left + right)) / 2
    dy = CENTER_Y - scale * (bottom + top) / 2
    pen = TTGlyphPen(None)
    outline.replay(TransformPen(pen, (scale, 0, 0, scale, dx, dy)))
    glyph = pen.glyph()
    glyph.recalcBounds(None)
    return glyph


def build(nonicons: Path, nerd: Path, inventory: Path, destination: Path, ghostty: Path) -> None:
    codes = [int(line, 16) for line in inventory.read_text().splitlines()]
    overrides = {ord(char): f"{name}-16" for name, chars in SYMBOLS.items() for char in chars}
    if not overrides.keys() <= set(codes) or len(overrides) != sum(map(len, SYMBOLS.values())):
        raise ValueError("unknown or duplicated Nonicons assignment")
    cmap = {code: f"file{code:X}" for code in codes}
    outlines = {".notdef": TTGlyphPen(None).glyph()}
    metrics = {".notdef": (ADVANCE, 0)}
    with TTFont(nonicons) as ni, TTFont(nerd) as nf:
        preferred, fallback = ni.getGlyphSet(), nf.getGlyphSet()
        fallback_names = nf.getBestCmap()
        for code, dest_name in cmap.items():
            if code in overrides:
                glyph = fit_outline(preferred, overrides[code])
            elif code in fallback_names:
                glyph = fit_outline(fallback, fallback_names[code])
            else:
                raise ValueError(f"no artwork for catalog glyph U+{code:04X}")
            outlines[dest_name] = glyph
            metrics[dest_name] = (ADVANCE, glyph.xMin)

    builder = FontBuilder(1000, isTTF=True)
    builder.setupGlyphOrder(list(outlines))
    builder.setupCharacterMap(cmap)
    builder.setupGlyf(outlines)
    builder.setupHorizontalMetrics(metrics)
    builder.setupHorizontalHeader(ascent=ASCENT, descent=DESCENT)
    builder.setupNameTable(
        {
            "familyName": FAMILY,
            "styleName": "Regular",
            "fullName": FAMILY,
            "psName": "FlumeFileIcons-Regular",
            "version": "Version 1.0",
        }
    )
    builder.setupOS2(
        sTypoAscender=ASCENT, sTypoDescender=DESCENT, usWinAscent=ASCENT, usWinDescent=-DESCENT
    )
    builder.setupPost()
    builder.save(destination)

    # Separate directives keep even a large inventory within config line limits.
    ghostty.write_text(
        "".join(f"font-codepoint-map = U+{code:X}={FAMILY}\n" for code in codes), encoding="utf-8"
    )


if __name__ == "__main__":
    build(*(Path(arg) for arg in sys.argv[1:]))
