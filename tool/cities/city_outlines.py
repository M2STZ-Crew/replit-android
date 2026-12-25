"""Metro Manila's 17 city outlines, for lib/location/city_outlines.dart (v2.0.3).

    python tool/cities/city_outlines.py <replit-backend>/docs/barangays

"My city" on Hotlines, and every "street, city" the app writes, went by the
phone's geocoder, which gives the nearest address it knows: on P. Zamora
Street, Pasay, that was one in Manila, so Hotlines listed Manila's lines
(found trying 2.0.2 on 25 Dec 2026). A city is where its border says, and
these outlines are read without data.

Reads the backend's docs/barangays/, the files that name every fire:

- ncr-barangays-psa.geojson.gz: PSA/NAMRIA's 1,712 barangay outlines (UN OCHA
  COD-AB v03, valid 13 February 2025; CC BY-IGO 3.0);
- metro-manila-barangays.csv: each barangay's city. The ten EMBO barangays
  are Taguig.

A city's border is every edge that only one of its barangays has. Neighbours
share theirs, so each stretch between two meeting points of three cities is
simplified once, to TOLERANCE_M, and both sides keep the same line: no gap and
no overlap. Then every barangay is checked against the result.
"""

from __future__ import annotations

import csv
import gzip
import json
import math
import sys
from collections import Counter, defaultdict
from pathlib import Path

TOLERANCE_M = 5.0
# Islets and slivers smaller than this are left to the nearest city.
SMALLEST_M2 = 2_000
OUT = Path(__file__).resolve().parents[2] / "lib/location/city_outlines.dart"

# MetroCity's names (lib/models/hotline.dart) by the CSV's.
CITIES = {
    "Caloocan": "caloocan",
    "Las Piñas": "lasPinas",
    "Makati": "makati",
    "Malabon": "malabon",
    "Mandaluyong": "mandaluyong",
    "Manila": "manila",
    "Marikina": "marikina",
    "Muntinlupa": "muntinlupa",
    "Navotas": "navotas",
    "Parañaque": "paranaque",
    "Pasay": "pasay",
    "Pasig": "pasig",
    "Pateros": "pateros",
    "Quezon City": "quezonCity",
    "San Juan": "sanJuan",
    "Taguig": "taguig",
    "Valenzuela": "valenzuela",
}

M_LAT = 110_646.0  # metres in a degree at 14.57° N
M_LNG = 111_320.0 * math.cos(math.radians(14.57))

Point = tuple[float, float]  # lng, lat


def metres(p: Point) -> Point:
    return p[0] * M_LNG, p[1] * M_LAT


def area_m2(ring: list[Point]) -> float:
    pts = [metres(p) for p in ring]
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:]))) / 2


def off_line(p: Point, a: Point, b: Point) -> float:
    (x, y), (ax, ay), (bx, by) = metres(p), metres(a), metres(b)
    dx, dy = bx - ax, by - ay
    long = dx * dx + dy * dy
    t = 0 if long == 0 else max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / long))
    return math.hypot(x - ax - t * dx, y - ay - t * dy)


def simplify(line: list[Point]) -> list[Point]:
    """Douglas-Peucker, without recursion."""
    keep = {0, len(line) - 1}
    todo = [(0, len(line) - 1)]
    while todo:
        a, b = todo.pop()
        if b - a < 2:
            continue
        far = max(range(a + 1, b), key=lambda i: off_line(line[i], line[a], line[b]))
        if off_line(line[far], line[a], line[b]) > TOLERANCE_M:
            keep.add(far)
            todo += [(a, far), (far, b)]
    return [line[i] for i in sorted(keep)]


def polygons(geometry: dict) -> list:
    many = geometry["type"] == "MultiPolygon"
    return geometry["coordinates"] if many else [geometry["coordinates"]]


def inside(p: Point, rings: list[list[Point]]) -> bool:
    x, y = p
    hit = False
    for ring in rings:
        for (ax, ay), (bx, by) in zip(ring, ring[1:]):
            if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
                hit = not hit
    return hit


def read(folder: Path) -> tuple[list[dict], dict[str, str]]:
    with gzip.open(folder / "ncr-barangays-psa.geojson.gz", "rt", encoding="utf-8") as f:
        features = json.load(f)["features"]
    with open(folder / "metro-manila-barangays.csv", encoding="utf-8", newline="") as f:
        cities = {row["pcode"]: row["city"] for row in csv.DictReader(f)}
    assert len(features) == 1712 and set(cities.values()) == set(CITIES)
    return features, cities


