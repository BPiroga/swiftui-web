#!/usr/bin/env python3
"""Generate Packages/WebGraphics/Sources/WebGraphics/Text/SystemSymbolDrawings.swift: symbols
drawn for this project where a stroked Lucide icon reads differently from the solid symbol
iOS shows (a filled lock, an open book, a gift with its ribbon) or has no counterpart.
Original drawings made of simple shapes; no SF Symbol outline is copied.

    python3 scripts/symbol-drawings.py

A drawing is a box and layers: fills (even-odd, so a mark inside a disc is a hole) and strokes
with their width. Encoded as the glyph table's ops plus 4 (a layer begins: kind, width; kind 0
strokes, 1 fills).
"""
import math
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "Packages/WebGraphics/Sources/WebGraphics/Text/SystemSymbolDrawings.swift"
K = 0.5522847498


def path(text):
    """M L C Z with absolute coordinates."""
    ops, code = [], {"M": 0, "L": 1, "C": 2, "Z": 3}
    for token in text.replace(",", " ").split():
        ops.append(code[token] if token in code else float(token))
    return ops


def circle(cx, cy, r):
    k = K * r
    return [0, cx + r, cy, 2, cx + r, cy + k, cx + k, cy + r, cx, cy + r, 2, cx - k, cy + r, cx - r, cy + k, cx - r, cy,
            2, cx - r, cy - k, cx - k, cy - r, cx, cy - r, 2, cx + k, cy - r, cx + r, cy - k, cx + r, cy, 3]


def rrect(x, y, w, h, r, bottom=None):
    b = r if bottom is None else bottom
    X, Y, k, q = x + w, y + h, r * (1 - K), b * (1 - K)
    return [0, x + r, y, 1, X - r, y, 2, X - k, y, X, y + k, X, y + r, 1, X, Y - b, 2, X, Y - q, X - q, Y, X - b, Y,
            1, x + b, Y, 2, x + q, Y, x, Y - q, x, Y - b, 1, x, y + r, 2, x, y + k, x + k, y, x + r, y, 3]


def polyline(points, closed=False):
    ops = [0, *points[0]]
    for p in points[1:]:
        ops += [1, *p]
    return ops + ([3] if closed else [])


def arc(cx, cy, r, start, end, steps=10):
    """Points on an arc, degrees, y down."""
    return [(cx + r * math.cos(math.radians(start + (end - start) * i / steps)), cy + r * math.sin(math.radians(start + (end - start) * i / steps))) for i in range(steps + 1)]


def bars(cx, cy, arm, w, turn):
    """A plus (turn 0) or a cross (45) as one polygon, to be a hole."""
    h = w / 2
    pts = [(-h, -arm), (h, -arm), (h, -h), (arm, -h), (arm, h), (h, h), (h, arm), (-h, arm), (-h, h), (-arm, h), (-arm, -h), (-h, -h)]
    a = math.radians(turn)
    return polyline([(cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a)) for x, y in pts], True)


def thick(points, w):
    """An open polyline as a polygon `w` wide, mitred at its corners."""
    left, right = [], []
    n = len(points)
    for i, (x, y) in enumerate(points):
        dirs = []
        for a, b in ((i - 1, i), (i, i + 1)):
            if a >= 0 and b < n:
                dx, dy = points[b][0] - points[a][0], points[b][1] - points[a][1]
                length = math.hypot(dx, dy)
                dirs.append((-dy / length, dx / length))
        nx, ny = sum(d[0] for d in dirs) / len(dirs), sum(d[1] for d in dirs) / len(dirs)
        scale = w / 2 / (nx * nx + ny * ny)
        left.append((x + nx * scale, y + ny * scale))
        right.append((x - nx * scale, y - ny * scale))
    return polyline(left + right[::-1], True)


def runs(points, keep):
    """The parts of a sampled line where `keep` holds."""
    out, current = [], []
    for p in points:
        if keep(*p):
            current.append(p)
        else:
            if len(current) > 1:
                out.append(current)
            current = []
    if len(current) > 1:
        out.append(current)
    return out


def sampled(corners, per=24):
    pts = []
    for a, b in zip(corners, corners[1:]):
        pts += [(a[0] + (b[0] - a[0]) * i / per, a[1] + (b[1] - a[1]) * i / per) for i in range(per)]
    return pts + [corners[-1]]


