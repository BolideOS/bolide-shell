#!/usr/bin/env python3
"""Makes src/watchfaces-img/horizon-digits.ttf, the digits of watchface 029.

Every digit is one round-ended pen stroke along a box with rounded corners. The
font has the digits, a colon and nothing else. A pixel size of N draws digits
that are N pixels high.

Needs: fonttools, skia-pathops.
"""
from pathlib import Path

import pathops
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen

HEIGHT, WIDTH, STROKE = 1000, 630, 150
CORNER = 95    # of the middle of the stroke
GAP = 96       # between two characters
OUT = Path(__file__).resolve().parents[2] / "src/watchfaces-img/horizon-digits.ttf"

L, R = STROKE / 2, WIDTH - STROKE / 2
B, M, T = STROKE / 2, HEIGHT / 2, HEIGHT - STROKE / 2
ONE = 300
BOX = [(L, M), (L, T), (R, T), (R, B), (L, B), (L, M)]

DIGITS = {
    "zero": [BOX],
    "one": [[(L, T), (ONE, T), (ONE, B)]],
    "two": [[(L, T), (R, T), (R, M), (L, M), (L, B), (R, B)]],
    "three": [[(L, T), (R, T), (R, B), (L, B)], [(L + 60, M), (R, M)]],
    "four": [[(L, T), (L, M), (R, M)], [(R, T), (R, B)]],
    "five": [[(R, T), (L, T), (L, M), (R, M), (R, B), (L, B)]],
    "six": [[(R, T), (L, T), (L, B), (R, B), (R, M), (L, M)]],
    "seven": [[(L, T), (R, T), (R, B)]],
    "eight": [BOX, [(L, M), (R, M)]],
    "nine": [[(R, M), (L, M), (L, T), (R, T), (R, B), (L, B)]],
}


def toward(a, b, distance):
    length = abs(b[0] - a[0]) + abs(b[1] - a[1])
    return tuple(p + (q - p) * distance / length for p, q in zip(a, b))


def stroke(points):
    path = pathops.Path()
    pen = path.getPen()
    pen.moveTo(points[0])
    for before, corner, after in zip(points, points[1:], points[2:]):
        start, end = toward(corner, before, CORNER), toward(corner, after, CORNER)
        pen.lineTo(start)
        k = 0.5523 * CORNER
        pen.curveTo(toward(start, corner, k), toward(end, corner, k), end)
    pen.lineTo(points[-1])
    pen.endPath()
    path.stroke(STROKE, pathops.LineCap.ROUND_CAP, pathops.LineJoin.ROUND_JOIN, 4)
    return path


def dot(y):
    path = pathops.Path()
    pen = path.getPen()
    pen.moveTo((L, y))
    pen.lineTo((L + 0.5, y))
    pen.endPath()
    path.stroke(STROKE, pathops.LineCap.ROUND_CAP, pathops.LineJoin.ROUND_JOIN, 4)
    return path


def glyph(paths, offset):
    joined = pathops.Path()
    for path in paths:
        joined.addPath(path)
    joined.convertConicsToQuads(0.5)
    joined.simplify(fix_winding=True, keep_starting_points=False)
    target = TTGlyphPen(None)
    joined.draw(TransformPen(Cu2QuPen(target, 0.5), (1, 0, 0, 1, offset, 0)))
    return target.glyph(), round(joined.bounds[2])


def main():
    glyphs = {".notdef": TTGlyphPen(None).glyph(), "space": TTGlyphPen(None).glyph()}
    advance = {".notdef": (WIDTH, 0), "space": (WIDTH // 2, 0)}
    for name, lines in DIGITS.items():
        glyphs[name], width = glyph([stroke(line) for line in lines], GAP / 2)
        advance[name] = (width + GAP, 0)
    glyphs["colon"], width = glyph([dot(270), dot(730)], GAP / 2)
    advance["colon"] = (width + GAP, 0)

    font = FontBuilder(HEIGHT, isTTF=True)
    font.setupGlyphOrder(list(glyphs))
    font.setupCharacterMap(
        {ord(str(i)): name for i, name in enumerate(DIGITS)}
        | {ord(":"): "colon", ord(" "): "space"})
    font.setupGlyf(glyphs)
    table = font.font["glyf"]
    font.setupHorizontalMetrics(
        {name: (width, getattr(table[name], "xMin", 0) or 0)
         for name, (width, _) in advance.items()})
    font.setupHorizontalHeader(ascent=HEIGHT, descent=0)
    font.setupNameTable({"familyName": "Horizon Digits", "styleName": "Regular"})
    font.setupOS2(sTypoAscender=HEIGHT, sTypoDescender=0, sTypoLineGap=0,
                  usWinAscent=HEIGHT, usWinDescent=0)
    font.setupPost()
    # The same input always makes the same file.
    font.font["head"].created = font.font["head"].modified = 0
    font.font.recalcTimestamp = False
    font.save(OUT)
    print(OUT, OUT.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
