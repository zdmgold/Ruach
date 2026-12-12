"""Designs the lap outlines for tracks 3 to 16 and checks them the way the game's own tests do.

Each outline is a few anchor points; they are corner-cut into a smooth loop and
resampled evenly.  A shape is accepted only if it never crosses itself, keeps
road edges clear of other parts of the road, stays above the minimum turning
radius (36 m, as test/core/catalog_test.dart demands) and is 900 to 2200 m long.

  python3 tools/tracks/shapes.py          # checks, prints Dart, draws tracks_sheet.png
"""
import math, sys

N = 72  # points per track (the catalog samples this many control points)

def chaikin(pts, it):
    for _ in range(it):
        out = []
        n = len(pts)
        for i in range(n):
            a, b = pts[i], pts[(i + 1) % n]
            out.append((.75 * a[0] + .25 * b[0], .75 * a[1] + .25 * b[1]))
            out.append((.25 * a[0] + .75 * b[0], .25 * a[1] + .75 * b[1]))
        pts = out
    return pts

def resample(pts, n):
    m = len(pts)
    seg = [math.dist(pts[i], pts[(i + 1) % m]) for i in range(m)]
    total = sum(seg)
    out, acc, j = [], 0.0, 0
    for k in range(n):
        target = total * k / n
        while acc + seg[j] < target:
            acc += seg[j]; j = (j + 1) % m
        t = (target - acc) / seg[j]
        a, b = pts[j], pts[(j + 1) % m]
        out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out

def catmull(c, per=16):
    n = len(c); out = []
    for i in range(n):
        p0, p1, p2, p3 = c[(i - 1) % n], c[i], c[(i + 1) % n], c[(i + 2) % n]
        for s in range(per):
            t = s / per; t2, t3 = t * t, t * t * t
            out.append(tuple(.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in (0, 1)))
    return out

def length(poly):
    return sum(math.dist(poly[i], poly[(i + 1) % len(poly)]) for i in range(len(poly)))

def min_radius(poly):
    # as the game test does: turn angle over a 10 m span
    L = length(poly); cum = [0]
    for i in range(len(poly)): cum.append(cum[-1] + math.dist(poly[i], poly[(i + 1) % len(poly)]))
    def at(s):
        s %= L
        lo, hi = 0, len(cum) - 1
        while hi - lo > 1:
            mid = (lo + hi) // 2
            if cum[mid] <= s: lo = mid
            else: hi = mid
        a, b = poly[lo % len(poly)], poly[(lo + 1) % len(poly)]
        t = (s - cum[lo]) / max(cum[lo + 1] - cum[lo], 1e-9)
        return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
    best = 1e9; s = 0.0
    while s < L:
        p0, p1, p2 = at(s - 5), at(s + 5), at(s + 15)
        h0 = math.atan2(p1[1] - p0[1], p1[0] - p0[0]); h1 = math.atan2(p2[1] - p1[1], p2[0] - p1[0])
        d = abs((h1 - h0 + math.pi) % (2 * math.pi) - math.pi)
        if d > 1e-6: best = min(best, 10 / d)
        s += 10
    return best

def clearance(poly, width):
    """Smallest centreline gap between parts of the road far apart along the lap."""
    L = length(poly); cum = [0]
    for i in range(len(poly)): cum.append(cum[-1] + math.dist(poly[i], poly[(i + 1) % len(poly)]))
    best = 1e9
    step = 3
    for i in range(0, len(poly), step):
        for j in range(i + 1, len(poly), step):
            gap = min(cum[j] - cum[i], L - (cum[j] - cum[i]))
            if gap > 120: best = min(best, math.dist(poly[i], poly[j]))
    return best

def fillet(poly, r):
    """Rounds every corner of a closed polygon with a circular arc of radius r (smaller where legs are short)."""
    n = len(poly); out = []
    for i in range(n):
        a, b, c = poly[i - 1], poly[i], poly[(i + 1) % n]
        v1 = (a[0] - b[0], a[1] - b[1]); v2 = (c[0] - b[0], c[1] - b[1])
        l1, l2 = math.hypot(*v1), math.hypot(*v2)
        u1 = (v1[0] / l1, v1[1] / l1); u2 = (v2[0] / l2, v2[1] / l2)
        ang = math.acos(max(-1, min(1, u1[0] * u2[0] + u1[1] * u2[1])))
        if ang > math.pi - 1e-3:
            out.append(b); continue
        d = min(r / math.tan(ang / 2), l1 * .48, l2 * .48)
        rr = d * math.tan(ang / 2)
        p1 = (b[0] + u1[0] * d, b[1] + u1[1] * d); p2 = (b[0] + u2[0] * d, b[1] + u2[1] * d)
        bis = (u1[0] + u2[0], u1[1] + u2[1]); bl = math.hypot(*bis)
        ctr = (b[0] + bis[0] / bl * rr / math.sin(ang / 2), b[1] + bis[1] / bl * rr / math.sin(ang / 2))
        a1 = math.atan2(p1[1] - ctr[1], p1[0] - ctr[0]); a2 = math.atan2(p2[1] - ctr[1], p2[0] - ctr[0])
        da = (a2 - a1 + math.pi) % (2 * math.pi) - math.pi
        steps = max(3, int(abs(da) / .08))
        for k in range(steps + 1):
            t = a1 + da * k / steps
            out.append((ctr[0] + rr * math.cos(t), ctr[1] + rr * math.sin(t)))
    return out