def rrect_points(x, y, w, h, r):
    pts = []
    for cx, cy, start in ((x + w - r, y + r, -90), (x + w - r, y + h - r, 0), (x + r, y + h - r, 90), (x + r, y + r, 180)):
        pts += arc(cx, cy, r, start, start + 90, 6)
    return sampled(pts + [pts[0]], 6)


F = lambda *ops: (1, 0, [v for o in ops for v in o])
S = lambda w, *ops: (0, w, [v for o in ops for v in o])

drawings = {}


def add(names, box, *layers, full=1.0):
    """`full`: how much larger than the others this symbol stands in its frame (a symbol's ink
    fills about 0.865 of it on an iPhone, `symbolInk`; a few reach its edges)."""
    x0, y0, x1, y1 = box
    dx, dy = (x1 - x0) * (1 - 1 / full) / 2, (y1 - y0) * (1 - 1 / full) / 2
    for name in names.split():
        drawings[name] = ((x0 + dx, y0 + dy, x1 - dx, y1 - dy), layers)


disc = circle(12, 12, 12)
mark = 2.5
add("xmark.circle.fill", (0, 0, 24, 24), F(disc, bars(12, 12, 5.7, mark, 45)))
add("plus.circle.fill", (0, 0, 24, 24), F(disc, bars(12, 12, 6.2, mark, 0)))
add("minus.circle.fill", (0, 0, 24, 24), F(disc, rrect(5.8, 10.75, 12.4, 2.5, 1.2)))
add("checkmark.circle.fill", (0, 0, 24, 24), F(disc, thick([(6.9, 12.6), (10.6, 16.6), (17, 7.6)], mark)))
add("exclamationmark.circle.fill", (0, 0, 24, 24), F(disc, rrect(10.6, 5.4, 2.8, 8.6, 1.4), circle(12, 17.2, 1.65)))
add("info.circle.fill", (0, 0, 24, 24), F(disc, circle(12, 6.8, 1.6), path("M 9.4 10 L 13.2 10 L 13.2 16.6 L 15 16.6 L 15 18.6 L 9 18.6 L 9 16.6 L 10.9 16.6 L 10.9 12 L 9.4 12 Z")))
add("pause.circle.fill", (0, 0, 24, 24), F(disc, rrect(7.8, 7, 3, 10, 0.9), rrect(13.2, 7, 3, 10, 0.9)))
for name, turn in (("up", 0), ("right", 90), ("down", 180), ("left", 270)):
    a = math.radians(turn)
    spin = lambda pts: [(12 + x * math.cos(a) - y * math.sin(a), 12 + x * math.sin(a) + y * math.cos(a)) for x, y in pts]
    head = [(0, -6.6), (5.1, -1.5), (3.5, 0.1), (1.2, -2.2), (1.2, 6.2), (-1.2, 6.2), (-1.2, -2.2), (-3.5, 0.1), (-5.1, -1.5)]
    add(f"arrow.{name}.circle.fill", (0, 0, 24, 24), F(disc, polyline(spin(head), True)))
add("exclamationmark.triangle.fill", (0, 0, 26, 23.5), F(
    path("M 10.7 1.5 C 11.7 -0.3 14.3 -0.3 15.3 1.5 L 25.5 19.4 C 26.6 21.3 25.3 23.5 23.2 23.5 L 2.8 23.5 C 0.7 23.5 -0.6 21.3 0.5 19.4 Z"),
    rrect(11.6, 7.2, 2.8, 8.2, 1.4), circle(13, 18.8, 1.6)))

shackle = lambda w: S(w, path("M 2.9 10 L 2.9 5.3 C 2.9 2.9 4.7 1.1 7.1 1.1 C 9.5 1.1 11.3 2.9 11.3 5.3 L 11.3 10"))
add("lock.fill", (0, 0, 14.2, 20), F(rrect(0, 8.8, 14.2, 11.2, 2.3)), shackle(2.1))
add("lock", (0, 0, 14.2, 20), S(1.6, rrect(0.8, 9.2, 12.6, 10, 1.9)), shackle(1.7))

page = "M 0.2 3.3 C 0.2 2.5 0.6 2 1.3 1.6 C 2.7 0.7 4.4 0.2 6.1 0.2 C 8.3 0.2 10.1 0.9 11.4 2.2 L 11.4 18.7 C 10 17.4 8.2 16.8 6.2 16.8 C 4.3 16.8 2.7 17.2 1.4 18 C 0.8 18.4 0.2 18.1 0.2 17.4 Z"