def outlines(features: list[dict], cities: dict[str, str]) -> dict[str, list[list[Point]]]:
    used: dict[tuple[Point, Point], Counter] = defaultdict(Counter)
    for feature in features:
        city = cities[feature["properties"]["adm4_pcode"]]
        for polygon in polygons(feature["geometry"]):
            for ring in polygon:
                pts = [(round(x, 7), round(y, 7)) for x, y, *_ in ring]
                for a, b in zip(pts, pts[1:]):
                    if a != b:
                        used[(min(a, b), max(a, b))][city] += 1
    # The cities on either side of each edge of a border.
    border = {
        edge: frozenset(c for c, n in sides.items() if n % 2)
        for edge, sides in used.items()
    }
    border = {edge: sides for edge, sides in border.items() if sides}
    near: dict[Point, set[Point]] = defaultdict(set)
    for a, b in border:
        near[a].add(b)
        near[b].add(a)
    meets = {p for p, others in near.items() if len(others) != 2}

    # Stretches from one meeting point to the next, then the rings left.
    todo = set(border)
    stretches: list[tuple[frozenset, list[Point]]] = []

    def walk(start: Point, then: Point) -> None:
        line = [start, then]
        sides = border[(min(start, then), max(start, then))]
        todo.discard((min(start, then), max(start, then)))
        while line[-1] not in meets and line[-1] != start:
            (nxt,) = near[line[-1]] - {line[-2]}
            todo.discard((min(line[-1], nxt), max(line[-1], nxt)))
            line.append(nxt)
        stretches.append((sides, line))

    for p in sorted(meets):
        for q in sorted(near[p]):
            if (min(p, q), max(p, q)) in todo:
                walk(p, q)
    while todo:
        walk(*min(todo))

    pieces: dict[str, list[list[Point]]] = defaultdict(list)
    for sides, line in stretches:
        if line[0] == line[-1]:
            # A ring has no ends: cut it at its farthest point from the first.
            far = max(
                range(len(line)),
                key=lambda i: math.dist(metres(line[i]), metres(line[0])),
            )
            line = simplify(line[: far + 1])[:-1] + simplify(line[far:])
        else:
            line = simplify(line)
        line = [(round(x, 5), round(y, 5)) for x, y in line]
        for city in sides:
            pieces[city].append(line)

    rings: dict[str, list[list[Point]]] = {}
    for city, lines in pieces.items():
        done = [line for line in lines if line[0] == line[-1]]
        loose = [line for line in lines if line[0] != line[-1]]
        while loose:
            ring = list(loose.pop())
            while ring[0] != ring[-1]:
                i, line = next(
                    (i, line)
                    for i, line in enumerate(loose)
                    if ring[-1] in (line[0], line[-1])
                )
                loose.pop(i)
                ring += (line if line[0] == ring[-1] else line[::-1])[1:]
            done.append(ring)
        kept = [r for r in done if len(r) > 3 and area_m2(r) >= SMALLEST_M2]
        rings[city] = sorted(kept, key=area_m2, reverse=True)
    return rings


def packed(ring: list[Point]) -> str:
    """Google's encoded polyline, 1e-5 of a degree; the last point is the
    first again, so it is left out."""
    out = []
    was = (0, 0)
    for lng, lat in ring[:-1]:
        now = (round(lat * 1e5), round(lng * 1e5))
        for a, b in zip(now, was):
            n = (a - b) << 1
            n = ~n if a < b else n
            while n >= 0x20:
                out.append(chr((0x20 | (n & 0x1F)) + 63))
                n >>= 5
            out.append(chr(n + 63))
        was = now
    return "".join(out)


def write(rings: dict[str, list[list[Point]]]) -> None:
    lines = [
        "// Written by tool/cities/city_outlines.py. Do not edit by hand.",
        "// City boundaries: PSA/NAMRIA (UN OCHA COD-AB v03, CC BY-IGO 3.0),",
        f"// joined from barangays and simplified to {TOLERANCE_M:g} m.",
        "",
        "/// Each city's outline, by MetroCity's name: its rings, each an encoded",
        "/// polyline (1e-5 of a degree) whose last point joins the first. A ring",
        "/// inside another is a hole. Read by lib/location/city_borders.dart.",
        "const Map<String, List<String>> kCityOutlines = {",
    ]
    for city, name in CITIES.items():
        lines.append(f"  '{name}': [")
        for ring in rings[city]:
            text = packed(ring)
            for i in range(0, len(text), 72):
                # As dart format sets a long string: its later lines further in.
                pad = "        " if i else "    "
                end = "," if i + 72 >= len(text) else ""
                lines.append(f"{pad}r'{text[i:i + 72]}'{end}")
        lines.append("  ],")
    lines.append("};")
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def main() -> None:
    features, cities = read(Path(sys.argv[1]))
    rings = outlines(features, cities)
    write(rings)
    points = sum(len(r) for city in rings.values() for r in city)
    print(f"{sum(map(len, rings.values()))} rings, {points} points, {OUT.stat().st_size} bytes")
    for city, some in rings.items():
        print(f"  {city}: {[len(r) for r in some]}")
    # A point well inside every barangay is in its city, and in no other.
    wrong = 0
    for feature in features:
        city = cities[feature["properties"]["adm4_pcode"]]
        polygon = max(polygons(feature["geometry"]), key=lambda p: area_m2(p[0]))
        p = middle(polygon)
        found = [c for c in rings if inside(p, rings[c])]
        if found != [city]:
            wrong += 1
            print("  not", city, found, feature["properties"]["adm4_name"], p)
    print(f"{len(features) - wrong} of {len(features)} barangays in their own city")


def middle(polygon: list) -> Point:
    """A point well inside: the middle of the widest stretch of the polygon
    along the latitude halfway up."""
    ys = [y for _, y in polygon[0]]
    best = (0.0, (0.0, 0.0))
    for part in (0.5, 0.4, 0.6, 0.3, 0.7):
        y = min(ys) + (max(ys) - min(ys)) * part + 1e-9
        xs = sorted(
            (bx - ax) * (y - ay) / (by - ay) + ax
            for ring in polygon
            for (ax, ay), (bx, by) in zip(ring, ring[1:])
            if (ay > y) != (by > y)
        )
        for a, b in zip(xs[::2], xs[1::2]):
            best = max(best, (b - a, ((a + b) / 2, y)))
    return best[1]


if __name__ == "__main__":
    main()
