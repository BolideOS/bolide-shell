#!/usr/bin/env python3
"""Renders the static artwork of watchface 022-gshock-lcd.

Everything 3D about the face (bezel, lugs, recessed LCD windows, gauge
housings, hands, needle and their shadows) is shaded here from signed
distance fields with one light from the upper left, then written as small
images. The watch only composites these textures; it never blurs or shades
anything at run time and nothing animates.

Run from anywhere:  python3 generate_gshock_lcd.py
Needs: pycairo, numpy, scipy, Pillow.

LAYOUT below is mirrored by the readonly properties at the top of
src/watchfaces/022-gshock-lcd.qml. Change both together.
"""
import math
import os

import cairo
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

S = 1024          # working size, halved on output for clean antialiasing
OUT = S // 2
HERE = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.normpath(os.path.join(HERE, "..", "..", "src", "watchfaces-img"))

# Face-diameter units, origin top left.
LAYOUT = {
    "chart": [(0.28, 0.20), (0.72, 0.20), (0.79, 0.255), (0.79, 0.375),
              (0.21, 0.375), (0.21, 0.255)],
    "steps": (0.585, 0.445, 0.865, 0.555),   # x0, y0, x1, y1
    "hr": (0.655, 0.625, 0.805, 0.755),
    "battery": (0.285, 0.49, 0.145),         # cx, cy, housing radius
    "weather": (0.5, 0.745, 0.145),
    "radar": (0.255, 0.725, 0.068),
    "needle_span": 135.0,                    # degrees either side of 12
}

BOLT = [(0.010, 0.020), (-0.012, 0.067), (-0.001, 0.067), (-0.006, 0.100),
        (0.016, 0.052), (0.004, 0.052)]    # relative to the battery dial centre
ORANGE = np.array([1.0, 0.47, 0.07])
ORANGE_DARK = np.array([0.74, 0.26, 0.03])
GRAPHITE = np.array([0.17, 0.18, 0.20])
LIGHT = np.array([-0.52, -0.68, 0.52])
LIGHT /= np.linalg.norm(LIGHT)

yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
xx += 0.5
yy += 0.5


def u(v):
    return v * S


# ---------------------------------------------------------------- plumbing
def surface(n=S):
    return cairo.ImageSurface(cairo.FORMAT_ARGB32, n, n)


def context(surf):
    c = cairo.Context(surf)
    c.set_antialias(cairo.ANTIALIAS_BEST)
    return c


def rgba_of(surf):
    surf.flush()
    n = surf.get_width()
    raw = np.ndarray((n, n, 4), np.uint8, buffer=surf.get_data())
    raw = raw.astype(np.float32) / 255.0
    return np.stack([raw[..., 2], raw[..., 1], raw[..., 0], raw[..., 3]], -1)


def mask_from(draw):
    surf = surface()
    c = context(surf)
    c.set_source_rgba(1, 1, 1, 1)
    draw(c)
    return rgba_of(surf)[..., 3]


def unpremul(rgba):
    a = np.maximum(rgba[..., 3:4], 1e-6)
    out = np.concatenate([np.clip(rgba[..., :3] / a, 0, 1), rgba[..., 3:4]], -1)
    return (out * 255 + 0.5).astype(np.uint8)


class Canvas:
    """Premultiplied float RGBA, composited with the over operator."""

    def __init__(self, opaque_black=True):
        self.px = np.zeros((S, S, 4), np.float32)
        if opaque_black:
            self.px[..., 3] = 1.0

    def over(self, layer):
        self.px = layer + self.px * (1.0 - layer[..., 3:4])

    def paint(self, mask, color, alpha=1.0):
        a = (mask * alpha)[..., None].astype(np.float32)
        rgb = np.asarray(color, np.float32)
        if rgb.ndim == 1:
            rgb = np.broadcast_to(rgb, (S, S, 3))
        self.over(np.concatenate([rgb * a, a], -1).astype(np.float32))

    def shadow(self, mask, dx, dy, blur, alpha):
        m = ndi.shift(mask, (dy, dx), order=1, mode="constant")
        m = ndi.gaussian_filter(m, blur)
        self.paint(np.clip(m, 0, 1), (0, 0, 0), alpha)

    def cairo_layer(self, draw):
        surf = surface()
        draw(context(surf))
        self.over(rgba_of(surf))

    def rgb8(self):
        a = np.maximum(self.px[..., 3:4], 1e-6)
        return (np.clip(self.px[..., :3] / a, 0, 1) * 255 + 0.5).astype(np.uint8)