def mirrored(ops, width):
    out, i = [], 0
    count = {0: 2, 1: 2, 2: 6, 3: 0}
    while i < len(ops):
        n = count[int(ops[i])]
        out.append(ops[i])
        out += [width - v if k % 2 == 0 else v for k, v in enumerate(ops[i + 1:i + 1 + n])]
        i += 1 + n
    return out


add("book.fill", (0, 0, 24, 19), F(path(page), mirrored(path(page), 24)))
inner = "M 0.9 3.4 C 0.9 2.8 1.2 2.4 1.7 2.1 C 3 1.3 4.5 0.9 6.1 0.9 C 8.3 0.9 10.7 1.7 12 3.2 L 12 18.4 C 10.6 17 8.4 16.3 6.2 16.3 C 4.4 16.3 2.9 16.7 1.7 17.4 C 1.2 17.6 0.9 17.4 0.9 16.9 Z"
add("book", (0, 0, 24, 19), S(1.5, path(inner), mirrored(path(inner), 24)))

shoulders = "M 1.6 20.8 C 0.5 20.8 0 20 0 18.9 C 0 15.4 4.7 12 11 12 C 17.3 12 22 15.4 22 18.9 C 22 20 21.5 20.8 20.4 20.8 Z"
add("person.fill", (0, 0, 22, 20.8), F(circle(11, 5.1, 5.1), path(shoulders)))
add("person", (0, 0, 22, 20.8), S(1.5, circle(11, 5.1, 4.3), path("M 2 20 C 1.2 20 0.8 19.6 0.8 18.8 C 0.8 15.9 5 12.8 11 12.8 C 17 12.8 21.2 15.9 21.2 18.8 C 21.2 19.6 20.8 20 20 20 Z")))
half = arc(12, 12, 11.1, 0, 360, 40)
add("person.crop.circle", (0, 0, 24, 24), S(1.7, circle(12, 12, 11.1)), F(circle(12, 9.2, 4.1), path("M 4.6 18.9 C 5.8 16.4 8.6 14.7 12 14.7 C 15.4 14.7 18.2 16.4 19.4 18.9 C 17.6 21 15 22.2 12 22.2 C 9 22.2 6.4 21 4.6 18.9 Z")))

ring = lambda cx, cy, r, y: math.degrees(math.asin((y - cy) / r))
bx, by, cut = 19.6, 15.6, 6.2
outer = [(3.4, 0), (16.1, 0), *arc(16.1, 3.4, 3.4, -90, 0, 5)]
outer += arc(bx, by, cut, -90.9, -180 - ring(bx, by, cut, 17.6) + 0, 10)
outer += [*arc(3.4, 14.2, 3.4, 90, 180, 5), *arc(3.4, 3.4, 3.4, 180, 270, 5)]
hole = [(1.7, 5.2), (17.8, 5.2)] + arc(bx, by, cut, -106.9, -180 - ring(bx, by, cut, 15.9), 10) + [*arc(3.4, 14.2, 1.7, 90, 180, 5)]
dots = [rrect(x, y, 1.7, 1.7, 0.4) for y in (7, 9.8, 12.6) for x in (4, 7, 10, 13) if math.hypot(x + 0.85 - bx, y + 0.85 - by) > cut + 0.9]
add("calendar.badge.clock", (0, 0, 24.8, 20.8), F(polyline(outer, True), polyline(hole, True)), F(*dots),
    F(circle(bx, by, 5.1), polyline([(bx - 0.6, by - 3.6), (bx + 0.6, by - 3.6), (bx + 0.6, by + 0.7), (bx - 2.9, by + 0.7), (bx - 2.9, by - 0.5), (bx - 0.6, by - 0.5)], True)), full=1.1)
add("clock.fill", (0, 0, 24, 24), F(disc, polyline([(11, 5), (13, 5), (13, 13.2), (6.6, 13.2), (6.6, 11.2), (11, 11.2)], True)))

bow = "M 10.4 6.2 C 9.4 2.4 7.6 0.9 5.7 0.9 C 4 0.9 2.9 2 2.9 3.4 C 2.9 5 4.2 6.2 6.2 6.2 Z"
add("gift.fill", (0, 0, 22, 21), S(1.7, path(bow), mirrored(path(bow), 22)),
    F(rrect(0, 6.4, 10.2, 5, 1.3), rrect(11.8, 6.4, 10.2, 5, 1.3), rrect(1.4, 12.8, 8.8, 8.2, 0.5, 2), rrect(11.8, 12.8, 8.8, 8.2, 0.5, 2)))
