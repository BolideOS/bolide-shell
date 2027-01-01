#!/usr/bin/env python3
"""Makes the segment LCD fonts of watchfaces 031 to 035 in src/qml/faces/fonts.

Digits are seven bevelled segments with mitred ends and thin gaps, letters
fourteen. All digits and letters share one advance, so a text of dim "unlit"
segments lines up behind the lit one: '8' under a digit and '~' (all fourteen
segments) under a letter. There are two cuts, a display one with fine gaps and
a small one with wider gaps for sizes under 40 px, each upright and slanted.

A pixel size of N draws digits N pixels high. Icons are at U+E900 onwards.

Needs: fonttools.
"""
import math
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

H = 1000
ADVANCE = 660
OUT = Path(__file__).resolve().parents[2] / "src/qml/faces/fonts"

# name: (digit stroke, letter stroke, gap between segments)
CUTS = {"": (160, 92, 22), " Small": (150, 92, 40)}
SLANT = 0.1

DIGITS = ("abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc",
          "abcdefg", "abcdfg")
# p and q are the halves of the middle bar, h j k the upper and l m n the
# lower inner segments, left to right.
LETTERS = {
    "A": "abcefpq", "B": "abcdjmq", "C": "adef", "D": "abcdjm", "E": "adefpq",
    "F": "aefp", "G": "acdefq", "H": "bcefpq", "I": "adjm", "J": "bcde",
    "K": "efpkn", "L": "def", "M": "bcefhk", "N": "bcefhn", "O": "abcdef",
    "P": "abefpq", "Q": "abcdefn", "R": "abefpqn", "S": "acdfpq", "T": "ajm",
    "U": "bcdef", "V": "eflk", "W": "bcefln", "X": "hkln", "Y": "hkm",
    "Z": "adkl", "~": "abcdefpqhjklmn",
}


def seven(segments, t, gap, width):
    """Segment polygons in a width x H box, y up."""
    d = gap / math.sqrt(2)
    mid, h = H / 2, t / 2

    def horizontal(y, inward):
        return [(d, y), (width - d, y), (width - t - d, y + inward * t),
                (t + d, y + inward * t)]

    def side(right, up):
        shape = [(0, H - d), (t, H - t - d), (t, mid + h + d), (h, mid + d),
                 (0, mid + d)]
        return [(width - x if right else x, y if up else H - y)
                for x, y in shape]

    def bar(x0, x1):
        return [(x0, mid), (x0 + h, mid + h), (x1 - h, mid + h), (x1, mid),
                (x1 - h, mid - h), (x0 + h, mid - h)]

    shapes = {
        "a": horizontal(H, -1), "d": horizontal(0, 1),
        "f": side(False, True), "b": side(True, True),
        "e": side(False, False), "c": side(True, False),
        "g": bar(h + d, width - h - d),
        "p": bar(h + d, width / 2 - d), "q": bar(width / 2 + d, width - h - d),
    }
    return [shapes[s] for s in segments if s in shapes]


def fourteen(segments, t, gap, width):
    d = gap / math.sqrt(2)
    mid, h, cx = H / 2, t / 2, width / 2
    thin = 0.8 * t / 2
    slope = 0.85 * t
    x0, x1 = t + d, cx - thin - d
    y0, y1 = mid + h + d, H - t - d
    shapes = seven(segments, t, gap, width)

    def place(points, mirror_x=False, mirror_y=False):
        return [(width - x if mirror_x else x, H - y if mirror_y else y)
                for x, y in points]

    upright = [(cx - thin, y1), (cx + thin, y1), (cx + thin, mid + thin + d),
               (cx, mid + d), (cx - thin, mid + thin + d)]
    slash = [(x0, y1), (x0 + slope, y1), (x1, y0 + 1.6 * slope), (x1, y0),
             (x1 - slope, y0), (x0, y1 - 1.6 * slope)]
    inner = {
        "j": place(upright), "m": place(upright, mirror_y=True),
        "h": place(slash), "k": place(slash, mirror_x=True),
        "l": place(slash, mirror_y=True),
        "n": place(slash, mirror_x=True, mirror_y=True),
    }
    return shapes + [inner[s] for s in segments if s in inner]


