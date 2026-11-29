"""SIG Sauer M7 (MCX-SPEAR, 13 in barrel, SLX suppressor), 6.8x51mm.

Bore axis is z = 0; x = 0 is the rear face of the receiver. Dimensions in mm,
measured off the US Army reference photograph of the M7.
"""
from math import radians

from mathutils import Matrix

import gunkit as k
from gunkit import (both_sides, box, cbox, ccyl, cprism, cslot_y, cslot_z, cut, cyl, fillet,
                    lathe, prism, prism_x, prism_z, rail, stadium, strip)


def build(M, col):
    root = k.empty("SIG_M7", col)
    k.begin("M7_", root, col)
    AN, PO, MG, GR = M["coyote_ano"], M["coyote_poly"], M["coyote_mag"], M["coyote_grip"]
    ST, RB, SU, BK = M["steel"], M["rubber"], M["suppressor"], M["black_ano"]

    # ------------------------------------------------------------ upper receiver
    up = prism_x("upper", [(-15.5, -24), (-15.5, 22), (-12, 28.5), (12, 28.5), (15.5, 22), (15.5, -24)],
                 0, 245, AN, bevel=0.8)
    cut(up, [
        cbox(110, 238, 13.8, 20, 6, 13),                                   # side charging-handle track
        cbox(34, 112, -20, -14.8, -18, 16), cbox(34, 100, 14.8, 20, -18, 1),  # lightening panels
        cprism([(-5, 45), (-5, 14), (0, 14), (24, 29), (24, 45)]),         # rear slope
    ])
    prism("upper_ledge", [(26, 21.5), (243, 21.5), (236, 28.6), (26, 28.6)], 33.2, AN, bevel=0.6)
    pb = box("port_boss", 133.5, 228, -17.2, -15, -16, 14, AN, bevel=1.0)
    cut(pb, [cbox(139, 222.5, -20, -15.9, -12.3, 10.3)])
    box("port_door", 139.3, 222.2, -16.9, -15.6, -12, 10, BK, bevel=0.5)
    box("port_door_latch", 175, 187, -17.6, -16.6, 2, 10, BK, bevel=0.6)
    for i in range(2):
        box(f"port_door_rib_{i}", 146 + i * 45, 170 + i * 45, -17.3, -16.6, -9.5, 6.5, BK, bevel=0.5)
    cyl("port_door_hinge", (139.3, -17, -12.6), (222.2, -17, -12.6), 1.8, BK, segs=12, bevel=0)
    prism_z("brass_deflector", fillet([(119, -15), (139, -15), (139, -23.5), (131, -24, 3), (120, -17.5, 2)]),
            -8, 15, AN, bevel=1.2)
    box("deflector_bumper", 136.5, 139.6, -23.2, -16, -6, 13, RB, bevel=0.6)
    box("ch_track", 111, 237, 13.6, 14.1, 6.5, 12.5, BK, bevel=0)
    prism_z("side_charging_handle", fillet([(214, 13.9), (232, 13.9), (232, 22), (226, 34, 3), (219, 34, 3),
                                           (214, 22)]), 4.5, 14.5, BK, bevel=1.5, segs=3)
    box("rear_charging_handle", -6, 10, -26, 26, 13, 21.5, BK, bevel=1.5)
    for sgn, side in ((1, "l"), (-1, "r")):
        prism_z("rear_ch_latch_" + side,
                [(-7, sgn * 18), (16, sgn * 18), (20, sgn * 24), (8, sgn * 31), (-7, sgn * 31)][::sgn],
                13.5, 21, BK, bevel=1.2)

    # ------------------------------------------------------------ lower receiver
    prism("lower", fillet([(0, -24), (238, -24), (240, -33, 2), (230, -40, 3), (229, -64),
                           (153, -78), (151, -58, 3), (96, -57), (48, -52, 5), (0, -36, 3)]),
          31, AN, bevel=0.8)
    # raised rear tower: gives the curved upper/lower parting line
    prism("lower_tower", fillet([(-0.3, -36), (-0.3, -2), (22, -2, 10), (38, -10, 16), (52, -24.5), (52, -36)]),
          32.4, AN, bevel=0.7)
    prism("magwell", fillet([(152, -29, 3), (230, -29, 3), (230, -67.5, 2), (151, -82.5, 2)]),
          34.2, AN, bevel=1.2)
    prism("magwell_flare", fillet([(150.6, -66), (230.6, -58), (230.6, -67.8, 2), (150.6, -82.9, 2)]),
          37, AN, bevel=1.4)
    for i in range(4):
        box(f"magwell_rib_{i}", 229.5, 232.2, -13 + i * 7.4, -9.2 + i * 7.4, -63, -34, AN, bevel=0.5)
    for r0, r1 in ((8.2, 9.6), (5.4, 6.2)):
        lathe(f"magwell_roundel_{int(r0)}", [(0, r0), (0, r1), (0.9, r1), (0.9, r0)], AN,
              origin=(191, -17.6, -44), axis="Y", closed=True, segs=40, bevel=0.2)
    prism("trigger_guard", strip([(96.5, -56), (98, -76), (104, -82.3), (135, -83.3), (151, -79.5)], -3.2),
          14, AN, bevel=0.8)
    prism("trigger", [(112, -56), (119.5, -56), (118.5, -64), (116, -72), (112.5, -78.5),
                      (109.5, -77.5), (112, -70), (112.8, -63)], 7, BK, bevel=1.0)
    cyl("pivot_pin", (234, -16.3, -30), (234, 16.3, -30), 3.8, BK, bevel=0.4)
    cyl("takedown_pin", (64.8, -16.4, -30), (64.8, 16.4, -30), 5.2, BK, bevel=0.5)
    for sgn, side in ((1, "l"), (-1, "r")):
        lathe("qd_socket_" + side, [(0, 4.2), (0, 7.2), (1.4, 7.2), (1.4, 4.2)], BK,
              origin=(26, sgn * 16.2 - (0 if sgn > 0 else 1.4), -28), axis="Y", closed=True, segs=32, bevel=0.3)
        cyl("selector_" + side, (84.6, sgn * 15, -42), (84.6, sgn * 18, -42), 6.4, BK, bevel=0.5)
        prism("selector_lever_" + side, fillet([(79, -40), (84.6, -35, 2), (90.2, -40), (87.4, -54, 2),
                                                (81.8, -54, 2)]), 3.2, BK, y=sgn * 18.2, bevel=0.8)
    for i, (x, z, r) in enumerate([(112, -45.7, 2.0), (132, -37.8, 1.6), (58, -22, 1.6)]):
        cyl(f"fcg_pin_{i}", (x, -15.9, z), (x, 15.9, z), r, BK, segs=16, bevel=0.3)
    prism("mag_release_fence", stadium(146.8, -46.8, 23, 14.5, rot=90), 3.0, AN, y=-16.6, bevel=0.6)
    prism("mag_release", stadium(146.8, -46.8, 17.5, 9.6, rot=90), 3.4, BK, y=-17.4, bevel=0.8)
    prism("bolt_release_r", [(122, -27), (135.5, -24.5), (137, -29), (124, -32.5)], 3.4, BK, y=-17, bevel=0.8)
    box("bolt_catch", 128, 141, 15.6, 19.2, -40, -18, BK, bevel=1.4)
    box("mag_release_ambi", 146, 176, 17, 19.4, -45, -39, BK, bevel=1.0)

    # ------------------------------------------------------------ pistol grip
    gp = prism("grip", fillet([(95, -53), (93.5, -64, 6), (81, -138, 6), (77, -148.5, 6), (30, -135, 7),
                               (35, -92, 60), (38, -62, 20), (33, -46, 6), (46, -43), (60, -50)]),
               29, PO, bevel=3.0, segs=3)
    cut(gp, [cbox(93.5 + (z + 64) * 0.1645 - 1.1, 110, -30, 30, z - 1.2, z + 1.2)
             for z in [-76 - i * 6.5 for i in range(9)]])
    prism("grip_panel", fillet([(86.5, -72), (75.5, -136), (40, -126.5), (44, -74)], 5), 29.9, GR, bevel=0.5)

    # ------------------------------------------------------------ magazine (20 rd, SR-25 pattern)
    mg = prism("magazine", fillet([(155.5, -60), (227, -60), (227.5, -100), (229, -140.5, 2),
                                   (158, -151.5, 2), (155.5, -100)]), 26, MG, bevel=1.5)
    cs = []
    for y0, y1 in both_sides(12.3):
        cs += [cbox(160.5, 163.2, y0, y1, -146, -86), cbox(193, 195.7, y0, y1, -141, -86)]
    cs += [ccyl((180.5, -20, -89.5), (180.5, -10.5, -89.5), 1.6, segs=12),
           ccyl((181.5, -20, -115.5), (181.5, -10.5, -115.5), 1.6, segs=12)]
    cut(mg, cs)
    prism("mag_baseplate", fillet([(156.2, -149), (230.6, -138.4), (231.6, -144, 2), (157.2, -155.2, 2)]),
          29.5, MG, bevel=1.2)

    # ------------------------------------------------------------ skeletonised M-LOK handguard
    outer = [(-11, 28.5), (11, 28.5), (20.5, 18), (20.5, -10), (11, -21), (-11, -21), (-20.5, -10), (-20.5, 18)]
    inner = [(-9, 26), (9, 26), (18, 17), (18, -9), (10, -18.5), (-10, -18.5), (-18, -9), (-18, 17)]
    hg = prism_x("handguard", outer, 245, 534, AN, bevel=0.5)
    cs = [prism_x("c", inner, 248, 540, raw=True),
          cprism([(509.5, 60), (509.5, 15), (523, 5), (545, 5), (545, 60)])]
    for i in range(7):                                  # 3 and 6 o'clock M-LOK rows
        ln = 32 if i < 6 else 22
        cx = 264 + 40 * i + ln / 2
        cs.append(cslot_y(cx, -3, ln, 7))
        if i:
            cs.append(cslot_z(cx, 0, ln, 7, -40, -10))
    for i in range(9):                                  # slanted side windows
        cs.append(cslot_y(270 + 26.5 * i, 9.5, 19, 7, rot=32))
    for i in range(11):                                 # upper and lower chamfer rows
        cx = 268 + 21.5 * i
        for ang, cy in ((39.3, 15.75), (140.7, -15.75)):
            xf = Matrix.Translation((cx, cy, 23.25)) @ Matrix.Rotation(radians(ang), 4, "X") \
                @ Matrix.Rotation(radians(-38), 4, "Y")
            cs.append(cslot_y(0, 0, 13, 4.4, -8, 8, xf=xf))
    for i in range(6):
        cx = 300 + 40 * i
        for ang, cy in ((-40.9, 15.75), (220.9, -15.75)):
            xf = Matrix.Translation((cx, cy, -15.5)) @ Matrix.Rotation(radians(ang), 4, "X")
            cs.append(cslot_y(0, 0, 30, 6, -8, 8, xf=xf))
    cut(hg, cs)
    prism("handguard_shroud", fillet([(245, -6), (305, -6), (291, -31, 4), (245, -31)]), 41, AN, bevel=3, segs=3)
    for i, (x, z) in enumerate([(251.5, 16.4), (255, -20), (277, -20)]):
        y = 20.9 if z < 0 else 21.0
        cyl(f"handguard_screw_{i}", (x, -y, z), (x, y, z), 3.0, BK, segs=16, bevel=0.5)
        for sgn in (1, -1):
            cyl(f"handguard_screw_{i}_hex_{sgn > 0:d}", (x, sgn * (y - 0.4), z), (x, sgn * (y + 0.25), z),
                1.5, RB, segs=6, bevel=0)
    box("sling_loop_tab", 503, 514, -2.2, 2.2, 17, 27, BK, bevel=0.8)
    lathe("sling_loop", [(-1.6, 3.4), (-1.6, 6.2), (1.6, 6.2), (1.6, 3.4)], BK, origin=(516.5, 0, 22),
          axis="Y", closed=True, segs=24, bevel=0.5)
    rail("rail_top", 28, 509, 38, AN)

    # ------------------------------------------------------------ barrel, gas system
    lathe("barrel", [(215, 12.5), (262, 12.5), (268, 9.6), (540, 9.6)], ST)
    lathe("gas_block", [(418, 13.5), (444, 13.5)], ST)
    box("gas_block_tower", 420, 442, -6.5, 6.5, 0, 17, ST, bevel=1)
    cyl("gas_piston", (248, 0, 15.5), (450, 0, 15.5), 5.5, ST)
    cyl("gas_valve", (450, 0, 15.5), (466, 0, 15.5), 6.6, ST, bevel=0.8)

    # ------------------------------------------------------------ SLX suppressor
    col_ = lathe("suppressor_collar", [(531.5, 11), (531.5, 15.5), (536, 17.5), (540, 17.5), (542, 19.8),
                                       (551, 19.8), (552, 19.0), (553.5, 19.0), (554.5, 19.8), (563, 19.8),
                                       (564, 19.0), (565.5, 19.0), (566.5, 19.8), (576, 19.8), (578.5, 18.6)],
                 BK, segs=72, bevel=0.4)
    cs = []
    for i in range(12):
        c = cbox(543, 577, -2.6, 2.6, 18.9, 24)
        c.data.transform(Matrix.Rotation(radians(i * 30), 4, "X"))
        cs.append(c)
    cut(col_, cs)
    sup = lathe("suppressor", [(578, 15), (578, 17.6), (580, 18.4), (698, 18.4), (699, 18.9), (702, 18.9),
                               (703, 17.9), (703, 6), (675, 6)], SU, segs=72, bevel=0.5)
    cs = []
    for i in range(8):
        c = ccyl((692, 0, 12.2), (710, 0, 12.2), 2.0, segs=16)
        c.data.transform(Matrix.Rotation(radians(i * 45 + 22.5), 4, "X"))
        cs.append(c)
    cut(sup, cs)

    # ------------------------------------------------------------ folding, collapsing stock
    box("stock_hinge", -20, 0, -15, 15, -22, 21, BK, bevel=1.4)
    cyl("stock_hinge_pin", (-10, 16.4, -20), (-10, 16.4, 19), 4.4, BK, bevel=0.6)
    for i, z in enumerate((-12, 10)):
        box(f"stock_hinge_knuckle_{i}", -19, -2, -17, 17, z - 6, z + 6, BK, bevel=1.2)
    cyl("stock_hinge_screw", (-9, -17.6, -1), (-9, -15, -1), 3.2, ST, segs=16, bevel=0.5)
    lathe("stock_tube", [(-190, 12.8), (-20, 12.8)], AN, origin=(0, 0, 6), bevel=0.8)
    box("stock_tube_lug", -80, -40, -7, 7, -13, -5, AN, bevel=2)
    sb = prism("stock_body", fillet([(-91, 20, 4), (-207, 20, 6), (-209, -76, 5), (-203, -80, 3),
                                     (-184, -80, 4), (-88, -21, 5), (-79, -12, 3), (-79, 8, 3)]),
               36, PO, bevel=2.5, segs=3)
    cut(sb, [cprism(fillet([(-180, -15), (-112, -15), (-112, -23.5), (-180, -65)], 4)),
             cslot_y(-190.5, -44.5, 36, 5.5, rot=90),
             *[cbox(-200, -95, y0, y1, -3.5, -2.3) for y0, y1 in both_sides(17.4)]])
    prism("stock_lever", fillet([(-176, -33), (-120, -17.5), (-112.5, -17.5), (-112.5, -24), (-170, -41),
                                 (-178, -38.5)], 2), 13, PO, bevel=1.2)
    bp = prism("butt_pad", fillet([(-206.5, 21), (-208.5, -80.5), (-215.5, -78, 5), (-217, -30, 40),
                                   (-215.5, 18, 5)]), 37, RB, bevel=2, segs=3)
    cut(bp, [cbox(-222, -214.6, -30, 30, -72 + i * 7.2, -69.6 + i * 7.2) for i in range(13)])

    # ------------------------------------------------------------ folded back-up sights
    for n, x in (("buis_rear", 52), ("buis_front", 404)):
        box(n + "_base", x, x + 14, -10.8, 10.8, 37.2, 46.5, BK, bevel=1.0)
        box(n + "_arm", x + 9, x + 34, -6.5, 6.5, 39.2, 45, BK, bevel=1.2)
        cyl(n + "_pivot", (x + 9, -12.2, 43), (x + 9, 12.2, 43), 3.6, BK, bevel=0.5)
        cyl(n + "_knob", (x + 26, -6.5, 42), (x + 26, -11.5, 42), 4.2, BK, segs=16, bevel=0.5)
        cyl(n + "_clamp", (x + 5, 10.8, 40), (x + 5, 14.5, 40), 3.4, BK, segs=6, bevel=0.4)

    # ------------------------------------------------------------ XM157-style fire-control optic
    OP, GL, OK = M["optic"], M["lens"], M["optic_cap"]
    zc = 80
    mnt = prism("optic_mount", fillet([(93, 38.2), (207, 38.2), (213, 44, 2), (198, 52.5, 3), (108, 52.5, 3),
                                       (97, 45, 2)]), 24, OP, bevel=1.0)
    cut(mnt, [cslot_y(128, 45.5, 22, 5.5), cslot_y(150, 45.5, 14, 5.5), cslot_y(203, 44.5, 9, 5, rot=-35),
              cprism(fillet([(164, 48.8), (170, 42.2), (186, 42.2), (192, 48.8)], 1.5))])
    for x in (105.6, 180):
        cyl(f"optic_clamp_{int(x)}", (x, -14.5, 44.5), (x, 14.5, 44.5), 5.2, BK, segs=24, bevel=0.6)
        cyl(f"optic_clamp_{int(x)}_hex", (x, -15.2, 44.5), (x, 15.2, 44.5), 2.6, ST, segs=6, bevel=0)
    lathe("optic_ocular", [(48, 18.2), (43, 18.2), (41, 19.5), (41, 21), (60, 21.2), (62, 20.4), (64, 21.2),
                           (84, 21.2), (87, 20)], OP, origin=(0, 0, zc), bevel=0.6)
    cyl("optic_lens_rear", (47.5, 0, zc), (48.5, 0, zc), 18.1, GL, segs=48, bevel=0)
    pr = lathe("optic_power_ring", [(87, 19), (87, 22), (110.5, 22), (110.5, 19)], OP, origin=(0, 0, zc),
               bevel=0.6)
    cs = []
    for i in range(20):
        c = cbox(89, 108.5, -1.6, 1.6, 21.2, 25)
        c.data.transform(Matrix.Translation((0, 0, zc * 0.001)) @ Matrix.Rotation(radians(i * 18 + 9), 4, "X"))
        cs.append(c)
    cut(pr, cs)
    prism("optic_throw_lever", fillet([(89, zc + 21), (92, zc + 36, 3), (104, zc + 30, 3), (108, zc + 21)]),
          6, OP, bevel=1.2)
    sect = [(-28, 58), (-22, 52), (22, 52), (28, 58), (28, 86), (22, 92), (-22, 92), (-28, 86)]
    prism_x("optic_body", sect, 110.5, 275, OP, bevel=1.2)
    prism("optic_computer", fillet([(118, 88), (190, 88), (187.5, 131, 4), (152, 136, 3), (121, 126, 4)]),
          50, OP, bevel=2.5, segs=3)
    prism("optic_label", fillet([(126, 97), (182, 97), (180, 122), (127, 119)], 1.5), 50.5, OK, bevel=0.2,
          segs=1)
    cyl("optic_button", (126.5, -25.1, 100), (126.5, -27, 100), 4.2, BK, segs=24, bevel=0.5)
    ob = lathe("optic_objective", [(275, 21.5), (275, 23.2), (287, 23.2), (287, 20.6), (281.5, 20.6)],
               OK, origin=(0, 0, zc + 3), bevel=0.6)
    cyl("optic_lens_front", (281, 0, zc + 3), (282, 0, zc + 3), 20.5, GL, segs=48, bevel=0)
    cyl("optic_dial", (196, -28, zc - 1), (196, -34.5, zc - 1), 15, OP, segs=48, bevel=1.2)
    dl = cyl("optic_dial_cap", (196, -34.5, zc - 1), (196, -37.5, zc - 1), 9.2, OP, segs=40, bevel=0.6)
    cs = []
    for i in range(16):
        c = cbox(194.9, 197.1, -40, -35.5, zc + 4, zc + 12)
        c.data.transform(Matrix.Translation((0.196, 0, (zc - 1) * 0.001)) @ Matrix.Rotation(radians(i * 22.5), 4, "Y")
                         @ Matrix.Translation((-0.196, 0, -(zc - 1) * 0.001)))
        cs.append(c)
    cut(dl, cs)
    box("optic_panel", 233, 272, -29.6, -27.5, 60, 96, OP, bevel=1.5)
    for i, (x, z) in enumerate([(124, 60), (160, 60), (236, 58), (268, 58), (240, 92), (266, 92), (150, 84)]):
        cyl(f"optic_screw_{i}", (x, -28.9 if z < 90 else -30.4, z), (x, -27, z), 2.2, BK, segs=12, bevel=0.3)
    cyl("optic_battery", (140, 31, 74), (190, 31, 74), 8.8, OP, segs=28, bevel=1)
    for i in range(3):
        box(f"optic_key_{i}", 200 + i * 15, 210 + i * 15, 27.4, 29.6, 68, 76, RB, bevel=0.8)
    return root