add("gift", (0, 0, 22, 21), S(1.6, path(bow), mirrored(path(bow), 22), rrect(0.8, 6.6, 20.4, 5, 1.2), path("M 2.2 11.6 L 2.2 18.2 C 2.2 19.4 3 20.2 4.2 20.2 L 17.8 20.2 C 19 20.2 19.8 19.4 19.8 18.2 L 19.8 11.6 M 11 6.6 L 11 20.2")))

flame = path("M 5 0.7 C 4.7 0.2 5.2 -0.2 5.7 0.1 C 11.9 2.4 17.6 7.8 17.6 14.1 C 17.6 18.8 13.9 22 8.9 22 C 3.9 22 0.3 18.8 0.3 14.5 C 0.3 11.9 1.5 9.6 3.1 7.9 C 3.4 7.6 3.9 7.7 4.1 8.1 C 4.5 9 5.1 9.6 5.9 9.8 C 7.3 7.1 7 3.5 5 0.7 Z")
drop = path("M 9.6 10.8 C 9.5 10.4 9.9 10.2 10.2 10.5 C 12 12 13.4 13.9 13.4 15.9 C 13.4 18.3 11.5 19.8 9.1 19.8 C 6.7 19.8 4.9 18.3 4.9 16.2 C 4.9 15 5.4 14.1 6 13.4 C 6.2 13.1 6.6 13.2 6.7 13.5 C 6.9 14 7.3 14.4 7.8 14.6 C 8.9 13.6 9.6 12.3 9.6 10.8 Z")
add("flame.fill", (0, 0, 17.8, 22), F(flame, drop))

add("list.bullet.clipboard", (0, 0, 17, 22.6), S(1.6, rrect(0.8, 3, 15.4, 18.8, 2.8)), F(path("M 4.4 5.6 L 4.4 3.9 C 4.4 2.9 5 2.3 6 2.3 L 6.5 2.3 C 6.7 1 7.5 0.1 8.5 0.1 C 9.5 0.1 10.3 1 10.5 2.3 L 11 2.3 C 12 2.3 12.6 2.9 12.6 3.9 L 12.6 5.6 Z")),
    F(*[circle(4.5, y, 0.8) for y in (10, 13.6, 17.2)]), S(1.3, *[polyline([(6.9, y), (12.6, y)]) for y in (10, 13.6, 17.2)]))

plus = lambda cx, cy: F(circle(cx, cy, 5.1), bars(cx, cy, 3, 1.3, 0))
card = runs(rrect_points(0.9, 3.6, 17.4, 17.2, 4.2), lambda x, y: math.hypot(x - 18.8, y - 5.1) > 6.9)
add("widget.small.badge.plus", (0, 0, 23.9, 21.7), S(1.7, *[polyline(r) for r in card]), F(rrect(4, 7.2, 4.8, 4.8, 1.4)), S(1.4, polyline([(4.6, 16.6), (14.6, 16.6)])), plus(18.8, 5.1))
add("widget.small", (0, 0, 20, 20), S(1.7, rrect(0.9, 0.9, 18.2, 18.2, 4.6)), F(rrect(4.4, 4.6, 5, 5, 1.4)), S(1.4, polyline([(5, 14.6), (15, 14.6)])))

add("pencil.line", (0, 0, 20.4, 20.4), S(1.7, polyline([(0.9, 19.5), (19.5, 19.5)])),
    S(1.6, path("M 3 15.8 L 4.3 11.6 L 13.8 2.1 C 14.6 1.3 15.7 1.3 16.5 2.1 L 17.2 2.8 C 18 3.6 18 4.7 17.2 5.5 L 7.7 15 Z M 12 4 L 15.3 7.3")), F(polyline([(2.3, 16.5), (3.4, 12.9), (6, 15.5)], True)))

bulb = "M 7 0 C 2.9 0 0 2.9 0 6.7 C 0 9.2 1 10.8 2 12.4 C 2.8 13.6 3.2 14.8 3.4 16.1 C 3.5 16.9 3.9 17.3 4.6 17.3 L 9.4 17.3 C 10.1 17.3 10.5 16.9 10.6 16.1 C 10.8 14.8 11.2 13.6 12 12.4 C 13 10.8 14 9.2 14 6.7 C 14 2.9 11.1 0 7 0 Z"
add("lightbulb.fill", (0, 0, 14, 23.4), F(path(bulb), rrect(3.7, 18.5, 6.6, 1.5, 0.75), rrect(4.2, 20.9, 5.6, 2.5, 0.3, 1.25)))

