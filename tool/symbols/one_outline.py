"""Merge an icon's overlapping pieces into one outline.

A filled Material Symbol keeps the pieces its variable font moves about: an
outline, the hole inside it, and a second piece that fills the hole again. In
some icons that second piece winds the other way round from the outline, and a
phone adds up what the pieces cover as signed amounts, so along the line where
they meet the two cancel out: a thin crack through "send", "mail" or "block".

`merge` redraws such an icon as the edge of what it fills, and nothing else.
Curves come back as short straight lines, and no point moves by more than
NEAR units (960 to the em; a phone draws these icons 20 to 24 dp high). The
arithmetic is exact (fractions), so pieces that share an edge or touch at a
point leave no gap and no sliver.
"""

from fractions import Fraction
from math import atan2, pi

STEPS = 8  # straight lines to a curve
NEAR = 4  # units: pieces that run side by side closer than this touch


def flatten(points, on_curve):
    """A TrueType contour as a closed list of points on it."""
    n = len(points)
    full = []
    for i in range(n):
        (x, y), on = points[i], on_curve[i]
        full.append((x, y, on))
        (nx, ny), next_on = points[(i + 1) % n], on_curve[(i + 1) % n]
        if not on and not next_on:
            full.append(((x + nx) / 2, (y + ny) / 2, True))
    start = next(i for i, p in enumerate(full) if p[2])
    full = full[start:] + full[:start]
    full.append(full[0])
    line = [full[0][:2]]
    i = 1
    while i < len(full):
        if full[i][2]:
            line.append(full[i][:2])
            i += 1
            continue
        (ax, ay), (bx, by, _), (cx, cy, _) = line[-1], full[i], full[i + 1]
        for k in range(1, STEPS + 1):
            t = k / STEPS
            u = 1 - t
            line.append((
                u * u * ax + 2 * u * t * bx + t * t * cx,
                u * u * ay + 2 * u * t * by + t * t * cy,
            ))
        i += 2
    return line


def _cross(o, a, b):
    return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


def _edges(contours):
    """Every contour's straight lines, in whole units.

    Two pieces that meet along a curve cut it up differently, or follow it a
    few units apart, which would leave slits between them. So points that
    nearly coincide become one, and an edge goes through the points of
    another piece that runs along it.
    """
    kept = []

    def snap(p):
        p = (round(p[0]), round(p[1]))
        for q in kept:
            if abs(p[0] - q[0]) <= 1 and abs(p[1] - q[1]) <= 1:
                return q
        kept.append(p)
        return p

    whole = []
    for line in contours:
        points = [snap(p) for p in line]
        whole.append([(a, b) for a, b in zip(points, points[1:]) if a != b])

    def along(d, e):
        # Within some 15 degrees of each other, either way round.
        dot, turn = d[0] * e[0] + d[1] * e[1], d[0] * e[1] - d[1] * e[0]
        return turn * turn * 14 < dot * dot

    edges = []
    for piece in whole:
        others = [e for other in whole if other is not piece for e in other]
        for a, b in piece:
            d = (b[0] - a[0], b[1] - a[1])
            long = d[0] * d[0] + d[1] * d[1]
            on_it = set()
            for c, e in others:
                if not along(d, (e[0] - c[0], e[1] - c[1])):
                    continue
                for p in (c, e):
                    t = (p[0] - a[0]) * d[0] + (p[1] - a[1]) * d[1]
                    if (0 < t < long
                            and _cross(a, b, p) ** 2 < NEAR ** 2 * long):
                        on_it.add((t, p))
            path = [a, *(p for _, p in sorted(on_it)), b]
            edges += list(zip(path, path[1:]))
    return [
        tuple((Fraction(x), Fraction(y)) for x, y in edge) for edge in edges
    ]


def _split(edges):
    """The same edges, cut wherever two of them cross or touch."""
    cuts = [set() for _ in edges]
    boxes = [
        (min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1]))
        for a, b in edges
    ]
    order = sorted(range(len(edges)), key=lambda i: boxes[i][0])
    for n, i in enumerate(order):
        a, b = edges[i]
        for j in order[n + 1:]:
            if boxes[j][0] > boxes[i][2]:
                break
            if boxes[j][1] > boxes[i][3] or boxes[j][3] < boxes[i][1]:
                continue
            c, d = edges[j]
            sc, sd = _cross(a, b, c), _cross(a, b, d)
            sa, sb = _cross(c, d, a), _cross(c, d, b)
            if sc * sd < 0 and sa * sb < 0:
                t = sc / (sc - sd)
                at = (c[0] + t * (d[0] - c[0]), c[1] + t * (d[1] - c[1]))
                cuts[i].add(at)
                cuts[j].add(at)
                continue
            for point, side, k in (
                (c, sc, i), (d, sd, i), (a, sa, j), (b, sb, j),
            ):
                box = boxes[k]
                if (side == 0 and box[0] <= point[0] <= box[2]
                        and box[1] <= point[1] <= box[3]):
                    cuts[k].add(point)
    pieces = set()
    for (a, b), points in zip(edges, cuts):
        dx, dy = b[0] - a[0], b[1] - a[1]
        along = sorted(
            {a, b, *points},
            key=lambda p: (p[0] - a[0]) * dx + (p[1] - a[1]) * dy,
        )
        pieces.update(
            (min(p, q), max(p, q)) for p, q in zip(along, along[1:])
        )
    return pieces