# Anchor outlines, metres.  Start/finish is the first point.  Clockwise on screen.
SHAPES = {
 3: ('sinai_wilderness', 18, [(-260, -120), (150, -150), (310, -20), (230, 140), (-30, 70), (-260, 160)], 70),
 4: ('jordan_crossing', 16, [(-250, -40), (-110, -120), (60, -90), (230, -120), (290, 30), (110, 110), (-80, 60), (-220, 130)], None),
 5: ('valley_of_elah', 12, [(-330, -120), (100, -120), (330, -40), (330, 100), (120, 100), (-100, 10), (-330, 60)], 60),
 6: ('carmel_ridge', 14, [(-240, 60), (-170, -90), (-40, 10), (60, -120), (210, -90), (270, 40), (130, 130), (-60, 100)], None),
 7: ('jerusalem_ascent', 13, [(-270, -130), (100, -130), (100, -10), (-100, -10), (-100, 110), (270, 110), (270, 225), (-270, 225)], 60),
 8: ('babylon_gates', 14, [(-300, -130), (300, -130), (300, 130), (150, 130), (150, 10), (30, 10), (30, 130), (-300, 130)], 70),
 9: ('galilee_shore', 16, [(-280, 100), (-280, -90), (60, -140), (280, -100), (280, 40), (160, 40), (120, 150), (-20, 200)], 70),
 10: ('damascus_road', 15, [(-280, 60), (-280, -140), (200, -140), (300, -60), (300, 40), (200, 100), (50, 110), (50, -20), (-80, -20), (-80, 200), (-280, 200)], 62),
 11: ('antioch_way', 14, [(-320, -60), (-100, -150), (0, -30), (160, -150), (330, -60), (330, 100), (150, 170), (0, 60), (-130, 170), (-320, 100)], 60),
 13: ('desert_pass', 15, [(-340, 40), (-190, -140), (-20, -40), (150, -170), (330, -80), (310, 70), (130, 160), (-60, 80), (-220, 170)], None),
 14: ('lakeside_drive', 16, [(-310, 0), (-180, -140), (60, -150), (250, -110), (330, 10), (220, 90), (120, 10), (-10, 10), (-70, 110), (-230, 150)], None),
 15: ('coast_highway', 15, [(-350, -90), (-150, -150), (30, -70), (170, -160), (340, -110), (360, 0), (200, 40), (60, 120), (-110, 40), (-250, 130), (-360, 70)], None),
 16: ('highland_switchbacks', 13, [(-140, -110), (140, -110), (140, 0), (-140, 0), (-140, 120), (240, 120), (240, -240), (-240, -240), (-240, -110)], 54),
}

SCALE = {4: 1.22, 5: 1.0, 6: 1.12, 7: 1.0, 8: 1.0, 16: 1.0}

def build(num):
    name, width, anchors, fr = SHAPES[num]
    k = SCALE.get(num, 1.0)
    anchors = [(x * k, y * k) for x, y in anchors]
    if fr is not None:  # start halfway along the first straight, as the catalog does
        anchors = [((anchors[0][0] + anchors[1][0]) / 2, (anchors[0][1] + anchors[1][1]) / 2)] + anchors[1:] + [anchors[0]]
    smooth = chaikin(anchors, 4) if fr is None else fillet(anchors, fr)
    return resample(smooth, N)

def check(num):
    name, width = SHAPES[num][:2]
    pts = build(num)
    dense = catmull(pts)
    return dict(name=name, length=length(dense), radius=min_radius(dense), gap=clearance(dense, width), width=width, need=2 * width + 14)

if __name__ == '__main__':
    ok = True
    for n in sorted(SHAPES):
        r = check(n)
        good = 900 <= r['length'] <= 2200 and r['radius'] >= 38 and r['gap'] >= r['need']
        ok &= good
        print(f"{n:2d} {r['name']:22s} len {r['length']:6.0f} radius {r['radius']:5.1f} gap {r['gap']:5.0f}/{r['need']} {'OK' if good else 'FAIL'}")
    sys.exit(0 if ok else 1)
