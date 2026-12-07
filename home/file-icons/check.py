"""Check every packaged file glyph, and independently identify representative artwork."""

import sys
from pathlib import Path

from fontTools.ttLib import TTFont


def check(nonicons: Path, nerd: Path, inventory: Path, packaged: Path, config: Path) -> None:
    expected = {int(line, 16) for line in inventory.read_text().splitlines()}
    with TTFont(nonicons) as ni, TTFont(nerd) as nf, TTFont(packaged) as font:
        cmap = font.getBestCmap()
        assert set(cmap) == expected, "missing or unrelated characters in font"
        assert all(0xE000 <= c <= 0xF8FF or 0xF0000 <= c <= 0xFFFFD for c in cmap)
        hhea, os2 = font["hhea"], font["OS/2"]
        assert font["head"].unitsPerEm == 1000
        assert (hhea.ascent, hhea.descent, hhea.lineGap) == (1020, -300, 0)
        assert (os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap) == (1020, -300, 0)
        assert (os2.usWinAscent, os2.usWinDescent) == (1020, 300)

        for name in cmap.values():
            glyph = font["glyf"][name]
            advance, bearing = font["hmtx"][name]
            assert advance == 600 and bearing == glyph.xMin
            width, height = glyph.xMax - glyph.xMin, glyph.yMax - glyph.yMin
            assert min(width, height) > 0 and 559 <= max(width, height) <= 561, name
            assert abs(glyph.xMin + glyph.xMax - advance) <= 1, name
            assert abs(glyph.yMin + glyph.yMax - 734) <= 1, name

        for char, source, upstream in [
            ("", ni, "rust-16"),
            ("", ni, "lua-16"),
            ("", ni, "python-16"),
            ("", ni, "gear-16"),
            ("", ni, "lock-16"),
            ("󰂺", ni, "book-16"),
            ("", ni, "file-directory-16"),
            ("", ni, "file-directory-16"),
            ("", ni, "file-code-16"),
            ("", nf, nf.getBestCmap()[ord("")]),
        ]:
            points, ends, flags = source["glyf"][upstream].getCoordinates(source["glyf"])
            actual, actual_ends, actual_flags = font["glyf"][cmap[ord(char)]].getCoordinates(
                font["glyf"]
            )
            assert (actual_ends, actual_flags) == (ends, flags), f"wrong contours for {char}"
            left, bottom, right, top = points.calcBounds()
            scale = 560 / max(right - left, top - bottom)
            for (x, y), (sx, sy) in zip(points, actual, strict=True):
                assert abs((sx - actual[0][0]) - (x - points[0][0]) * scale) <= 1.01, char
                assert abs((sy - actual[0][1]) - (y - points[0][1]) * scale) <= 1.01, char

        family = font["name"].getDebugName(1)
        assert family == "Flume File Icons"
        assert config.read_text().splitlines() == [
            f"font-codepoint-map = U+{point:X}={family}" for point in sorted(expected)
        ]


if __name__ == "__main__":
    check(*(Path(arg) for arg in sys.argv[1:]))