def shade(mask, width, sign=1.0, k=1.0, soft=2.0):
    """Lambert shading relative to a flat surface, from a rounded bevel that
    rises (sign=1) or sinks (sign=-1) over `width` pixels from the edge."""
    d = ndi.distance_transform_edt(mask > 0.5)
    t = np.clip(d / width, 0, 1)
    h = ndi.gaussian_filter(width * (1 - (1 - t) ** 2), soft) * sign
    gy, gx = np.gradient(h)
    nx, ny, nz = -k * gx, -k * gy, np.ones_like(gx)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    return (nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]) / norm - LIGHT[2]


def lit(base, rel, gain=0.9, spec=0.0):
    base = np.asarray(base, np.float32)
    if base.ndim == 1:
        base = np.broadcast_to(base, rel.shape + (3,))
    out = base * (1 + gain * rel)[..., None]
    out = out + spec * (np.maximum(rel, 0) ** 2)[..., None]
    return np.clip(out, 0, 1)


def vgrad(y0, y1, c0, c1):
    t = np.clip((yy - y0) / (y1 - y0), 0, 1)[..., None]
    return np.asarray(c0, np.float32) * (1 - t) + np.asarray(c1, np.float32) * t


def rounded_poly(c, pts, r):
    n = len(pts)
    first = True
    for i in range(n):
        p, v, q = np.array(pts[i - 1]), np.array(pts[i]), np.array(pts[(i + 1) % n])
        a = v + (p - v) / np.linalg.norm(p - v) * r
        b = v + (q - v) / np.linalg.norm(q - v) * r
        if first:
            c.move_to(*a)
            first = False
        else:
            c.line_to(*a)
        c.curve_to(v[0], v[1], v[0], v[1], b[0], b[1])
    c.close_path()


