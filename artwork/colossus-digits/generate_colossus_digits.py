#!/usr/bin/env python3
"""Makes src/watchfaces-img/colossus-digits.ttf, the digits of watchface 030.

Very fat rounded blocks with thin counters, all the same width. Besides the
solid digits the font has a hollow cut for ambient mode and a grown one to put
a dark rim behind a digit, each also in double width for a one-digit hour:

    U+0030 + d   solid        U+E020 + d   double width, solid
    U+E000 + d   hollow       U+E030 + d   double width, hollow
    U+E010 + d   rim          U+E040 + d   double width, rim

For round screens the outer corner of each digit of the 2 x 2 block follows a
circle of radius 0.42 N, which lets the block grow:

    U+E100 + corner * 0x30 + cut * 0x10 + d

with corner 0 top left, 1 top right, 2 bottom left, 3 bottom right and 4 both
top corners of a double width digit, and cut 0 solid, 1 hollow, 2 rim.

A pixel size of N draws digits that are N pixels high and 0.88 N wide.

Needs: fonttools.
"""
import math
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

H, W = 1000, 880
WIDE = 2 * W + 60  # two digits and the space between them
T = 270            # horizontal bars
G = (H - 3 * T) // 2   # slits between them
R = 200            # outer corners
E = 40             # bar ends at a slit
I = 30             # inner corners
HOLLOW = 20
RIM = 14
CIRCLE = 420       # outer corner on round screens
CORNERS = (("left", "top"), ("right", "top"), ("left", "bottom"),
           ("right", "bottom"))
OUT = Path(__file__).resolve().parents[2] / "src/watchfaces-img/colossus-digits.ttf"


def box(x0, y0, x1, y1, r):
    return [(x0, y0, r), (x1, y0, r), (x1, y1, r), (x0, y1, r)]


def digit(value, w):
    """The outline and the counters of a digit, as (x, y, radius) vertices."""
    wide = w > W
    s = 290 * w // W                       # upright strokes
    upper, lower = T, H - T - G            # top edge of the two slits
    top = [(0, 0, R), (w, 0, R)]
    bottom = [(w, H, R), (0, H, R)]

    def right(y):  # a slit opening to the right, walked downwards
        return [(w, y, E), (s, y, G / 2), (s, y + G, G / 2), (w, y + G, E)]

    def left(y):   # a slit opening to the left, walked upwards
        return [(0, y + G, E), (w - s, y + G, G / 2), (w - s, y, G / 2),
                (0, y, E)]

    def slit(y):
        return box(s, y, w - s, y + G, G / 2)

    if value == 0:
        return top + bottom, [box(s, 250, w - s, H - 250, I)]
    if value == 1:
        if wide:
            a, b = w / 2 - 210, w / 2 + 330
            return [(a - 330, 0, T / 2), (b, 0, R), (b, H - T, I),
                    (b + 300, H - T, T / 2), (b + 300, H, T / 2),
                    (a - 300, H, T / 2), (a - 300, H - T, T / 2), (a, H - T, I),
                    (a, T, I), (a - 330, T, T / 2)], []
        return [(150, 0, T / 2), (w, 0, R), (w, H, R), (w - 360, H, R),
                (w - 360, T, I), (150, T, T / 2)], []
    if value == 2:
        return top + right(lower) + bottom + left(upper), []
    if value == 3:
        return top + bottom + left(lower) + left(upper), []
    if value == 4:
        bar, foot = 470, 750
        return [(0, 0, R), (s, 0, E), (s, bar, I), (w - s, bar, I),
                (w - s, 0, E), (w, 0, R), (w, H, R), (w - s, H, 110),
                (w - s, foot, I), (0, foot, 110)], []
    if value == 5:
        return top + right(upper) + bottom + left(lower), []
    if value == 6:
        return top + right(upper) + bottom, [slit(lower)]
    if value == 7:
        k = w / W
        return [(0, 0, R), (w, 0, R), (w, T, 90), (660 * k, H, 110),
                (220 * k, H, 110), (500 * k, T, I), (0, T, 90)], []
    if value == 8:
        return top + bottom, [slit(upper), slit(lower)]
    return top + bottom + left(lower), [slit(upper)]


