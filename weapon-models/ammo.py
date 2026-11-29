"""Cartridges, modelled to drawing dimensions (mm). Axis +X, base at x = 0."""
from math import sqrt

import bmesh

import gunkit as k


def _ogive(x0, L, R, meplat, mi, n=14):
    """Tangent ogive from radius R at x0 down to a small flat tip at x0 + L."""
    rho = (R * R + L * L) / (2 * R)
    pts = []
    for i in range(n + 1):
        s = L * i / n
        r = sqrt(max(rho * rho - s * s, 0.0)) - (rho - R)
        if r <= meplat:
            break
        pts.append((x0 + s, r, mi))
    pts.append((x0 + L, meplat, mi))
    return pts


def round_68x51(M):
    """6.8x51mm (.277 SIG Fury) hybrid-case round: steel head, brass body."""
    H, B, C, T, P = 0, 1, 2, 3, 4
    prof = [
        (0.15, 0.0, P), (0.15, 2.45, P), (0.45, 2.62, H), (0.0, 2.85, H),
        (0.0, 5.55, H), (0.45, 6.005, H), (1.37, 6.005, H), (1.65, 5.2, H),
        (3.0, 5.2, H), (4.1, 5.975, H), (9.3, 5.95, H), (9.42, 5.82, H),
        (9.7, 5.82, B), (9.82, 5.945, B),
        (39.0, 5.775, B), (39.6, 5.74, B), (40.2, 5.6, B),
        (44.1, 4.03, B), (44.7, 3.9, B), (45.3, 3.885, B),
        (51.0, 3.885, B), (51.18, 3.8, B), (51.18, 3.52, C), (54.4, 3.52, C),
    ]
    og = _ogive(54.4, 17.36, 3.52, 0.42, C, n=18)
    split = 71.76 - 6.2  # exposed steel penetrator tip
    body = [p for p in og if p[0] < split]
    tip = [(p[0], p[1], T) for p in og if p[0] >= split]
    rs = body[-1][1]
    prof += body + [(split, rs - 0.12, T)] + tip
    bm = k.lathe_bm(bmesh.new(), prof, segs=64)
    return k._mk(bm, "round_6.8x51mm",
                 [M["case_steel"], M["brass"], M["copper"], M["tip_steel"], M["primer"]],
                 bevel=0, angle=28)


def round_545x39(M):
    """5.45x39mm 7N6-style round: lacquered steel case, red sealant."""
    K, C, P, R = 0, 1, 2, 3
    prof = [
        (0.12, 0.0, P), (0.12, 2.1, P), (0.32, 2.22, R), (0.0, 2.5, K),
        (0.0, 4.6, K), (0.4, 5.0, K), (1.5, 5.0, K), (1.78, 4.35, K),
        (2.9, 4.35, K), (3.7, 5.0, K),
        (30.0, 4.64, K), (30.5, 4.6, K), (31.0, 4.45, K),
        (33.0, 3.27, K), (33.5, 3.16, K), (34.0, 3.145, K),
        (39.5, 3.145, K), (39.82, 3.1, R), (40.25, 2.92, R),
        (40.35, 2.8, C), (42.6, 2.8, C),
    ]
    prof += _ogive(42.6, 14.4, 2.8, 0.42, C, n=18)
    bm = k.lathe_bm(bmesh.new(), prof, segs=64)
    return k._mk(bm, "round_5.45x39mm",
                 [M["lacquer"], M["copper_wash"], M["primer_brass"], M["sealant"]],
                 bevel=0, angle=28)