def rect_poly(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def polar_from_up(cx, cy):
    dx, dy = xx - cx, yy - cy
    return np.hypot(dx, dy), np.arctan2(dx, -dy), dx, dy


def disc_path(cx, cy, r):
    def draw(c):
        c.arc(cx, cy, r, 0, 2 * math.pi)
        c.fill()
    return draw


# ----------------------------------------------------------- raised / sunk
def raised(cv, mask, base, bevel, gain=0.9, spec=0.12, shadow=(10, 14, 10, 0.65)):
    if shadow:
        cv.shadow(mask, *shadow)
    cv.paint(mask, lit(base, shade(mask, bevel, 1.0), gain, spec))


def lcd_window(cv, pts, radius, frame=14):
    """A raised dark frame around a recessed cyan LCD with an inner shadow."""
    def glass_path(c):
        rounded_poly(c, pts, radius)
        c.fill()
    glass = mask_from(glass_path)

    def grown(c):
        rounded_poly(c, pts, radius)
        c.fill_preserve()
        c.set_line_width(frame * 2)
        c.set_line_join(cairo.LINE_JOIN_ROUND)
        c.stroke()
    raised(cv, mask_from(grown), GRAPHITE * 1.6, 10, 0.9, 0.14, (9, 14, 10, 0.7))
    base = vgrad(0, S, (0.46, 0.90, 0.89), (0.22, 0.66, 0.71))
    cv.paint(glass, lit(base, shade(glass, 9, -1.0), 0.8))
    inner = glass * (1 - ndi.gaussian_filter(
        ndi.shift(glass, (22, 17), order=1, mode="constant"), 15))
    cv.paint(np.clip(inner, 0, 1), (0.0, 0.12, 0.18), 0.55)
    ys = np.where(glass.max(axis=1) > 0.5)[0]
    top, height = ys.min(), ys.max() - ys.min()
    cv.paint(glass * np.clip(1 - (yy - top) / (0.45 * height), 0, 1), (1, 1, 1), 0.10)


# ---------------------------------------------------------------- the face
def bezel_and_dial(cv):
    r, th, dx, dy = polar_from_up(S / 2, S / 2)
    r = r / S
    prof = [(0.397, 0.0), (0.402, 0.012), (0.408, 0.022), (0.415, 0.020),
            (0.425, 0.008), (0.440, 0.008), (0.455, 0.012), (0.468, 0.020),
            (0.480, 0.020), (0.490, 0.017), (0.496, 0.010), (0.500, 0.0)]
    rt = np.linspace(0.38, 0.51, 4000)
    ht = np.interp(rt, [p[0] for p in prof], [p[1] for p in prof])
    st = ndi.gaussian_filter(np.gradient(ht, rt), 6)
    slope = np.interp(r, rt, st).astype(np.float32)
    rx, ry = dx / (r * S + 1e-6), dy / (r * S + 1e-6)
    nx, ny, nz = -0.75 * slope * rx, -0.75 * slope * ry, np.ones_like(slope)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    rel = (nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]) / norm - LIGHT[2]
    knurl = 1 + 0.10 * np.sin(th * 240) * ((r > 0.426) & (r < 0.454))
    rng = np.random.default_rng(7)
    brushed = 1 + 0.035 * rng.standard_normal((S, S)).astype(np.float32)
    bz = lit(GRAPHITE * 1.7, rel, 1.0, 0.30) * (knurl * brushed)[..., None]
    in_bezel = np.clip((0.5 - r) * S, 0, 1) * np.clip((r - 0.397) * S, 0, 1)

    # dial plate: carbon weave, a soft hot spot and the bezel's cast shadow
    weave = np.sin((xx + yy) * 2 * math.pi / 9) * np.sin((xx - yy) * 2 * math.pi / 9)
    plate = (0.050 + 0.014 * weave + 0.035 * np.clip(1 - r / 0.4, 0, 1))[..., None] \
        * np.array([1.0, 1.05, 1.12], np.float32)
    toward = np.maximum(0, -(rx * LIGHT[0] + ry * LIGHT[1])
                        / np.hypot(LIGHT[0], LIGHT[1]))
    cast = 1 - 0.65 * toward * np.exp(-(0.397 - r) / 0.016)
    plate = plate * np.clip(cast, 0, 1)[..., None]
    cv.paint(np.clip((0.4 - r) * S, 0, 1), np.clip(plate, 0, 1))
    cv.paint(in_bezel, bz)

    def ticks(c):
        c.translate(S / 2, S / 2)
        for i in range(60):
            c.save()
            c.rotate(i * math.pi / 30)
            if i % 5 == 0:
                c.set_source_rgb(*ORANGE)
                c.rectangle(-u(0.0045), -u(0.392), u(0.009), u(0.022))
            else:
                c.set_source_rgb(0.62, 0.64, 0.68)
                c.rectangle(-u(0.0018), -u(0.392), u(0.0036), u(0.010))
            c.fill()
            c.restore()
    cv.cairo_layer(ticks)

    def marks(c):
        c.translate(S / 2, S / 2)
        c.set_source_rgb(*ORANGE)
        for i in range(12):
            if i % 3 == 0:
                continue
            c.save()
            c.rotate(i * math.pi / 6)
            c.rectangle(-u(0.0055), -u(0.446), u(0.011), u(0.024))
            c.fill()
            c.restore()
        c.set_source_rgb(0.74, 0.76, 0.80)
        for side in (-1, 1):
            for k in range(-4, 5):
                a = math.radians(90 + k * 6.5) * side
                c.arc(u(0.4825) * math.sin(a), -u(0.4825) * math.cos(a),
                      u(0.0042), 0, 2 * math.pi)
                c.fill()
    cv.cairo_layer(marks)