def area(points):
    return sum(a[0] * b[1] - b[0] * a[1]
               for a, b in zip(points, points[1:] + points[:1])) / 2


def unit(a, b):
    length = math.hypot(b[0] - a[0], b[1] - a[1])
    return (b[0] - a[0]) / length, (b[1] - a[1]) / length


def offset(points, distance):
    """Moves every edge inwards (outwards when distance is negative)."""
    turn = 1 if area(points) > 0 else -1
    result = []
    for i, (x, y, r) in enumerate(points):
        before, after = points[i - 1], points[(i + 1) % len(points)]
        ax, ay = unit(before, (x, y))
        bx, by = unit((x, y), after)
        # The two moved edges meet on the bisector of their inward normals.
        n1 = (-ay * turn, ax * turn)
        n2 = (-by * turn, bx * turn)
        scale = distance / (1 + n1[0] * n2[0] + n1[1] * n2[1])
        convex = (ax * by - ay * bx) * turn > 0
        result.append((x + (n1[0] + n2[0]) * scale,
                       y + (n1[1] + n2[1]) * scale,
                       max(0, r - distance if convex else r + distance)))
    return result


def rounded(points):
    """A polyline of the polygon with every corner rounded."""
    count = len(points)
    corners = []
    for i, (x, y, r) in enumerate(points):
        u = unit((x, y), points[i - 1])
        v = unit((x, y), points[(i + 1) % count])
        angle = math.acos(max(-1, min(1, u[0] * v[0] + u[1] * v[1])))
        corners.append((u, v, angle, r / math.tan(angle / 2)))
    # Neighbouring arcs may not overlap on their shared edge.
    cut = [c[3] for c in corners]
    for i in range(count):
        j = (i + 1) % count
        length = math.hypot(points[j][0] - points[i][0],
                            points[j][1] - points[i][1])
        wanted = corners[i][3] + corners[j][3]
        if wanted > length:
            for k in (i, j):
                cut[k] = min(cut[k], corners[k][3] * length / wanted)
    line = []
    for (x, y, _), (u, v, angle, _), d in zip(points, corners, cut):
        if d < 1:
            line.append((x, y))
            continue
        r = d * math.tan(angle / 2)
        bx, by = u[0] + v[0], u[1] + v[1]
        reach = r / math.sin(angle / 2) / math.hypot(bx, by)
        cx, cy = x + bx * reach, y + by * reach
        start = math.atan2(y + u[1] * d - cy, x + u[0] * d - cx)
        end = math.atan2(y + v[1] * d - cy, x + v[0] * d - cx)
        sweep = (end - start + math.pi) % (2 * math.pi) - math.pi
        steps = max(2, round(abs(sweep) / (math.pi / 2) * 14))
        line += [(cx + r * math.cos(start + sweep * k / steps),
                  cy + r * math.sin(start + sweep * k / steps))
                 for k in range(steps + 1)]
    return line


def wound(points, clockwise):
    """On screen, y downwards: ink runs clockwise, holes the other way."""
    line = rounded(points)
    return line if (area(line) > 0) == clockwise else line[::-1]


