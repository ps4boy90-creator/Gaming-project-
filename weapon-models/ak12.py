"""Kalashnikov AK-12 (6P70, 2018 pattern), 5.45x39mm.

Bore axis is z = 0; x = 0 is the rear face of the receiver. Dimensions in mm,
proportions taken from the Kalashnikov Concern reference photograph.
"""
from math import cos, radians, sin

from mathutils import Matrix

import gunkit as k
from gunkit import (arc_poly, box, cbox, ccyl, cslot_y, cut, cyl, fillet, lathe,
                    prism, prism_x, rail, strip)


def build(M, col):
    root = k.empty("AK_12", col)
    k.begin("AK12_", root, col)
    ST, PO, MG = M["ak_steel"], M["ak_poly"], M["ak_mag"]
    BC, RB = M["bolt"], M["rubber"]

    # ---- stamped receiver
    rc = prism("receiver", fillet([(0, 16), (258, 16), (258, -36), (10, -36, 3), (0, -28)]),
               33, ST, bevel=0.8)
    cut(rc, [cslot_y(184, -15, 26, 10, -30, -15.6), cslot_y(184, -15, 26, 10, 15.6, 30)])
    for i, (x, z, r) in enumerate([(8, 6, 2.4), (8, -18, 2.4), (24, -6, 2.4), (238, 2, 2.4),
                                   (248, -26, 2.4), (228, -26, 2.4), (96, -14, 2.8), (118, -17, 2.8),
                                   (78, -28, 2.2), (160, -28, 2.2)]):
        cyl(f"rivet_{i}", (x, -17.1, z), (x, 17.1, z), r, ST, segs=16, bevel=0.5)

    # ---- hinged top cover with rail, bolt carrier showing through the port
    tc = prism_x("top_cover", [(-16.5, 15), (-16.5, 27), (-11, 36), (11, 36), (16.5, 27), (16.5, 15)],
                 6, 244, ST, bevel=0.8)
    cut(tc, [cbox(150, 250, -20, -9.5, 14, 25),
             prism("c", [(-5, 60), (-5, 21), (8, 21), (42, 37), (42, 60)], 80, raw=True)])
    box("cover_hinge", 244, 258, -16.5, 16.5, 15.5, 38, ST, bevel=1.5)
    box("bolt_carrier", 150.5, 243.8, -15.4, -9, 16, 24.6, BC, bevel=0)
    cyl("charging_handle", (236, -14, 20.5), (236, -42, 20.5), 5.4, BC, bevel=1.5, segs=20)
    rail("rail_cover", 68, 242, 43, ST, h=7)

    # rear aperture sight on the back of the cover rail
    box("rear_sight_base", 44, 68, -12, 12, 36, 46, ST, bevel=1.2)
    for y in (-9.6, 9.6):
        prism(f"rear_sight_ear_{y > 0:d}", fillet([(46, 45), (48, 58, 3), (64, 58, 3), (66, 45)]),
              2.6, ST, y=y, bevel=0.4)
    lathe("rear_sight_aperture", [(54, 2.0), (54, 5.6), (58, 5.6), (58, 2.0)], ST,
          origin=(0, 0, 52), closed=True, segs=32, bevel=0.3)
    cyl("rear_sight_knob", (56, -12, 41), (56, -18.5, 41), 5, ST, segs=20, bevel=0.6)

    # ---- polymer handguards (hollow)
    lo = prism_x("handguard_lower", [(-21, 3), (-22, -18), (-14, -33), (14, -33), (22, -18), (21, 3)],
                 258, 416, PO, bevel=1.2)
    cut(lo, [prism_x("c", [(-18, 6), (-19, -17), (-12, -30), (12, -30), (19, -17), (18, 6)], 256, 418, raw=True),
             cslot_y(339, -13, 124, 6, -30, -20.3), cslot_y(339, -13, 124, 6, 20.3, 30)])
    hi = prism_x("handguard_upper", [(-21, 3.6), (-21, 26), (-12, 36), (12, 36), (21, 26), (21, 3.6)],
                 258, 416, PO, bevel=1.2)
    cs = [prism_x("c", [(-18, 1), (-18, 25), (-10.5, 33), (10.5, 33), (18, 25), (18, 1)], 256, 418, raw=True)]
    for i in range(7):
        xf = Matrix.Translation((296 + 10.5 * i, 0, 17)) @ Matrix.Rotation(radians(-62), 4, "Y")
        cs.append(cslot_y(0, 0, 14, 4.2, xf=xf))
    cut(hi, cs)
    rail("rail_handguard_top", 262, 414, 43, PO, h=7)
    rail("rail_handguard_bottom", 296, 412, -40, PO, h=7, flip=True)
    rail("rail_handguard_right", 372, 414, 16, PO, h=7, y=-27, roll=90)
    rail("rail_handguard_left", 372, 414, 16, PO, h=7, y=27, roll=-90)
    prism_x("handguard_cap", [(-20, 30), (-21, -17), (-13, -31), (13, -31), (21, -17), (20, 30)],
            416, 421, ST, bevel=0.8)

    # ---- barrel, exposed gas tube, gas block with front sight
    lathe("barrel", [(238, 8.5), (424, 8.5), (428, 7.5), (584, 7.5)], ST)
    cyl("gas_tube", (258, 0, 22), (510, 0, 22), 5.6, ST)
    lathe("gas_block", [(507, 12), (537, 12)], ST, bevel=1.2)
    box("gas_block_web", 509, 535, -8, 8, 0, 31, ST, bevel=1.5)
    cyl("gas_chamber", (504, 0, 22), (536, 0, 22), 8.2, ST, bevel=1.0)
    box("front_sight_base", 512, 534, -9, 9, 28, 40, ST, bevel=1.2)
    for y in (-7.6, 7.6):
        prism(f"front_sight_ear_{y > 0:d}", fillet([(513, 38), (515, 57, 3), (531, 57, 3), (533, 38)]),
              2.6, ST, y=y, bevel=0.4)
    cyl("front_sight_post", (523, 0, 39), (523, 0, 53), 1.3, ST, segs=12, bevel=0)
    box("bayonet_lug", 492, 522, -4, 4, -30, -6, ST, bevel=1.2)
    cyl("rod_stop", (486, 0, -24), (500, 0, -24), 4.2, ST, segs=16, bevel=0.6)

    # ---- quick-detach muzzle brake with crown
    lathe("muzzle_collar", [(578, 9.6), (606, 9.6)], ST, bevel=0.8)
    box("muzzle_lug", 586, 598, -3, 3, -16, -8, ST, bevel=0.8)
    mb = lathe("muzzle_brake", [(604, 8), (604, 10.8), (671, 10.8), (675, 13), (703, 13), (707, 12),
                                (707, 9.5), (690, 9.5), (690, 4.2), (625, 4.2)], ST, bevel=0.4)
    cs = [cslot_y(684, 0, 13, 12), cslot_y(640, 0, 26, 5.5)]
    cs += [ccyl((x, 0, 0), (x, 0, 20), 1.9, segs=12) for x in (620, 660)]
    for i in range(6):
        c = cbox(698, 712, -2.7, 2.7, 8, 16)
        c.data.transform(Matrix.Rotation(radians(i * 60 + 30), 4, "X"))
        cs.append(c)
    cut(mb, cs)

    # ---- 30 rd polymer magazine (arc about a centre ahead of the rifle)
    C, R, T = (699.0, 9.3), 520.0, 33.0
    prism("magazine", arc_poly(C, R - T, R + T, 3.5, 24.0, 28), 26, MG, bevel=1.5)
    prism("mag_floorplate", arc_poly(C, R - T - 2.5, R + T + 2.5, 24.0, 24.8, 2), 30, MG, bevel=1.2)
    a, i = 7.4, 0
    while a < 23.5:                       # waffle grid: cross ribs ...
        prism(f"mag_rib_{i}", arc_poly(C, R - T + 4, R + T - 4, a, a + 0.28, 2), 27.4, MG, bevel=0.3, segs=1)
        a += 2.0
        i += 1
    for j, r in enumerate((R - 11, R + 11)):  # ... and two lengthwise ribs
        prism(f"mag_spine_{j}", arc_poly(C, r - 1.2, r + 1.2, 7.4, 23.7, 20), 27.4, MG, bevel=0.3, segs=1)

    # ---- pistol grip, trigger group
    prism("grip", fillet([(68, -33), (67, -46, 6), (61, -60, 10), (63, -80, 30), (58, -118, 40),
                          (60, -150, 8), (-6, -153, 8), (4, -112, 40), (11, -66, 30), (8, -44, 5),
                          (16, -33)]), 30, PO, bevel=3.5, segs=3)
    prism("trigger_guard", strip([(67.5, -42), (69, -70.5), (135, -70.5), (141.5, -38)], -2.5),
          17, ST, bevel=0.5)
    prism("mag_catch", [(134, -37), (142, -37), (142.5, -60), (139, -66), (135, -61)], 14, ST, bevel=1.0)
    prism("trigger", [(93, -34), (100, -34), (99, -46), (95, -56), (91, -61.5),
                      (88.5, -59.5), (92, -50), (93, -42)], 7, ST, bevel=1.0)

    # ---- selector lever (right side), shown on "safe"
    px, pz, ang = 57.0, -11.0, radians(-11)
    local = fillet([(-9, -9), (-9, 9), (8, 10), (30, 6.5), (98, 5.5), (101, -4.5), (48, -5.5),
                    (45, -16, 3), (23, -16, 3), (19, -8.5), (6, -10)], 1.5, n=3)
    pts = [(px + x * cos(ang) + z * sin(ang), pz - x * sin(ang) + z * cos(ang)) for x, z in local]
    prism("selector", pts, 1.8, ST, y=-17.5, bevel=0.4, segs=1)
    cyl("selector_pivot", (px, -16.5, pz), (px, -19.8, pz), 5, ST, segs=20, bevel=0.6)

    # ---- side-folding, telescoping stock
    box("stock_hinge", -22, 0, -16.5, 16.5, -30, 16, ST, bevel=1.0)
    cyl("stock_hinge_pin", (-11, 17.5, -28), (-11, 17.5, 14), 4.5, ST, bevel=0.6)
    lathe("stock_tube", [(-200, 12.5), (-22, 12.5)], ST, origin=(0, 0, -14), bevel=0.8)
    sb = prism("stock_body", fillet([(-69, 4, 3), (-222, 4, 3), (-225, -116, 5), (-216, -121, 4),
                                     (-192, -117, 4), (-84, -51, 6), (-69, -45, 3)]),
               36, PO, bevel=2.5, segs=3)
    cut(sb, [prism("c", fillet([(-203, -41), (-108, -41), (-108, -53), (-203, -108)], 5), 80, raw=True)])
    prism("butt_pad", fillet([(-223, 5), (-226, -119), (-233, -117, 4), (-231, 3, 4)]),
          37, RB, bevel=2, segs=3)
    for i in range(9):
        box(f"butt_rib_{i}", -234.2, -231, -15, 15, -110 + i * 12.5, -104 + i * 12.5, RB, bevel=0.8)
    box("stock_latch", -146, -120, -6, 6, -45, -40, ST, bevel=1.5)
    cyl("sling_loop", (-30, -17, -22), (-30, -22, -22), 5, ST, segs=16, bevel=0.6)
    return root