def lugs(cv):
    for i in range(4):
        ang = i * math.pi / 2

        def lug(c, ang=ang):
            c.translate(S / 2, S / 2)
            c.rotate(ang)
            rounded_poly(c, [(-u(0.050), -u(0.404)), (u(0.050), -u(0.404)),
                             (u(0.062), -u(0.497)), (-u(0.062), -u(0.497))],
                         u(0.010))
            c.fill()
        raised(cv, mask_from(lug), GRAPHITE * 1.2, 12, 1.0, 0.22, (10, 16, 11, 0.7))

        def groove(c, ang=ang):
            c.translate(S / 2, S / 2)
            c.rotate(ang)
            c.rectangle(-u(0.030), -u(0.440), u(0.060), u(0.014))
            c.fill()
        if i in (1, 3):
            cv.paint(mask_from(groove), ORANGE, 0.95)
        else:
            cv.paint(mask_from(groove), (0.03, 0.03, 0.035), 0.8)

    def wings(c):
        c.translate(S / 2, S / 2 - u(0.462))
        c.set_source_rgba(0.80, 0.82, 0.86, 0.95)
        for side in (-1, 1):
            c.move_to(side * u(0.004), u(0.006))
            c.line_to(side * u(0.040), -u(0.006))
            c.line_to(side * u(0.030), u(0.003))
            c.line_to(side * u(0.012), u(0.016))
            c.close_path()
            c.fill()
        c.set_source_rgba(1.0, 0.47, 0.07, 1)
        c.move_to(0, -u(0.012))
        c.line_to(u(0.008), u(0.008))
        c.line_to(-u(0.008), u(0.008))
        c.close_path()
        c.fill()
    cv.cairo_layer(wings)


def curved_label(c, text, angle_deg, radius, size, rgb):
    c.select_font_face("DejaVu Sans Condensed", cairo.FONT_SLANT_NORMAL,
                       cairo.FONT_WEIGHT_BOLD)
    c.set_font_size(size)
    widths = [c.text_extents(ch).x_advance + size * 0.12 for ch in text]
    total = sum(widths)
    top = math.cos(math.radians(angle_deg)) > 0
    step = 1 if top else -1
    pos = -total / 2 if top else total / 2
    c.set_source_rgb(*rgb)
    for ch, w in zip(text, widths):
        mid = pos + step * w / 2
        a = math.radians(angle_deg) + mid / radius
        c.save()
        c.translate(S / 2 + radius * math.sin(a), S / 2 - radius * math.cos(a))
        c.rotate(a if top else a + math.pi)
        c.move_to(-c.text_extents(ch).x_advance / 2, size * 0.36)
        c.show_text(ch)
        c.restore()
        pos += step * w


def bezel_text(cv):
    def draw(c):
        r = u(0.4385)
        ink = (0.86, 0.87, 0.90)
        curved_label(c, "STEP", -45, r, u(0.030), ink)
        curved_label(c, "12H", 45, r, u(0.030), ink)
        curved_label(c, "SCAN", -135, r, u(0.030), ink)
        curved_label(c, "PULSE", 135, r, u(0.030), ink)
    cv.cairo_layer(draw)


def tiny_label(cv, text, x, y, size, rgb):
    def draw(c):
        c.select_font_face("DejaVu Sans Condensed", cairo.FONT_SLANT_NORMAL,
                           cairo.FONT_WEIGHT_BOLD)
        c.set_font_size(size)
        c.move_to(u(x) - c.text_extents(text).x_advance / 2, u(y))
        c.set_source_rgb(*rgb)
        c.show_text(text)
    cv.cairo_layer(draw)


def panels(cv):
    scaled = [(u(x), u(y)) for x, y in LAYOUT["chart"]]
    lcd_window(cv, scaled, u(0.014))
    for key in ("steps", "hr"):
        x0, y0, x1, y1 = LAYOUT[key]
        lcd_window(cv, [(u(x), u(y)) for x, y in rect_poly(x0, y0, x1, y1)], u(0.016))
    sx0, sy0, sx1, sy1 = LAYOUT["steps"]
    tiny_label(cv, "STEPS", sx1 - 0.075, sy0 - 0.021, u(0.030), (1.0, 0.55, 0.16))


def ring_arc(c, cx, cy, r, a0, a1, width):
    c.new_path()
    c.arc(cx, cy, r, math.radians(a0 - 90), math.radians(a1 - 90))
    c.set_line_width(width)
    c.set_line_cap(cairo.LINE_CAP_BUTT)
    c.stroke()


