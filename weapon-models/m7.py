"""SIG Sauer M7 (MCX-SPEAR, 13 in barrel, SLX suppressor), 6.8x51mm.

Bore axis is z = 0; x = 0 is the rear face of the receiver. Dimensions in mm,
proportions taken from the US Army reference photograph of the M7.
"""
from math import radians

from mathutils import Matrix

import gunkit as k
from gunkit import (box, cbox, ccyl, cslot_y, cslot_z, cut, cyl, fillet, lathe,
                    prism, prism_x, rail, strip)


def build(M, col):
    root = k.empty("SIG_M7", col)
    k.begin("M7_", root, col)
    AN, PO, MG = M["coyote_ano"], M["coyote_poly"], M["coyote_mag"]
    ST, RB, SU = M["steel"], M["rubber"], M["suppressor"]

    # ---- upper receiver
    up = prism_x("upper", [(-16, -26), (-16, 18), (-11, 27), (11, 27), (16, 18), (16, -26)],
                 0, 247, AN, bevel=0.8)
    cut(up, [
        cbox(139, 221, -20, -13, -9, 12),                       # ejection port
        cbox(110, 238, 14.2, 20, 6, 13),                        # side charging-handle track
        cbox(20, 116, -20, -15.2, -21, 12),                     # lightening panels
        cbox(20, 100, 15.2, 20, -21, 1),
        prism("c", [(-5, 40), (-5, 16), (0, 16), (26, 28), (26, 40)], 80, raw=True),  # rear slope
    ])
    box("port_door", 139.5, 220.5, -15.4, -13, -8.5, 11.5, ST, bevel=0.6)
    cyl("port_door_hinge", (139.5, -15.6, -9), (220.5, -15.6, -9), 1.7, ST, segs=12, bevel=0)
    box("ch_track", 111, 237, 14.0, 14.5, 6.5, 12.5, ST, bevel=0)
    box("brass_deflector", 119, 138, -22, -15, -9, 10, AN, bevel=2.5, segs=3)
    box("side_charging_handle", 216, 231, 14.2, 34, 4.5, 14.5, ST, bevel=2, segs=3)
    box("rear_charging_handle", -7, 6, -27, 27, 12, 21, ST, bevel=1.5)
    for sgn, side in ((1, "l"), (-1, "r")):
        box("rear_ch_latch_" + side, -8, 14, min(sgn * 20, sgn * 31), max(sgn * 20, sgn * 31), 13, 20,
            ST, bevel=1.2)

    # ---- lower receiver
    prism("lower", fillet([(0, -26), (238, -26), (240, -37, 2), (229, -45, 3), (229, -88, 2),
                           (152, -83, 2), (152, -60, 3), (96, -57), (52, -57, 4), (0, -42, 3)]),
          31, AN, bevel=0.8)
    prism("magwell", fillet([(150, -41, 3), (231, -41, 3), (230.5, -89, 2), (150, -84, 2)]),
          35, AN, bevel=1.2)
    for i in range(4):
        box(f"magwell_rib_{i}", 229.5, 232.4, -13 + i * 7.4, -9.2 + i * 7.4, -84, -48, AN, bevel=0.5)
    prism("trigger_guard", strip([(97, -55), (99, -78), (106, -83.5), (144, -83.5), (152.5, -75)], -3),
          13, AN, bevel=0.6)
    prism("trigger", [(113, -56), (120, -56), (118.5, -65), (115, -74), (111.5, -79.5),
                      (108.5, -78), (111.5, -70), (112.5, -63)], 7, ST, bevel=1.0)
    for n, x in (("pivot_pin", 234), ("takedown_pin", 27)):
        cyl(n, (x, -16.3, -33), (x, 16.3, -33), 3.6, ST, bevel=0.4)
    for sgn, side in ((1, "l"), (-1, "r")):
        cyl("selector_" + side, (85, sgn * 15, -43), (85, sgn * 17.9, -43), 6.5, ST, bevel=0.5)
        box("selector_lever_" + side, 62, 86, min(sgn * 16, sgn * 19.3), max(sgn * 16, sgn * 19.3),
            -46, -40.5, ST, bevel=1.0)
    prism("mag_release", k.stadium(146, -45, 13, 9), 3.6, ST, y=-17.2, bevel=0.8)
    box("bolt_release_r", 128, 140, -18.4, -15.5, -38, -31, ST, bevel=1.0)
    box("bolt_catch", 128, 141, 15.8, 19.5, -40, -18, ST, bevel=1.4)
    box("mag_release_ambi", 146, 176, 17.2, 19.6, -45, -39, ST, bevel=1.0)

    # ---- pistol grip
    prism("grip", fillet([(98, -52), (97, -66, 8), (78, -146, 8), (30, -148, 8), (40, -100, 40),
                          (46, -72, 20), (34, -58, 5), (44, -50), (60, -52)]),
          28, PO, bevel=3.5, segs=3)

    # ---- magazine (20 rd, SR-25 pattern)
    prism("magazine", fillet([(157, -60), (226, -60), (227, -100), (229, -150, 3),
                              (159, -150, 3), (157, -100)]), 26, MG, bevel=1.5)
    prism("mag_baseplate", fillet([(155.5, -148), (232.5, -148), (232.5, -155.5, 2), (155.5, -155.5, 2)]),
          29.5, MG, bevel=1.2)
    for i in range(4):
        z = -112 - i * 9
        box(f"mag_rib_{i}", 162, 224, -13.7, 13.7, z, z + 3.5, MG, bevel=0.5)

    # ---- free-float M-LOK handguard
    outer = [(-11, 27), (11, 27), (20, 16), (20, -10), (10, -22), (-10, -22), (-20, -10), (-20, 16)]
    inner = [(-9, 24.5), (9, 24.5), (17.5, 15), (17.5, -9), (9, -19.5), (-9, -19.5), (-17.5, -9), (-17.5, 15)]
    hg = prism_x("handguard", outer, 247, 513, AN, bevel=0.5)
    cutters = [prism_x("c", inner, 250, 520, raw=True),
               prism("c", [(499, -24), (514.5, 30), (530, 30), (530, -24)], 80, raw=True)]
    for i in range(6):
        cx = 262 + 40 * i + 16
        cutters.append(cslot_y(cx, -1.5 + 4.5, 32, 7))
        if i:
            cutters.append(cslot_z(cx, 0, 32, 7, -40, -12))
        for ang, cy, cz, w, ln in ((39.3, 15.5, 21.5, 4.6, 26), (140.7, -15.5, 21.5, 4.6, 26),
                                   (-39.8, 15, -16, 6.5, 30), (219.8, -15, -16, 6.5, 30)):
            xf = Matrix.Translation((cx, cy, cz)) @ Matrix.Rotation(radians(ang), 4, "X")
            cutters.append(cslot_y(0, 0, ln, w, -8, 8, xf=xf))
    cut(hg, cutters)
    prism("handguard_shroud", fillet([(247, -6), (303, -6), (290, -31, 4), (247, -31)]), 40, AN, bevel=3, segs=3)
    for i, x in enumerate((256, 276)):
        cyl(f"handguard_screw_{i}", (x, -20.6, -19), (x, 20.6, -19), 2.8, ST, segs=12, bevel=0.4)
    cyl("handguard_qd", (500, -20.4, 6), (500, 20.4, 6), 5, ST, segs=20, bevel=0.4)

    rail("rail_top", 30, 510, 36.5, AN)

    # ---- barrel, gas system
    lathe("barrel", [(215, 12.5), (262, 12.5), (268, 10), (540, 10)], ST)
    lathe("gas_block", [(418, 14), (444, 14)], ST)
    box("gas_block_tower", 420, 442, -6.5, 6.5, 0, 16, ST, bevel=1)
    cyl("gas_piston", (248, 0, 14.5), (450, 0, 14.5), 5.5, ST)
    cyl("gas_valve", (450, 0, 14.5), (464, 0, 14.5), 6.6, ST, bevel=0.8)

    # ---- SLX suppressor: black locking collar, coyote body
    col_ = lathe("suppressor_collar", [(533, 11), (533, 17), (537, 20.4), (571, 20.4), (574, 18.5)],
                 ST, segs=64, bevel=0.5)
    cutters = []
    for i in range(18):
        c = cbox(540, 568, -1.7, 1.7, 19.2, 24)
        c.data.transform(Matrix.Rotation(radians(i * 20), 4, "X"))
        cutters.append(c)
    cut(col_, cutters)
    sup = lathe("suppressor", [(573, 16), (573, 19), (575, 20.2), (686, 20.2), (687, 19.5), (689, 19.5),
                               (690, 20.2), (696, 20.2), (699, 18.6), (699, 6), (670, 6)],
                SU, segs=64, bevel=0.5)
    cutters = []
    for i in range(8):
        c = ccyl((688, 0, 13), (705, 0, 13), 2.2, segs=16)
        c.data.transform(Matrix.Rotation(radians(i * 45 + 22.5), 4, "X"))
        cutters.append(c)
    cut(sup, cutters)

    # ---- folding, collapsing stock
    box("stock_hinge", -24, 0, -15, 15, -36, 21, AN, bevel=1.2)
    cyl("stock_hinge_pin", (-12, 16.5, -32), (-12, 16.5, 18), 4.5, ST, bevel=0.6)
    for i, z in enumerate((-22, 8)):
        box(f"stock_hinge_knuckle_{i}", -21, -3, -16.6, 16.6, z - 6, z + 6, ST, bevel=1.0)
    lathe("stock_tube", [(-190, 15), (-24, 15)], AN, origin=(0, 0, 5), bevel=0.8)
    sb = prism("stock_body", fillet([(-78, 21, 3), (-206, 22, 3), (-209, -78, 5), (-200, -83, 4),
                                     (-80, -33, 6), (-76, -12, 3)]), 36, PO, bevel=2.5, segs=3)
    cut(sb, [prism("c", fillet([(-192, -15), (-104, -15), (-104, -29.5), (-192, -66)], 5), 80, raw=True)])
    prism("butt_pad", fillet([(-207, 23), (-210, -82), (-217, -80, 4), (-215, 21, 4)]),
          37, RB, bevel=2, segs=3)
    box("stock_lever", -146, -120, -6, 6, -18, -13, ST, bevel=1.5)
    for sgn, side in ((1, "l"), (-1, "r")):
        cyl("qd_socket_" + side, (-186, sgn * 17.4, 3), (-186, sgn * 18.6, 3), 6, ST, bevel=0.4)

    # ---- folded back-up sights
    for n, x in (("buis_rear", 62), ("buis_front", 420)):
        box(n, x, x + 26, -9, 9, 36.5, 43, ST, bevel=1.2)
        cyl(n + "_pivot", (x + 22, -10.5, 40.5), (x + 22, 10.5, 40.5), 3.2, ST)

    # ---- XM157-style fire-control optic (separate objects, easy to hide)
    OP, GL = M["optic"], M["lens"]
    zc = 83
    box("optic_mount", 100, 214, -11, 11, 36.5, 48, OP, bevel=1.5)
    for x in (112, 200):
        cyl(f"optic_clamp_{x}", (x, 11, 42), (x, 19, 42), 6, ST, segs=6, bevel=0.6)
    for i, x in enumerate((128, 190)):
        box(f"optic_ring_{i}", x - 10, x + 10, -13, 13, 47, 64, OP, bevel=2)
    lathe("optic_ocular", [(36, 19), (30, 19), (28, 20.5), (28, 23), (62, 23.5), (68, 20.5), (92, 20.5)],
          OP, origin=(0, 0, zc), bevel=0.8)
    cyl("optic_lens_rear", (35.5, 0, zc), (36.5, 0, zc), 18.9, GL, segs=48, bevel=0)
    cyl("optic_power_ring", (92, 0, zc), (106, 0, zc), 22.5, ST, segs=48, bevel=1)
    box("optic_throw_lever", 96, 103, -3, 3, zc + 21, zc + 30, ST, bevel=1.2)
    cyl("optic_tube", (104, 0, zc), (128, 0, zc), 17.5, OP, segs=40, bevel=0.5)
    sect = fillet([(-26, 60), (26, 60), (26, 106), (-26, 106)], 6)
    prism_x("optic_body", sect, 125, 216, OP, bevel=1.5)
    prism("optic_computer", fillet([(120, 104), (204, 104), (199, 135, 4), (127, 138, 4)]),
          46, OP, bevel=2.5, segs=3)
    ob = prism_x("optic_objective", fillet([(-22, 61), (22, 61), (22, 105), (-22, 105)], 9),
                 214, 289, OP, bevel=1.2)
    cut(ob, [ccyl((283, 0, zc), (295, 0, zc), 18.6, segs=40)])
    cyl("optic_lens_front", (282.5, 0, zc), (283.5, 0, zc), 18.5, GL, segs=48, bevel=0)
    cyl("optic_dial", (192, -26, 78), (192, -37, 78), 14, OP, segs=40, bevel=1.2)
    cyl("optic_dial_cap", (192, -37, 78), (192, -39.5, 78), 7, OP, segs=32, bevel=0.6)
    cyl("optic_turret_wind", (148, -26, zc), (148, -34, zc), 10, OP, segs=32, bevel=1)
    cyl("optic_battery", (140, 30, 76), (186, 30, 76), 8.5, OP, segs=24, bevel=1)
    for i in range(3):
        box(f"optic_button_{i}", 140 + i * 15, 150 + i * 15, 25.5, 27.8, 92, 100, RB, bevel=0.8)
    return root