def box(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def disc(cx, cy, r, ry=None, steps=28):
    ry = ry or r
    return [(cx + r * math.cos(2 * math.pi * k / steps),
             cy + ry * math.sin(2 * math.pi * k / steps)) for k in range(steps)]


def stroke(points, width):
    """A thick polyline with round joints."""
    shapes = []
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        length = math.hypot(bx - ax, by - ay)
        nx, ny = (ay - by) / length * width / 2, (bx - ax) / length * width / 2
        shapes.append([(ax + nx, ay + ny), (bx + nx, by + ny),
                       (bx - nx, by - ny), (ax - nx, ay - ny)])
    return shapes + [disc(x, y, width / 2, steps=14) for x, y in points]


def area(points):
    return sum(a[0] * b[1] - b[0] * a[1]
               for a, b in zip(points, points[1:] + points[:1])) / 2


def solid(points):
    return points if area(points) < 0 else points[::-1]


def hole(points):
    return solid(points)[::-1]


def punctuation(char, t, gap):
    """(advance, shapes) of the marks that are not made of segments."""
    d = gap / math.sqrt(2)
    if char == " ":
        return ADVANCE, []
    if char == "-":
        return ADVANCE, seven("g", t, gap, 560)
    if char == ":":
        s = 0.92 * t
        return 300, [box(150 - s / 2, y - s / 2, 150 + s / 2, y + s / 2)
                     for y in (290, 710)]
    if char == ".":
        return 240, [box(120 - t / 2, 0, 120 + t / 2, t)]
    if char == "/":
        return 460, [[(30, 0), (30 + t, 0), (430, H), (430 - t, H)]]
    if char == "%":
        s = 0.9 * t
        ring = []
        for x, y in ((0, H - 2.1 * s), (560 - 2.1 * s, 0)):
            ring += [box(x, y, x + 2.1 * s, y + 2.1 * s),
                     box(x + 0.65 * s, y + 0.65 * s, x + 1.45 * s,
                         y + 1.45 * s)[::-1]]
        bar = [(20, d), (20 + s, d), (540, H - d), (540 - s, H - d)]
        return ADVANCE, [solid(p) if i % 2 == 0 else hole(p)
                         for i, p in enumerate(ring)] + [solid(bar)]
    # Degree sign: a small square ring at the top.
    s = 0.55 * t
    return 420, [solid(box(30, 580, 390, H)), hole(box(30 + s, 580 + s,
                                                        390 - s, H - s))]


def flip(points):
    return [(x, H - y) for x, y in points]


def cloud(dx=0, dy=0, k=1.0):
    parts = [disc(330, 580, 200), disc(580, 500, 260), disc(790, 620, 170),
             box(330, 580, 790, 790), disc(190, 650, 140)]
    return [[(dx + x * k, dy + y * k) for x, y in p] for p in parts]


def sun(cx, cy, r, w):
    shapes = [disc(cx, cy, r)]
    for i in range(8):
        a = math.pi * i / 4
        shapes += stroke([(cx + (r + 1.1 * w) * math.cos(a),
                           cy + (r + 1.1 * w) * math.sin(a)),
                          (cx + (r + 2.4 * w) * math.cos(a),
                           cy + (r + 2.4 * w) * math.sin(a))], w)
    return shapes


def icons():
    """(ink, holes) of each icon, drawn in a 1000 x 1000 box with y down."""
    fir = [[(500, 0), (720, 290), (280, 290)],
           [(390, 325), (610, 325), (810, 590), (190, 590)],
           [(300, 625), (700, 625), (910, 870), (90, 870)],
           box(420, 905, 580, 1000)]

    flake = []
    for i in range(6):
        a = math.pi * i / 3
        ux, uy = math.cos(a), math.sin(a)

        def at(r, off=0):
            return (500 + r * ux - off * uy, 500 + r * uy + off * ux)

        flake += stroke([at(0), at(470)], 70)
        flake += stroke([at(400, 130), at(280), at(400, -130)], 60)

    hat = [[(120, 690), (170, 440), (300, 240), (500, 130), (700, 150),
            (850, 260), (930, 430), (860, 450), (740, 340), (630, 310),
            (640, 480), (700, 690)],
           box(90, 730, 750, 880), disc(90, 805, 75), disc(750, 805, 75),
           disc(890, 525, 105)]

    head = [(380, 470), (500, 420), (620, 470), (640, 600), (590, 860),
            (500, 930), (410, 860), (360, 600)]
    deer = [head, [(370, 520), (180, 450), (260, 600), (370, 610)],
            [(630, 520), (820, 450), (740, 600), (630, 610)]]
    for side in (1, -1):
        def m(points):
            return [(500 + side * (x - 500), y) for x, y in points]
        deer += stroke(m([(420, 460), (330, 270), (160, 220), (110, 80)]), 70)
        deer += stroke(m([(330, 270), (330, 40)]), 70)
        deer += stroke(m([(210, 235), (80, 300)]), 60)
    # Eyes and nose are left unlit.
    face = [disc(440, 610, 42), disc(560, 610, 42), disc(500, 820, 62)]

    gift = [box(60, 300, 450, 470), box(550, 300, 940, 470),
            box(120, 520, 450, 980), box(550, 520, 880, 980)]
    for side in (1, -1):
        gift += stroke([(500 + side * 60, 250), (500 + side * 270, 70),
                        (500 + side * 320, 200), (500 + side * 60, 250)], 85)

    heart = [[(500 + 30.5 * 16 * math.sin(t) ** 3,
               440 - 30.5 * (13 * math.cos(t) - 5 * math.cos(2 * t)
                             - 2 * math.cos(3 * t) - math.cos(4 * t)))
              for t in (2 * math.pi * k / 48 for k in range(48))]]

    walker = [disc(560, 110, 105)]
    walker += stroke([(520, 300), (440, 580)], 150)
    walker += stroke([(520, 290), (700, 430), (830, 450)], 90)
    walker += stroke([(500, 300), (340, 380), (280, 520)], 90)
    walker += stroke([(450, 580), (620, 750), (640, 950)], 110)
    walker += stroke([(440, 590), (360, 780), (210, 930)], 110)

    battery = [box(90, 250, 870, 330), box(90, 670, 870, 750),
               box(90, 330, 170, 670), box(790, 330, 870, 670),
               box(870, 400, 950, 600)]
    battery += [box(x, 390, x + 140, 610) for x in (230, 410, 590)]

    thermo = [disc(500, 780, 200), box(405, 100, 595, 700), disc(500, 100, 95)]
    thermo += [box(660, y, 850, y + 60) for y in (150, 320, 490)]
    tube = [box(465, 160, 535, 520)]

    drops = []
    for x in (300, 520, 740):
        drops += stroke([(x + 40, 790), (x - 40, 950)], 90)
    flakes = [disc(x, y, 75, steps=8) for x, y in
              ((290, 860), (520, 940), (750, 860))]
    bolt = [[(560, 640), (350, 850), (480, 850), (390, 1060), (670, 790),
             (520, 790), (650, 640)]]
    fog = [box(x0, y, x1, y + 110) for x0, x1, y in
           ((180, 900, 130), (60, 760, 350), (240, 960, 570), (80, 820, 790))]
    weather = [sun(500, 500, 190, 90),
               sun(680, 300, 130, 65) + cloud(-40, 260, 0.78),
               cloud(0, 60),
               cloud(20, -120, 0.94) + drops,
               cloud(20, -120, 0.94) + flakes,
               cloud(20, -140, 0.94) + bolt,
               fog]
    return ([(fir, []), (flake, []), (hat, []), (deer, face), (gift, []),
             (heart, []), (walker, []), (battery, []), (thermo, tube)]
            + [(ink, []) for ink in weather])


def glyph(shapes, slant):
    pen = TTGlyphPen(None)
    for shape in shapes:
        points = []
        for x, y in shape:
            point = (round(x + slant * (y - H / 2)), round(y))
            if not points or points[-1] != point:
                points.append(point)
        if points[0] == points[-1]:
            points.pop()
        pen.moveTo(points[0])
        for point in points[1:]:
            pen.lineTo(point)
        pen.closePath()
    return pen.glyph()


def centred(shapes, width):
    left = (ADVANCE - width) / 2
    return [solid([(x + left, y) for x, y in s]) for s in shapes]


def build(cut, slant, path, family):
    t, letter_t, gap = CUTS[cut]
    glyphs = {".notdef": TTGlyphPen(None).glyph()}
    advance = {".notdef": ADVANCE}
    cmap = {}

    def add(code, name, width, shapes, lean=slant):
        glyphs[name] = glyph(shapes, lean)
        advance[name] = width
        cmap[code] = name

    for value, segments in enumerate(DIGITS):
        add(0x30 + value, "digit{}".format(value), ADVANCE,
            centred(seven(segments, t, gap, 540), 540))
    for letter, segments in LETTERS.items():
        add(ord(letter), "seg{:02x}".format(ord(letter)), ADVANCE,
            centred(fourteen(segments, letter_t, gap, 590), 590))
    for char in " -:./%\u00b0":
        width, shapes = punctuation(char, t, gap)
        if char == "-":
            shapes = centred(shapes, 560)
        elif char != "\u00b0" and char != "%":
            shapes = [solid(s) for s in shapes]
        if char == "%":
            shapes = [[(x + 50, y) for x, y in s] for s in shapes]
        add(ord(char), "mark{:02x}".format(ord(char)), width, shapes)
    for index, (ink, holes) in enumerate(icons()):
        add(0xE900 + index, "icon{}".format(index), H,
            [solid(flip(s)) for s in ink] + [hole(flip(s)) for s in holes], 0)

    font = FontBuilder(H, isTTF=True)
    font.setupGlyphOrder(list(glyphs))
    font.setupCharacterMap(cmap)
    font.setupGlyf(glyphs)
    table = font.font["glyf"]
    font.setupHorizontalMetrics(
        {name: (width, getattr(table[name], "xMin", 0) or 0)
         for name, width in advance.items()})
    font.setupHorizontalHeader(ascent=H, descent=0)
    font.setupNameTable({"familyName": family, "styleName": "Regular"})
    font.setupOS2(sTypoAscender=H, sTypoDescender=0, sTypoLineGap=0,
                  usWinAscent=H, usWinDescent=0)
    font.setupPost()
    # The same input always makes the same file.
    font.font["head"].created = font.font["head"].modified = 0
    font.font.recalcTimestamp = False
    font.save(path)
    print(path, path.stat().st_size, "bytes")


def main():
    for cut in CUTS:
        for lean, suffix in ((0, ""), (SLANT, " Slant")):
            family = "Segment LCD" + suffix + cut
            name = family.lower().replace(" ", "-") + ".ttf"
            build(cut, lean, OUT / name, family)


if __name__ == "__main__":
    main()