def _windings(edges, p, q):
    """How often the glyph winds round the places just left and right of pq."""
    mx, my = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
    dx, dy = q[0] - p[0], q[1] - p[1]
    sides = [0, 0]
    for a, b in edges:
        # Along pq from its middle: which edges cross the line at right angles
        # to it, and on which side.
        ta = (a[0] - mx) * dx + (a[1] - my) * dy
        tb = (b[0] - mx) * dx + (b[1] - my) * dy
        if (ta <= 0) == (tb <= 0):
            continue
        t = ta / (ta - tb)
        x, y = a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])
        off = dx * (y - my) - dy * (x - mx)  # > 0: left of pq
        turn = 1 if tb > ta else -1
        if off > 0:
            sides[0] -= turn
        elif off < 0:
            sides[1] += turn
    return sides


def _loops(steps):
    """Chain directed edges, the filled place on their right, into loops."""
    leaving = {}
    for p, q in steps:
        leaving.setdefault(p, []).append(q)
    loops = []
    while leaving:
        start = min(leaving)
        loop, at, came = [start], start, None
        while True:
            ways = leaving[at]
            if len(ways) > 1 and came is not None:
                # Where two filled places touch at a point, stay on this one.
                back = atan2(came[1] - at[1], came[0] - at[0])
                ways.sort(key=lambda w: (
                    atan2(w[1] - at[1], w[0] - at[0]) - back) % (2 * pi))
            came, at = at, ways.pop(0)
            if not leaving[came]:
                del leaving[came]
            if at == start:
                break
            loop.append(at)
        loops.append(loop)
    return loops


def _tidy(loop):
    """Whole units, without the points a straight line does not need and
    without needles: a slit or a sliver that comes to a point."""
    points = [(round(x), round(y)) for x, y in loop]
    i = 0
    while len(points) > 2 and i < len(points):
        o, p, q = points[i - 1], points[i], points[(i + 1) % len(points)]
        ax, ay, bx, by = o[0] - p[0], o[1] - p[1], q[0] - p[0], q[1] - p[1]
        turn, dot = ax * by - ay * bx, ax * bx + ay * by
        # The same point twice, a straight line, or a turn back on itself
        # within some 6 degrees.
        if turn == 0 or (dot > 0 and turn * turn * 90 < dot * dot):
            del points[i]
            i = max(0, i - 2)
        else:
            i += 1
    return points


def _area(points):
    return sum(
        a[0] * b[1] - b[0] * a[1]
        for a, b in zip(points, points[1:] + points[:1])
    ) / 2


def winds_both_ways(contours, across=12, every=4):
    """Whether two filled places of an icon wind in opposite directions.

    Seams narrower than [across] units do not count.
    """
    edges = [(a, b) for line in contours for a, b in zip(line, line[1:])]
    y = min(min(a[1], b[1]) for a, b in edges) + 0.377
    top = max(max(a[1], b[1]) for a, b in edges)
    signs = set()
    while y < top:
        crossings = sorted(
            (a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1]),
             1 if b[1] > a[1] else -1)
            for a, b in edges if (a[1] <= y) != (b[1] <= y)
        )
        wound = 0
        for (x, turn), (nx, _) in zip(crossings, crossings[1:]):
            wound += turn
            if wound and nx - x > across:
                signs.add(wound > 0)
        y += every
    return len(signs) == 2


def merge(contours):
    """The outline of what [contours] (from [flatten]) fill, as lists of
    whole points; the filled place is on the right, as TrueType wants it."""
    edges = _edges(contours)
    steps = []
    for p, q in _split(edges):
        left, right = _windings(edges, p, q)
        if (left != 0) != (right != 0):
            steps.append((p, q) if right else (q, p))
    loops = [_tidy(loop) for loop in _loops(steps)]
    # What rounding leaves of a seam is no part of the drawing.
    return [p for p in loops if len(p) > 2 and abs(_area(p)) > 60]