def pressed(line, w, corners, radius):
    """Keeps a line inside the circles of the given corners."""
    circles = [(CIRCLE if side == "left" else w - CIRCLE,
                CIRCLE if end == "top" else H - CIRCLE,
                -1 if side == "left" else 1, -1 if end == "top" else 1)
               for side, end in corners]

    def press(x, y):
        for cx, cy, sx, sy in circles:
            far = math.hypot(x - cx, y - cy)
            if (x - cx) * sx > 0 and (y - cy) * sy > 0 and far > radius:
                x, y = cx + (x - cx) * radius / far, cy + (y - cy) * radius / far
        return x, y

    result = []
    for (x0, y0), (x1, y1) in zip(line, line[1:] + line[:1]):
        # Edges that reach into a corner are cut up, so they can bend.
        bends = any(max((x0 - cx) * sx, (x1 - cx) * sx) > 0
                    and max((y0 - cy) * sy, (y1 - cy) * sy) > 0
                    for cx, cy, sx, sy in circles)
        steps = max(1, round(math.hypot(x1 - x0, y1 - y0) / 24)) if bends else 1
        result += [press(x0 + (x1 - x0) * k / steps, y0 + (y1 - y0) * k / steps)
                   for k in range(steps)]
    return result


def contours(value, w, cut, corners=()):
    outline, holes = digit(value, w)

    def edge(points, clockwise, radius):
        line = wound(points, clockwise)
        return pressed(line, w, corners, radius) if corners else line

    if cut == "solid":
        return ([edge(outline, True, CIRCLE)]
                + [wound(h, False) for h in holes])
    if cut == "hollow":
        return ([edge(outline, True, CIRCLE),
                 edge(offset(outline, HOLLOW), False, CIRCLE - HOLLOW)]
                + [wound(offset(h, -HOLLOW), True) for h in holes]
                + [wound(h, False) for h in holes])
    return ([edge(offset(outline, -RIM), True, CIRCLE + RIM)]
            + [wound(offset(h, RIM), False) for h in holes])


def glyph(shapes):
    pen = TTGlyphPen(None)
    for line in shapes:
        points = []
        for x, y in line:
            point = (round(x), H - round(y))
            if not points or points[-1] != point:
                points.append(point)
        if points[0] == points[-1]:
            points.pop()
        pen.moveTo(points[0])
        for point in points[1:]:
            pen.lineTo(point)
        pen.closePath()
    return pen.glyph()


def main():
    glyphs = {".notdef": TTGlyphPen(None).glyph(), "space": TTGlyphPen(None).glyph()}
    advance = {".notdef": W, "space": W}
    cmap = {ord(" "): "space"}
    cuts = (("solid", W, 0x30), ("hollow", W, 0xE000), ("rim", W, 0xE010),
            ("solid", WIDE, 0xE020), ("hollow", WIDE, 0xE030),
            ("rim", WIDE, 0xE040))
    for cut, w, base in cuts:
        for value in range(10):
            name = "{}{}{}".format(cut, "wide" if w > W else "", value)
            glyphs[name] = glyph(contours(value, w, cut))
            advance[name] = w
            cmap[base + value] = name
    round_corners = [(W, (c,)) for c in CORNERS] + [(WIDE, CORNERS[:2])]
    for corner, (w, pressing) in enumerate(round_corners):
        for number, cut in enumerate(("solid", "hollow", "rim")):
            for value in range(10):
                name = "corner{}{}{}".format(corner, cut, value)
                glyphs[name] = glyph(contours(value, w, cut, pressing))
                advance[name] = w
                cmap[0xE100 + corner * 0x30 + number * 0x10 + value] = name

    font = FontBuilder(H, isTTF=True)
    font.setupGlyphOrder(list(glyphs))
    font.setupCharacterMap(cmap)
    font.setupGlyf(glyphs)
    table = font.font["glyf"]
    font.setupHorizontalMetrics(
        {name: (width, getattr(table[name], "xMin", 0) or 0)
         for name, width in advance.items()})
    font.setupHorizontalHeader(ascent=H, descent=0)
    font.setupNameTable({"familyName": "Colossus Digits", "styleName": "Regular"})
    font.setupOS2(sTypoAscender=H, sTypoDescender=0, sTypoLineGap=0,
                  usWinAscent=H, usWinDescent=0)
    font.setupPost()
    # The same input always makes the same file.
    font.font["head"].created = font.font["head"].modified = 0
    font.font.recalcTimestamp = False
    font.save(OUT)
    print(OUT, OUT.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