dotted = lambda r: F(*[circle(12 + r * math.cos(2 * math.pi * i / 20), 12 + r * math.sin(2 * math.pi * i / 20), 0.95) for i in range(20)])
add("circle.dotted", (0, 0, 24, 24), dotted(11))
add("arrow.up.circle.dotted", (0, 0, 24, 24), dotted(11), S(1.9, path("M 12 17.4 L 12 7 M 7.6 11.2 L 12 6.8 L 16.4 11.2")))

slash = ((2.6, 0.9), (22.4, 19.5))


def off_slash(gap):
    (x0, y0), (x1, y1) = slash
    length = math.hypot(x1 - x0, y1 - y0)
    return lambda x, y: abs((x1 - x0) * (y - y0) - (y1 - y0) * (x - x0)) / length > gap


waves = []
for radius in (15.6, 9.6):
    waves += runs(arc(12.5, 18.6, radius, -138, -42, 60), off_slash(2.5))
add("wifi.slash", (0, 0, 25, 20.4), S(2.7, *[polyline(w) for w in waves]), F(path("M 12.5 20.2 L 9.2 17 C 10.9 15.3 14.1 15.3 15.8 17 Z")), S(1.6, polyline(slash)), full=1.15)

corners = [((1.1, 7), (1.1, 4.1), (4.1, 1.1), (7, 1.1)), ((15, 1.1), (17.9, 1.1), (20.9, 4.1), (20.9, 7)), ((20.9, 14.4), (20.9, 17.3), (17.9, 20.3), (15, 20.3)), ((7, 20.3), (4.1, 20.3), (1.1, 17.3), (1.1, 14.4))]
turn = [(1.1, 1.1), (20.9, 1.1), (20.9, 20.3), (1.1, 20.3)]
add("text.viewfinder", (0, 0, 22, 21.4), S(2.1, *[[0, *a, 1, *b, 2, (b[0] + 2 * t[0]) / 3, (b[1] + 2 * t[1]) / 3, (c[0] + 2 * t[0]) / 3, (c[1] + 2 * t[1]) / 3, *c, 1, *d] for (a, b, c, d), t in zip(corners, turn)]),
    S(1.5, polyline([(5.8, 7.2), (16.2, 7.2)]), polyline([(5.8, 10.7), (16.2, 10.7)]), polyline([(5.8, 14.2), (12.4, 14.2)])))

angle = math.radians(-12)
back = [(8.6 + (x - 8.6) * math.cos(angle) - (y - 7.6) * math.sin(angle), 7.6 + (x - 8.6) * math.sin(angle) + (y - 7.6) * math.cos(angle)) for x, y in rrect_points(1.4, 2.2, 14.6, 11.4, 2.2)]
hidden = lambda x, y: x > 6 and y > 5.4
add("rectangle.on.rectangle.angled", (0, 0, 24.4, 19.6), S(2.1, rrect(8.4, 7.8, 14.9, 10.7, 2.1)), S(2.1, *[polyline(r) for r in runs(back, lambda x, y: not hidden(x, y))]))

crescent = "M 7.4 7.2 C 3.7 8.3 1 11.6 1 15.4 C 1 20 4.8 23.6 9.5 23.6 C 13.2 23.6 16.3 21.4 17.6 18.2 C 16.7 18.6 15.7 18.8 14.6 18.8 C 10 18.8 6.6 15.6 6.6 11 C 6.6 9.6 6.9 8.3 7.4 7.2 Z"
add("moon.zzz", (0, 0, 21.6, 24.5), S(1.8, path(crescent)), S(1.7, path("M 10.4 8.4 L 15.4 8.4 L 10.4 14.2 L 15.4 14.2 M 16.2 1 L 20.6 1 L 16.2 6.2 L 20.6 6.2")))
add("moon.zzz.fill", (0, 0, 21.6, 24.5), F(path(crescent)), S(1.7, path("M 10.4 8.4 L 15.4 8.4 L 10.4 14.2 L 15.4 14.2 M 16.2 1 L 20.6 1 L 16.2 6.2 L 20.6 6.2")))

face = runs(arc(11, 13, 10.1, 0, 360, 72), lambda x, y: math.hypot(x - 19.4, y - 5.1) > 6.9)
if len(face) > 1:
    face = [face[1] + face[0]]
add("clock.badge.exclamationmark", (0, 0, 24.5, 24), S(1.7, *[polyline(f) for f in face], path("M 11 7.4 L 11 13.4 L 6.8 13.4")), F(circle(19.4, 5.1, 5.1), rrect(18.75, 2, 1.3, 3.9, 0.65), circle(19.4, 7.5, 0.8)))