def battery_gauge(cv):
    cx, cy, rr = (u(v) for v in LAYOUT["battery"])
    span = LAYOUT["needle_span"]
    raised(cv, mask_from(disc_path(cx, cy, rr)), GRAPHITE * 1.3, 14, 1.0, 0.2,
           (12, 18, 12, 0.75))
    ring = mask_from(lambda c: ring_arc(c, cx, cy, rr * 0.885, -span, span, rr * 0.16))
    cv.paint(ring, lit(ORANGE_DARK * 1.1, shade(ring, 9, 1.0), 1.1, 0.35))
    low = mask_from(lambda c: ring_arc(c, cx, cy, rr * 0.885, -span,
                                       -span + 0.2 * 2 * span, rr * 0.16))
    cv.paint(low, lit(np.array([0.93, 0.12, 0.30]), shade(low, 9, 1.0), 1.1, 0.35))
    face = mask_from(disc_path(cx, cy, rr * 0.77))
    cv.paint(face, lit(vgrad(cy - rr, cy + rr, (0.13, 0.135, 0.15), (0.05, 0.052, 0.058)),
                       shade(face, 8, -1.0), 0.9))

    def dial(c):
        c.translate(cx, cy)
        for i in range(51):
            v = i * 2
            a = math.radians(-span + span * 2 * v / 100)
            major = v % 20 == 0
            r0 = rr * (0.62 if major else 0.67)
            c.set_source_rgb(*((0.86, 0.87, 0.90) if major else (0.5, 0.52, 0.56)))
            c.set_line_width(u(0.0045) if major else u(0.0025))
            c.move_to(r0 * math.sin(a), -r0 * math.cos(a))
            c.line_to(rr * 0.72 * math.sin(a), -rr * 0.72 * math.cos(a))
            c.stroke()
        c.select_font_face("DejaVu Sans Condensed", cairo.FONT_SLANT_NORMAL,
                           cairo.FONT_WEIGHT_BOLD)
        c.set_font_size(u(0.027))
        c.set_source_rgb(0.80, 0.82, 0.86)
        for v in (20, 40, 60, 80):
            a = math.radians(-span + span * 2 * v / 100)
            ext = c.text_extents(str(v))
            rad = rr * 0.47
            c.move_to(rad * math.sin(a) - ext.x_advance / 2,
                      -rad * math.cos(a) + ext.height / 2)
            c.show_text(str(v))
        # lightning bolt: dim here, lit by the face while the cable is attached
        c.set_source_rgba(1.0, 0.47, 0.07, 0.55)
        c.move_to(u(BOLT[0][0]), u(BOLT[0][1]))
        for bx, by in BOLT[1:]:
            c.line_to(u(bx), u(by))
        c.close_path()
        c.fill()
    cv.cairo_layer(dial)


def weather_gauge(cv):
    cx, cy, rr = (u(v) for v in LAYOUT["weather"])
    raised(cv, mask_from(disc_path(cx, cy, rr)), GRAPHITE * 1.3, 14, 1.0, 0.2,
           (12, 18, 12, 0.75))
    r, th, dx, dy = polar_from_up(cx, cy)
    rn = r / rr
    band = ((rn > 0.66) & (rn < 0.96)).astype(np.float32)
    groove = 0.5 + 0.5 * np.sin(rn * 2 * math.pi * 11)
    cv.paint(band, (0.0, 0.0, 0.0), 0.35 * groove)
    cv.paint(band, (0.75, 0.77, 0.82), 0.10 * (1 - groove))
    face = mask_from(disc_path(cx, cy, rr * 0.62))
    cv.paint(face, lit(vgrad(cy - rr, cy + rr, (0.10, 0.11, 0.13), (0.03, 0.035, 0.04)),
                       shade(face, 10, -1.0), 0.9))

    def dial(c):
        c.translate(cx, cy)
        for i in range(60):
            a = i * math.pi / 30
            major = i % 5 == 0
            c.set_source_rgb(*(ORANGE if major else (0.55, 0.58, 0.62)))
            c.set_line_width(u(0.0035) if major else u(0.002))
            r0 = rr * (0.80 if major else 0.85)
            c.move_to(r0 * math.sin(a), -r0 * math.cos(a))
            c.line_to(rr * 0.90 * math.sin(a), -rr * 0.90 * math.cos(a))
            c.stroke()
    cv.cairo_layer(dial)


