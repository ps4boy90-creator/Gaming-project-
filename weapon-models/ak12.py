"""Kalashnikov AK-12 (6P70, 2018 pattern), 5.45x39mm.

Bore axis is z = 0; x = 0 is the rear face of the receiver. Dimensions in mm,
measured off the Kalashnikov Concern reference photograph.
"""
from math import radians

from mathutils import Matrix

import gunkit as k
from gunkit import (arc_poly, both_sides, box, cbox, ccyl, cprism, cslot_y, cut, cyl, fillet, lathe,
                    prism, prism_x, rail, rot2, stadium, strip)


def build(M, col):
    root = k.empty("AK_12", col)
    k.begin("AK12_", root, col)
    ST, PO, MG = M["ak_steel"], M["ak_poly"], M["ak_mag"]
    BC, RB, WN, PT = M["bolt"], M["rubber"], M["mag_window"], M["paint"]

    # ------------------------------------------------------------ stamped receiver
    rc = prism("receiver", fillet([(0, 19), (258, 19), (258, -33.5), (8, -33.5, 3), (0, -26)]),
               33, ST, bevel=0.8)
    cut(rc, [cslot_y(172.5, -17.3, 20, 7.5, y0, y1) for y0, y1 in both_sides(15.7)])
    for sgn in (1, -1):                                   # raised rim round the magazine dimple
        rim = prism(f"dimple_rim_{sgn > 0:d}", stadium(172.5, -17.3, 24, 11.5), 0.8, ST, y=sgn * 16.7, bevel=0.3)
        cut(rim, [cslot_y(172.5, -17.3, 20, 7.5)])
    prism("rear_trunnion", fillet([(-0.4, 19.4), (27, 19.4), (27, -33.9), (8, -33.9, 3), (-0.4, -26)]),
          34.6, ST, bevel=0.8)
    box("stock_latch_plate", 5, 24, -18.4, -17, -17, -8, BC, bevel=0.6)
    cyl("stock_latch_hole", (18.5, -18.7, -12.5), (18.5, -17, -12.5), 2.2, ST, segs=16, bevel=0.3)
    prism("front_trunnion", [(218, 19.3), (258.3, 19.3), (258.3, -33.8), (236, -33.8), (218, -8)],
          34.2, ST, bevel=0.8)
    rivets = [(9.3, 8.1, 3.6), (14.5, -3.3, 2.2), (18.7, -27.1, 2.2), (45.6, -15.7, 2.6), (119.1, -21.9, 2.6),
              (136.8, -14.7, 2.8), (133.6, -26, 2.2), (194.8, -20.9, 2.4), (227.9, -3.3, 2.6),
              (245.5, -2.3, 2.6), (244.5, -19.9, 2.6), (150, -29, 2.0), (100, -29, 2.0)]
    for i, (x, z, r) in enumerate(rivets):
        cyl(f"rivet_{i}", (x, -17.9, z), (x, 17.9, z), r, ST, segs=20, bevel=0.6)

    # ------------------------------------------------------------ hinged top cover
    tc = prism_x("top_cover", [(-16.5, 18.5), (-16.5, 29), (-12.5, 35.5), (12.5, 35.5), (16.5, 29), (16.5, 18.5)],
                 6, 244, ST, bevel=0.8)
    cut(tc, [cbox(150, 250, -20, -9.5, 17, 27),
             cprism([(-5, 60), (-5, 22), (6, 22), (40, 36.5), (40, 60)])])
    for sgn in (1, -1):
        box(f"cover_rib_{sgn > 0:d}", 44, 146 if sgn < 0 else 236, min(sgn * 16, sgn * 17.2),
            max(sgn * 16, sgn * 17.2), 22.5, 25.5, ST, bevel=0.7)
    box("cover_hinge", 244, 258, -16.5, 16.5, 18.8, 40, ST, bevel=1.5)
    cyl("cover_hinge_pin", (251, -17.6, 30), (251, 17.6, 30), 2.6, ST, segs=16, bevel=0.5)
    box("bolt_carrier", 150.5, 243.8, -15.4, -9, 19, 26.6, BC, bevel=0)
    cyl("charging_handle", (228, -14, 21.5), (228, -36, 21.5), 4.6, BC, bevel=1.0, segs=24)
    lathe("charging_knob", [(0, 4.6), (2, 6.2), (8, 6.2), (9.5, 4.8)], BC, origin=(228, -45, 21.5),
          axis="Y", segs=28, bevel=0.5)
    rail("rail_cover", 118, 242, 42.5, ST, h=7)

    # rear aperture sight: drum at the back, ramp down to the rail
    prism("rear_sight_base", fillet([(44, 35), (44, 50, 2), (58, 55.5, 3), (72, 55.5, 2), (76, 50.5),
                                     (100, 50.5), (117, 42.6), (117, 35)]), 22, ST, bevel=0.8)
    cyl("rear_sight_drum", (52.5, -14.5, 49), (52.5, 14.5, 49), 5.6, ST, segs=28, bevel=0.6)
    for sgn in (1, -1):
        cyl(f"rear_sight_knob_{sgn > 0:d}", (52.5, sgn * 14.5, 49), (52.5, sgn * 17.5, 49), 6.6, ST,
            segs=14, bevel=0.5)
    lathe("rear_sight_aperture", [(62, 1.8), (62, 4.6), (65, 4.6), (65, 1.8)], ST,
          origin=(0, 0, 57), closed=True, segs=28, bevel=0.3)
    box("rear_sight_leaf", 61.5, 65.5, -5.5, 5.5, 53, 57.5, ST, bevel=0.6)
    for i in range(8):
        box(f"rear_sight_serration_{i}", 79 + i * 2.6, 80.3 + i * 2.6, -8, 8, 50.2, 51.3, ST, bevel=0.3, segs=1)

    # ------------------------------------------------------------ polymer handguards
    lo = prism_x("handguard_lower", [(-21, 4), (-22, -14), (-15, -27), (15, -27), (22, -14), (21, 4)],
                 258, 420, PO, bevel=1.4, segs=3)
    cs = [prism_x("c", [(-18, 8), (-19, -13), (-13, -24), (13, -24), (19, -13), (18, 8)], 256, 424, raw=True),
          cprism([(408, -60), (421, -8), (430, -8), (430, -60)])]
    for y0, y1 in both_sides(20.2):
        cs.append(cprism([(287, -5.5), (298, -2.3), (394, -2.3), (405, -5.5), (394, -8.7), (298, -8.7)], y0, y1))
    cut(lo, cs)
    hi = prism_x("handguard_upper", [(-21, 4.6), (-21, 28), (-13, 35.5), (13, 35.5), (21, 28), (21, 4.6)],
                 258, 417, PO, bevel=1.2)
    cs = [prism_x("c", [(-18, 1), (-18, 27), (-11.5, 32.7), (11.5, 32.7), (18, 27), (18, 1)], 256, 420, raw=True)]
    cs += [cslot_y(311 + 10.2 * i, 22.8, 9.5, 6, rot=78) for i in range(5)]
    cs += [cslot_y(310, 9.2, 24, 3.4), cslot_y(347, 9.2, 22, 3.4)]
    cut(hi, cs)
    rail("rail_handguard_top", 262, 415, 42.5, PO, h=7)
    rail("rail_handguard_bottom", 319, 408, -30.6, PO, h=6, flip=True)
    for sgn, side in ((-1, "right"), (1, "left")):
        for j, (x0, x1) in enumerate(((362, 386), (394, 417))):
            rail(f"rail_handguard_{side}_{j}", x0, x1, 22.5, PO, h=7, y=sgn * 26.8, roll=-sgn * 90)
            cyl(f"rail_screw_{side}_{j}", ((x0 + x1) / 2, sgn * 26.8, 22.5), ((x0 + x1) / 2, sgn * 27.4, 22.5),
                2.6, ST, segs=16, bevel=0.4)
    prism_x("handguard_cap", [(-20, 33), (-21, -13), (-14, -25.5), (14, -25.5), (21, -13), (20, 33)],
            417, 421.5, ST, bevel=0.8)

    # ------------------------------------------------------------ barrel, gas system, front sight
    lathe("barrel", [(238, 8.5), (424, 8.5), (428, 7.2), (582, 7.2)], ST)
    gt = cyl("gas_tube", (258, 0, 26), (484, 0, 26), 4.9, ST, segs=40)
    cs = []
    for i in range(6):
        c = cslot_y(452, 0, 44, 2.6, 4.2, 8)
        c.data.transform(Matrix.Translation((0, 0, 0.026)) @ Matrix.Rotation(radians(i * 60), 4, "X"))
        cs.append(c)
    cut(gt, cs)
    lathe("gas_block", [(485, 11), (538, 11)], ST, bevel=1.2)
    prism("gas_block_web", fillet([(483, -2), (483, 30, 3), (500, 34, 3), (538, 34, 2), (540, 20), (538, -2)]),
          15.5, ST, bevel=1.5)
    cyl("gas_chamber", (480, 0, 26), (538.5, 0, 26), 7.6, ST, bevel=1.0, segs=40)
    box("front_sight_base", 508, 532, -8.2, 8.2, 30, 42, ST, bevel=1.4)
    lathe("front_sight_hood", [(511, 6.8), (511, 9.2), (529, 9.2), (529, 6.8)], ST, origin=(0, 0, 49.5),
          closed=True, segs=40, bevel=0.5)
    cyl("front_sight_post", (520, 0, 41), (520, 0, 50.5), 1.2, ST, segs=12, bevel=0)
    lathe("gas_block_loop", [(-1.5, 3.2), (-1.5, 5.6), (1.5, 5.6), (1.5, 3.2)], ST, origin=(541, 0, 22),
          axis="Y", closed=True, segs=20, bevel=0.5)
    lathe("lug_collar", [(488.5, 10.2), (496.8, 10.2)], ST, bevel=0.8)
    box("bayonet_lug", 489.5, 495.8, -2.4, 2.4, -27, -7, ST, bevel=0.8)
    lathe("bayonet_lug_loop", [(-2.4, 2.4), (-2.4, 5), (2.4, 5), (2.4, 2.4)], ST, origin=(492.6, 0, -30),
          axis="Y", closed=True, segs=20, bevel=0.5)
    box("rod_lug", 519, 529, -3, 3, -27, -9, ST, bevel=1.0)

    # ------------------------------------------------------------ quick-detach muzzle brake
    lathe("muzzle_mount", [(577.5, 8.2), (577.5, 10.4), (585, 10.4), (586, 9.4), (588, 9.4), (589, 10.4),
                           (598, 10.4), (599, 9.4), (601, 9.4), (602, 10.4), (611, 10.4), (612.5, 9)], ST, bevel=0.4)
    box("muzzle_lug", 580, 590, -3, 3, -23, -8, ST, bevel=1.0)
    mb = lathe("muzzle_brake", [(611, 7.4), (611, 8.8), (668, 8.8), (671, 11), (705, 11), (709, 10),
                                (709, 8), (694, 8), (694, 4.2), (640, 4.2)], ST, bevel=0.4)
    cs = [cslot_y(684.5, 0, 15, 13, rot=0), ccyl((657, 0, 0), (657, -20, 0), 2.0, segs=14),
          ccyl((657, 0, 0), (657, 20, 0), 2.0, segs=14)]
    for i in range(6):
        c = cprism([(699, 6.5), (712, 4.5), (712, 16), (699, 16)], -2.2, 2.2)
        c.data.transform(Matrix.Rotation(radians(i * 60 + 30), 4, "X"))
        cs.append(c)
    cut(mb, cs)

    # ------------------------------------------------------------ 30 rd magazine (arc about a centre ahead)
    C, R, T = (852.2, 72.1), 681.0, 32.5
    mg = prism("magazine", arc_poly(C, R - T, R + T, 7.5, 23.0, 28), 26, MG, bevel=1.4)
    cs = []
    rows = [10.55 + 1.72 * i for i in range(7)]
    for y0, y1 in both_sides(12.2):
        for a in rows:
            for r0, r1 in ((R + 17, R + 28.5), (R + 3.5, R + 15), (R - 10, R + 1.5)):
                cs.append(cprism(fillet(arc_poly(C, r0, r1, a, a + 1.42, 3), 1.6, n=2), y0, y1))
    cut(mg, cs)
    for i, a in enumerate(rows[:5]):                      # round-count windows down the front column
        prism(f"mag_window_{i}", fillet(arc_poly(C, R - 26, R - 15, a + 0.25, a + 1.15, 2), 1.2, n=2),
              26.5, WN, bevel=0.2, segs=1)
    prism("mag_floorplate", arc_poly(C, R - T - 2.5, R + T + 2.5, 23.0, 23.55, 2), 29.6, MG, bevel=1.0)
    prism("mag_floorplate_cap", arc_poly(C, R - T - 1, R + T + 1, 23.55, 24.0, 2), 28, MG, bevel=1.0)

    # ------------------------------------------------------------ pistol grip, trigger group
    gp = prism("grip", fillet([(70.5, -31), (70.5, -68, 3), (61, -73, 4), (57, -95, 30), (50, -148, 4),
                               (-3, -144, 5), (3, -115, 40), (14.5, -82, 30), (21, -55, 10), (8, -38, 5),
                               (14, -31)]), 30, PO, bevel=3.0, segs=3)
    cs = []
    for y0, y1 in both_sides(14.0):
        for cx, cz in ((37, -88), (34, -104), (31, -120)):
            cs.append(cslot_y(cx, cz, 22, 5, y0, y1, rot=-24))
    cut(gp, cs)
    prism("grip_cap", fillet([(-5, -142.5), (52.5, -147), (52, -153, 2), (-4.5, -149.5, 2)]), 31.5, PO, bevel=1.2)
    for sgn in (1, -1):
        cyl(f"grip_screw_{sgn > 0:d}", (26, sgn * 14.6, -70), (26, sgn * 15.8, -70), 5, PO, segs=24, bevel=0.6)
    prism("trigger_guard", strip([(70.5, -64), (73, -71.5), (83, -74.8), (116, -71.7), (123.6, -64)], -2.2),
          16, ST, bevel=0.5)
    box("mag_catch_housing", 123, 142, -9, 9, -64.4, -33, ST, bevel=1.0)
    cyl("mag_catch_rivet", (131, -9.6, -54), (131, 9.6, -54), 2.0, ST, segs=14, bevel=0.3)
    prism("mag_catch", [(134.5, -58), (140, -58), (141.5, -78), (138.5, -80.5), (135.5, -78)], 12, ST, bevel=0.8)
    prism("trigger", [(84, -33), (92, -33), (91, -44), (93, -52), (99.5, -62), (97.5, -63.8), (89, -56),
                      (84.5, -46)], 7, ST, bevel=1.0)

    # ------------------------------------------------------------ selector lever (right side), on "safe"
    piv = (58.0, -9.5)
    bar = fillet([(-7, -6.5), (-7, 6.5), (4, 7.5), (30, 5), (100, 2.2), (103, 0), (101, -3.5), (96, -3),
                  (30, -5.5), (4, -7.5)], 1.5, n=3)
    pts = rot2([(piv[0] + x, piv[1] + z) for x, z in bar], piv, 8.4)
    prism("selector", pts, 1.8, ST, y=-18.1, bevel=0.4, segs=1)
    prism("selector_paddle", fillet([(79, -18.5), (92, -16.2), (106, -15), (104.5, -19), (92, -21.5),
                                     (80, -24.5)], 1.2, n=3), 7, ST, y=-21, bevel=0.8)
    cyl("selector_pivot", (piv[0], -17, piv[1]), (piv[0], -21, piv[1]), 6.2, ST, segs=28, bevel=0.8)
    cyl("selector_pin", (piv[0], -21, piv[1]), (piv[0], -22, piv[1]), 3.0, BC, segs=20, bevel=0.3)
    k.text("mark_av", "АВ", 148, -5.5, -16.56, 3.4, PT, font=M["font"])
    k.text("mark_od", "ОД", 148, -12.5, -16.56, 3.4, PT, font=M["font"])
    k.text("mark_serial", "267", 176, 9.5, -16.56, 4.2, PT, font=M["font"])

    # ------------------------------------------------------------ side-folding, telescoping stock
    box("stock_hinge", -18, 0, -16.5, 16.5, -40, 19, ST, bevel=1.2)
    cyl("stock_hinge_pin", (-9, 17.6, -38), (-9, 17.6, 17), 4.5, ST, bevel=0.6)
    lathe("stock_tube", [(-200, 9.5), (-2, 9.5)], M["ak_tube"], origin=(0, 0, -14), bevel=0.6)
    kl = box("stock_tube_keel", -205, -17, -6.5, 6.5, -37, -18, ST, bevel=1.2)
    cut(kl, [cslot_y(-58 + 12 * i, -31, 6, 4.5) for i in range(4)])
    sb = prism("stock_body", fillet([(-66, -2, 5), (-213, -2, 6), (-215, -122, 4), (-205, -125, 3),
                                     (-196, -125, 3), (-93, -82, 5), (-70, -62, 8), (-66, -45, 3)]),
               36, PO, bevel=2.5, segs=3)
    cut(sb, [cprism(fillet([(-199, -38), (-120, -38), (-112, -66), (-190, -97), (-199, -97)], 4)),
             ccyl((-87, -30, -53.3), (-87, 30, -53.3), 4.2, segs=20),
             cprism(fillet([(-207, -108), (-198, -108), (-198, -118)], 1.5))])
    prism("stock_lever", fillet([(-175, -44), (-98, -44), (-95.5, -52), (-140, -58), (-172, -58)], 2.5),
          16, PO, bevel=1.2)
    cyl("stock_lever_pin", (-104, -9.4, -49), (-104, 9.4, -49), 2.4, ST, segs=14, bevel=0.3)
    bp = prism("butt_pad", fillet([(-214.5, -1), (-216.5, -125.5), (-229, -125, 5), (-234, -118, 4),
                                   (-234, -10, 4), (-228, -1.5, 5)]), 37, RB, bevel=2, segs=3)
    cut(bp, [cbox(-240, -231, -13, 13, -117 + i * 11.6, -110 + i * 11.6) for i in range(10)])
    cyl("sling_loop", (-30, -17, -22), (-30, -22, -22), 5, ST, segs=16, bevel=0.6)
    return root