# Strokes a little stouter than the icon set's, and its proportions.
add("checkmark", (0, 0, 13.4, 12.4), S(1.7, polyline([(1.1, 7), (4.9, 11.3), (12.1, 1.1)])), full=1.0)
add("magnifyingglass", (0, 0, 21, 21), S(1.8, circle(8.6, 8.6, 7.6)), S(2.3, polyline([(14.6, 14.6), (19.7, 19.7)])))
sand = "M 2.7 1.4 L 2.7 3.4 C 2.7 5.9 5.1 6.7 5.1 8.6 C 5.1 10.5 2.7 11.3 2.7 13.8 L 2.7 15.8"
add("hourglass", (0, -0.8, 11.6, 18), S(1.5, polyline([(0.9, 0.9), (10.7, 0.9)]), polyline([(0.9, 16.3), (10.7, 16.3)]), path(sand), mirrored(path(sand), 11.6)),
    F(path("M 3.6 15.8 L 3.6 14.6 C 3.6 13 4.6 12.2 5.8 11.6 C 7 12.2 8 13 8 14.6 L 8 15.8 Z"), path("M 4 5 L 7.6 5 C 7.2 6 6.4 6.4 5.8 7.4 C 5.2 6.4 4.4 6 4 5 Z")))
add("highlighter", (0, 0, 20.4, 20.4), S(1.7, polyline([(0.9, 19.5), (19.5, 19.5)])),
    S(1.6, path("M 4.2 12.6 L 13.8 2.1 C 14.6 1.3 15.7 1.3 16.5 2.1 L 17.2 2.8 C 18 3.6 18 4.7 17.2 5.5 L 7.2 15.4 Z M 7 9.6 L 10.3 12.4")), F(polyline([(2.2, 16.8), (4.2, 12.4), (7.4, 15.6)], True)))
add("text.bubble.fill", (0, 0, 20, 18.6), F(path("M 3.6 0 L 16.4 0 C 18.6 0 20 1.4 20 3.6 L 20 11.4 C 20 13.6 18.6 15 16.4 15 L 9.6 15 L 6.2 18.3 C 5.7 18.8 5.2 18.5 5.2 17.9 L 5.2 15 L 3.6 15 C 1.4 15 0 13.6 0 11.4 L 0 3.6 C 0 1.4 1.4 0 3.6 0 Z"),
    rrect(5.2, 5, 9.6, 1.5, 0.75), rrect(5.2, 8.6, 6.4, 1.5, 0.75)))
# Open at the upper left, its arrow pointing back from the top.
sweep = arc(11, 16, 10, -90, 184, 40)
add("arrow.counterclockwise", (0, 0, 22, 27), S(1.7, polyline(sweep), polyline([(11.6, 1), (6.2, 6.2), (11.6, 11.4)])), full=1.32)


def fmt(v):
    s = f"{v:.2f}".rstrip("0").rstrip(".")
    return "0" if s in ("", "-0") else s


lines = []
for name in sorted(drawings):
    box, layers = drawings[name]
    ops = []
    for kind, width, body in layers:
        ops += [4, kind, width, *body]
    lines.append(f"{name}|{' '.join(fmt(v) for v in box)}|{' '.join(fmt(v) for v in ops)}")
OUT.write_text('''// Generated by scripts/symbol-drawings.py; do not edit.
//
// Symbols drawn for this project out of simple shapes, where a stroked icon reads differently
// from the solid symbol iOS shows; they come before the icon table's (`SystemSymbolGlyphs`).
// name|box|ops per line, the ops of the glyph table plus 4 (a layer begins: kind, width).

public enum SystemSymbolDrawings {
    /// A `SymbolGlyph.mode` of its own: the ops are layers.
    public static let mode = 3

    public static let lines: [String: (box: [Double], ops: Substring)] = {
        var lines: [String: (box: [Double], ops: Substring)] = [:]
        for line in blob.split(separator: "\\n") {
            let parts = line.split(separator: "|")
            guard parts.count == 3 else { continue }
            lines[String(parts[0])] = (parts[1].split(separator: " ").compactMap { Double($0) }, parts[2])
        }
        return lines
    }()

    private static let blob = """
''' + "\n".join(lines) + '\n"""\n}\n')
print(len(lines), "drawings,", OUT.stat().st_size, "bytes")