def radar(cv):
    cx, cy, rr = (u(v) for v in LAYOUT["radar"])
    raised(cv, mask_from(disc_path(cx, cy, rr)), GRAPHITE * 1.3, 12, 1.0, 0.2,
           (10, 14, 10, 0.75))
    scope = mask_from(disc_path(cx, cy, rr * 0.80))
    cv.paint(scope, lit(np.array([0.012, 0.075, 0.085]), shade(scope, 8, -1.0), 0.9))
    r, th, dx, dy = polar_from_up(cx, cy)
    rn = r / (rr * 0.80)
    cyan = np.array([0.35, 0.95, 0.95], np.float32)
    delta = np.mod(math.radians(40) - th, 2 * math.pi)
    sweep = np.clip(1 - delta / 1.25, 0, 1) ** 1.6 * (rn < 1)
    cv.paint(sweep * np.clip((1 - rn) * 40, 0, 1), cyan, 0.55)
    rings = sum(np.exp(-((rn - f) * rr * 0.80 / 2.2) ** 2) for f in (0.33, 0.66, 0.98))
    cv.paint(np.clip(rings, 0, 1) * (rn < 1.02), cyan, 0.38)
    cross = np.exp(-(dx / 2.0) ** 2) + np.exp(-(dy / 2.0) ** 2)
    cv.paint(np.clip(cross, 0, 1) * (rn < 1), cyan, 0.22)
    spot = np.zeros((S, S), np.float32)
    for ang, rad in ((12, 0.55), (62, 0.30), (118, 0.72), (205, 0.46), (298, 0.64)):
        a = math.radians(ang)
        bx, by = cx + rad * rr * 0.80 * math.sin(a), cy - rad * rr * 0.80 * math.cos(a)
        spot += np.exp(-((xx - bx) ** 2 + (yy - by) ** 2) / (2 * u(0.0042) ** 2))
    cv.paint(np.clip(glow_of(spot) * 2.2, 0, 1), (1.0, 0.5, 0.15), 0.45)
    cv.paint(np.clip(spot, 0, 1), (1.0, 0.62, 0.22), 0.95)

    def rim(c):
        c.translate(cx, cy)
        for i in range(36):
            a = i * math.pi / 18
            c.set_source_rgb(*(ORANGE if i % 9 == 0 else (0.62, 0.65, 0.70)))
            c.set_line_width(u(0.003) if i % 9 == 0 else u(0.0018))
            c.move_to(rr * 0.86 * math.sin(a), -rr * 0.86 * math.cos(a))
            c.line_to(rr * 0.95 * math.sin(a), -rr * 0.95 * math.cos(a))
            c.stroke()
    cv.cairo_layer(rim)


def glow_of(a):
    return ndi.gaussian_filter(a, u(0.006))


def render_face():
    cv = Canvas()
    bezel_and_dial(cv)
    battery_gauge(cv)
    weather_gauge(cv)
    radar(cv)
    panels(cv)
    lugs(cv)
    bezel_text(cv)
    face = Image.fromarray(cv.rgb8(), "RGB").resize((OUT, OUT), Image.LANCZOS)
    face.save(os.path.join(IMG, "gshock-lcd-face.jpg"), quality=92, optimize=True,
              subsampling=0)


# ------------------------------------------------------- moving parts
def blade(c, tip, half, light, dark, edge):
    """A two-facet blade around the centre axis: lit left half, shaded right
    half, dark outline. `half` lists the right-hand outline from top to tail."""
    tail = half[-1][1]
    right = [tip] + half + [(0, tail)]
    left = [tip] + [(-x, y) for x, y in half] + [(0, tail)]

    def poly(points):
        c.move_to(u(points[0][0]), u(points[0][1]))
        for p in points[1:]:
            c.line_to(u(p[0]), u(p[1]))
        c.close_path()
    c.set_source_rgb(*light)
    poly(left)
    c.fill()
    c.set_source_rgb(*dark)
    poly(right)
    c.fill()
    outline = [tip] + half + [(-x, y) for x, y in reversed(half)]
    c.set_source_rgba(*edge, 0.95)
    c.set_line_width(u(0.0035))
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    poly(outline)
    c.stroke()


def save_pair(crop, name, size, blur):
    img = Image.fromarray(unpremul(crop), "RGBA").resize(size, Image.LANCZOS)
    img.save(os.path.join(IMG, f"gshock-{name}.png"), optimize=True)
    shadow = np.zeros(crop.shape[:2] + (4,), np.float32)
    shadow[..., 3] = np.clip(ndi.gaussian_filter(crop[..., 3], blur) * 1.5, 0, 1) * 0.6
    Image.fromarray((shadow * 255).astype(np.uint8), "RGBA").resize(size, Image.LANCZOS) \
        .save(os.path.join(IMG, f"gshock-{name}-shadow.png"), optimize=True)


def render_hands():
    shapes = {
        "hour": (-0.290, [(0.032, -0.205), (0.038, -0.030), (0.028, 0.075)],
                 (-0.200, -0.040)),
        "minute": (-0.420, [(0.018, -0.330), (0.023, -0.040), (0.017, 0.090)],
                   (-0.310, -0.050)),
    }
    half = 72
    for name, (tip, outline, slot) in shapes.items():
        surf = surface()
        c = context(surf)
        c.translate(S / 2, S / 2)
        blade(c, (0, tip), outline, (1.0, 0.58, 0.20), (0.78, 0.30, 0.04),
              (0.02, 0.02, 0.025))
        c.set_source_rgba(0.02, 0.02, 0.03, 0.9)
        c.rectangle(-u(0.0035), u(slot[0]), u(0.007), u(slot[1] - slot[0]))
        c.fill()
        crop = rgba_of(surf)[:, S // 2 - half:S // 2 + half]
        save_pair(crop, name, (half, OUT), 5)


def render_needle():
    surf = surface()
    c = context(surf)
    c.translate(S / 2, S / 2)
    blade(c, (0, -0.098), [(0.0105, -0.020), (0.012, 0.030)],
          (0.93, 0.94, 0.96), (0.58, 0.60, 0.66), (0.02, 0.02, 0.025))
    c.set_source_rgb(*ORANGE)
    c.move_to(0, -u(0.098))
    c.line_to(u(0.0105), -u(0.020))
    c.line_to(u(0.004), -u(0.060))
    c.line_to(-u(0.004), -u(0.060))
    c.line_to(-u(0.0105), -u(0.020))
    c.close_path()
    c.fill()
    hw, hh = 32, 160
    crop = rgba_of(surf)[S // 2 - hh:S // 2 + hh, S // 2 - hw:S // 2 + hw]
    save_pair(crop, "needle", (hw, hh), 4)


def render_overlay():
    """Hub caps that sit above the hands and the needle."""
    cv = Canvas(opaque_black=False)

    def cap(cx, cy, r):
        ring = mask_from(disc_path(cx, cy, r * 1.32))
        cv.shadow(ring, 5, 8, 7, 0.65)
        cv.paint(ring, lit(GRAPHITE * 1.3, shade(ring, 6, 1.0), 1.0, 0.2))

        def dome(c):
            g = cairo.RadialGradient(cx - r * 0.35, cy - r * 0.4, r * 0.1, cx, cy, r)
            g.add_color_stop_rgb(0, 0.98, 0.98, 1.0)
            g.add_color_stop_rgb(0.5, 0.62, 0.64, 0.70)
            g.add_color_stop_rgb(1, 0.20, 0.21, 0.24)
            c.set_source(g)
            c.arc(cx, cy, r, 0, 2 * math.pi)
            c.fill()
        cv.cairo_layer(dome)
    cap(S / 2, S / 2, u(0.030))
    cap(u(LAYOUT["battery"][0]), u(LAYOUT["battery"][1]), u(0.0155))

    def pin(c):
        c.set_source_rgb(0.04, 0.04, 0.05)
        c.arc(S / 2, S / 2, u(0.0075), 0, 2 * math.pi)
        c.fill()
    cv.cairo_layer(pin)
    Image.fromarray(unpremul(cv.px), "RGBA").resize((OUT, OUT), Image.LANCZOS) \
        .save(os.path.join(IMG, "gshock-overlay.png"), optimize=True)


def render_bolt():
    """The charging bolt, lit. It sits exactly over the dim one baked into the
    battery dial; the face shows it while the charger is connected."""
    cx, cy, _ = (u(v) for v in LAYOUT["battery"])
    mx = sum(p[0] for p in BOLT) / len(BOLT)
    my = (min(p[1] for p in BOLT) + max(p[1] for p in BOLT)) / 2
    ox, oy = cx + u(mx), cy + u(my)

    def draw(c):
        c.move_to(ox + u(BOLT[0][0] - mx), oy + u(BOLT[0][1] - my))
        for bx, by in BOLT[1:]:
            c.line_to(ox + u(bx - mx), oy + u(by - my))
        c.close_path()
        c.fill()
    mask = mask_from(draw)
    cv = Canvas(opaque_black=False)
    cv.paint(np.clip(ndi.gaussian_filter(mask, 9) * 2.0, 0, 1), (1.0, 0.45, 0.10), 0.55)
    cv.paint(mask, vgrad(oy - u(0.04), oy + u(0.04), (1.0, 0.86, 0.45), (1.0, 0.50, 0.10)))
    half = 64
    crop = cv.px[int(oy) - half:int(oy) + half, int(ox) - half:int(ox) + half]
    Image.fromarray(unpremul(crop), "RGBA").resize((64, 64), Image.LANCZOS) \
        .save(os.path.join(IMG, "gshock-bolt.png"), optimize=True)
    print("bolt centre (face units): %.4f %.4f, width %.4f" % (ox / S, oy / S, 2 * half / S))


def render_cloud_off():
    """Crossed-out cloud: weather has never been synced or has gone stale."""
    n = 512
    gy, gx = np.mgrid[0:n, 0:n].astype(np.float32)
    gx += 0.5
    gy += 0.5

    def circ(cx, cy, r):
        return np.hypot(gx - cx * n, gy - cy * n) <= r * n
    cloud = (circ(0.30, 0.62, 0.13) | circ(0.48, 0.46, 0.19) | circ(0.68, 0.60, 0.15)
             | ((gx > 0.30 * n) & (gx < 0.68 * n) & (gy > 0.50 * n) & (gy < 0.75 * n)))
    sd = ndi.distance_transform_edt(~cloud) - ndi.distance_transform_edt(cloud)
    w = 0.040 * n
    ring = np.clip(w / 2 - np.abs(sd + w / 2) + 0.5, 0, 1)
    p0, p1 = np.array([0.20, 0.16]) * n, np.array([0.82, 0.88]) * n
    d = p1 - p0
    t = np.clip(((gx - p0[0]) * d[0] + (gy - p0[1]) * d[1]) / (d @ d), 0, 1)
    dist = np.hypot(gx - (p0[0] + t * d[0]), gy - (p0[1] + t * d[1]))
    ring = ring * np.clip((dist - 0.040 * n) / 2 + 0.5, 0, 1)
    slash = np.clip(0.020 * n - dist + 0.5, 0, 1)
    ink = np.maximum(ring, slash)
    alpha = np.maximum(ink, ndi.gaussian_filter(ink, 9) * 0.45)
    grad = np.clip((gy / n - 0.2) / 0.6, 0, 1)[..., None]
    rgb = np.array([1.0, 0.72, 0.30]) * (1 - grad) + np.array([1.0, 0.36, 0.10]) * grad
    out = np.concatenate([rgb, alpha[..., None]], -1)
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA") \
        .resize((256, 256), Image.LANCZOS) \
        .save(os.path.join(IMG, "gshock-cloud-off.png"), optimize=True)


if __name__ == "__main__":
    os.makedirs(IMG, exist_ok=True)
    render_face()
    render_hands()
    render_needle()
    render_overlay()
    render_bolt()
    render_cloud_off()
    print("wrote", IMG)
