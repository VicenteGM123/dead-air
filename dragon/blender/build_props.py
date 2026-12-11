"""Props kit -> game/assets/models/props.glb

Two families in one GLB (one object per piece, origin where the game places it; Blender +Z up, front -Y):

Treasure visuals (t_*), drawn over the colliders of scripts/props/treasure_factory.gd at size (1, 1, 1): the game
scales them with TreasureData.size. Same dimensions and origins as those colliders:
  t_coin      r 3.5 cm, 1.2 cm thick, centred
  t_goblet    on its foot at z = 0, 20 cm tall
  t_ingot     15 x 7.2 cm base, 4.5 cm tall, centred
  t_gem       brilliant cut, girdle r 3.2 cm at z = 0 (slot 'gem': the game picks ruby / emerald / sapphire)
  t_crown     band r 7.5-8.1 cm, z = 0 .. 9 cm
  t_chest     body 56 x 38 x 30 cm from z = 0, half-round lid on top (r 19 cm), lock on the front (-Y)
  t_vase      on its foot at z = 0, 34 cm tall
  t_sword     blade toward +Y (Godot -Z), the guard at y = 2.5 cm, grip and pommel toward -Y
  t_tray      50 x 34 cm, plate 1.4 cm thick from z = 0, rim 3.2 cm

Decor (no collision; scattered half-buried in the gold by scripts/world/level.gd, origin = where the gold surface
cuts it, so part of each piece lies below z = 0):
  shield, helmet, plate, candelabra, urn, chest_open, coin_stacks, sword_stuck, axe, goblet_tipped, gem_cluster,
  jar_spill, statuette, harp
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
from lib import MeshBuilder, rot_x, rot_y, rot_z, tr, scale  # noqa: E402
from mathutils import Vector  # noqa: E402

GOLD = 'gold_bright'
GOLD2 = 'gold'
R = lib.rng(23)


def lathe_ring(b, r_in, r_out, z0, z1, mat, segs=24, xf=None):
    """A flat-topped ring (washer) from z0 to z1."""
    prof = [(r_in, z0), (r_out, z0), (r_out, z1), (r_in, z1), (r_in, z0 + 1e-4)]
    return b.lathe(prof, segs, mat, xf=xf)


def bead_ring(b, r, z, bead_r, n, mat, xf=None):
    for i in range(n):
        a = math.tau * i / n
        p = Vector((math.cos(a) * r, math.sin(a) * r, z))
        if xf is not None:
            p = xf @ p
        b.sphere(p, (bead_r, bead_r, bead_r), mat, segs=6, rings=4)


def gem_points(r, table=0.45, crown_h=0.69, pav=1.3, n=8):
    """Brilliant-ish cut around +Z: girdle at z = 0 with radius r."""
    pts = []
    for i in range(n * 2):
        a = math.tau * i / (n * 2)
        pts.append((math.cos(a) * r, math.sin(a) * r, 0.0))
    for i in range(n):
        a = math.tau * (i + 0.5) / n
        pts.append((math.cos(a) * r * 0.75, math.sin(a) * r * 0.75, r * crown_h * 0.55))
    for i in range(n):
        a = math.tau * i / n
        pts.append((math.cos(a) * r * table, math.sin(a) * r * table, r * crown_h))
    for i in range(n):
        a = math.tau * (i + 0.5) / n
        pts.append((math.cos(a) * r * 0.55, math.sin(a) * r * 0.55, -r * pav * 0.55))
    pts.append((0.0, 0.0, -r * pav))
    return pts


def gem(b, center, r, mat, xf=None, n=8):
    pts = [Vector(p) for p in gem_points(r, n=n)]
    m = tr(*center) if xf is None else xf @ tr(*center)
    return b.hull([m @ p for p in pts], mat)


# --- treasures ---------------------------------------------------------------------------------------------

def t_coin():
    b = MeshBuilder('t_coin')
    prof = [(0.0, -0.0055), (0.011, -0.0055), (0.012, -0.0044), (0.029, -0.0044), (0.031, -0.006), (0.035, -0.006),
            (0.035, 0.006), (0.031, 0.006), (0.029, 0.0044), (0.012, 0.0044), (0.011, 0.0055), (0.0, 0.0055)]
    b.lathe(prof, 18, GOLD)
    return b.build(smooth_angle=50)


def t_goblet():
    b = MeshBuilder('t_goblet')
    outer = [(0, 0), (0.042, 0), (0.044, 0.006), (0.04, 0.009), (0.024, 0.014), (0.016, 0.02), (0.011, 0.032),
             (0.01, 0.05), (0.017, 0.056), (0.019, 0.061), (0.017, 0.066), (0.01, 0.072), (0.01, 0.082),
             (0.018, 0.094), (0.034, 0.103), (0.047, 0.114), (0.057, 0.135), (0.062, 0.16), (0.064, 0.188),
             (0.066, 0.197), (0.066, 0.2)]
    inner = [(0.06, 0.2), (0.058, 0.17), (0.052, 0.14), (0.036, 0.122), (0.0, 0.114)]
    b.lathe(outer + inner, 28, GOLD)
    # beaded lip and foot
    bead_ring(b, 0.063, 0.192, 0.0045, 28, GOLD)
    bead_ring(b, 0.041, 0.006, 0.004, 22, GOLD)
    # a band of gems around the bowl
    for i in range(6):
        a = math.tau * i / 6
        n = Vector((math.cos(a), math.sin(a), 0.0))
        p = n * 0.059 + Vector((0, 0, 0.152))
        xf = tr(*p) @ Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4()
        b.hull([xf @ Vector(q) for q in gem_points(0.009, n=6)], 'ruby' if i % 2 == 0 else 'emerald')
        b.cylinder(p - n * 0.005, p + n * 0.001, 0.0115, 0.0115, 10, GOLD2)
    return b.build(smooth_angle=50)


def t_ingot():
    b = MeshBuilder('t_ingot')
    b.frustum((0, 0, -0.0225), (0.15, 0.072), (0.116, 0.048), 0.045, GOLD, bevel=0.0035, segments=2)
    # the stamp on top: a raised lozenge with a rune bar
    b.prism([(-0.03, 0), (0, -0.014), (0.03, 0), (0, 0.014)], 0.0225, 0.0245, GOLD2, bevel=0.0008)
    b.box((0, 0, 0.0245), (0.03, 0.003, 0.0012), GOLD2)
    return b.build(smooth_angle=40)


def t_gem():
    b = MeshBuilder('t_gem')
    b.hull([Vector(p) for p in gem_points(0.032)], 'gem')
    return b.build(smooth_angle=1)


def t_crown():
    b = MeshBuilder('t_crown')
    r = 0.075
    band = [(r, 0.0), (r + 0.007, 0.002), (r + 0.007, 0.008), (r + 0.005, 0.01), (r + 0.005, 0.04),
            (r + 0.007, 0.042), (r + 0.007, 0.048), (r, 0.05), (r - 0.008, 0.05), (r - 0.008, 0.0), (r, 0.0001)]
    b.lathe(band, 40, GOLD)
    bead_ring(b, r + 0.007, 0.005, 0.0035, 44, GOLD)
    bead_ring(b, r + 0.007, 0.045, 0.0035, 44, GOLD)
    n = 8
    for i in range(n):
        a = math.tau * i / n
        c, s = math.cos(a), math.sin(a)
        xf = tr(c * (r + 0.001), s * (r + 0.001), 0.05) @ rot_z(a + math.pi / 2) @ rot_x(math.pi / 2)
        # a pointed leaf (fleuron) rising from the band, with a ball on top
        tall = 0.04 if i % 2 == 0 else 0.026
        leaf = [(-0.013, 0.0), (0.013, 0.0), (0.006, tall * 0.55), (0.0, tall), (-0.006, tall * 0.55)]
        b.prism(leaf, -0.003, 0.003, GOLD, xf=xf)
        b.sphere(xf @ Vector((0, tall + 0.004, 0)), (0.006, 0.006, 0.006), 'pearl' if i % 2 == 0 else GOLD, segs=8, rings=4)
        # gems set in the band
        nv = Vector((c, s, 0.0))
        gp = nv * (r + 0.006) + Vector((0, 0, 0.025))
        gx = tr(*gp) @ Vector((0, 0, 1)).rotation_difference(nv).to_matrix().to_4x4()
        b.hull([gx @ Vector(q) for q in gem_points(0.009 if i % 2 == 0 else 0.007, n=6)],
               ('ruby', 'sapphire', 'emerald', 'sapphire')[i % 4])
        b.cylinder(gp - nv * 0.004, gp + nv * 0.0015, 0.011, 0.011, 10, GOLD2)
    # the velvet cap inside
    cap = []
    for i in range(7):
        t = i / 6
        cap.append((math.cos(t * math.pi / 2) * (r - 0.009), 0.004 + math.sin(t * math.pi / 2) * 0.05))
    cap[-1] = (0.0, cap[-1][1])
    b.lathe(list(reversed(cap)), 20, 'cloth_red', cap=False)
    return b.build(smooth_angle=40)


def t_chest():
    b = MeshBuilder('t_chest')
    w, d, h = 0.56, 0.38, 0.30
    r = d / 2
    # body: planks (front/back horizontal, sides vertical), a dark core so no gaps show
    b.box((0, 0, h / 2), (w - 0.02, d - 0.02, h - 0.01), 'wood_dark')
    for k in range(3):
        z = 0.005 + (h - 0.01) * (k + 0.5) / 3
        hh = (h - 0.01) / 3 - 0.004
        for sy in (-1, 1):
            b.box((0, sy * (d / 2 - 0.009), z), (w - 0.03, 0.018, hh), 'wood', bevel=0.003, color=tint_wood())
    for sx in (-1, 1):
        for k in range(4):
            y = -d / 2 + 0.02 + (d - 0.04) * (k + 0.5) / 4
            b.box((sx * (w / 2 - 0.009), y, h / 2), (0.018, (d - 0.04) / 4 - 0.004, h - 0.012), 'wood', bevel=0.003,
                  color=tint_wood())
    # lid: a half cylinder of staves along X
    staves = 9
    for k in range(staves):
        a0 = math.pi * k / staves
        a1 = math.pi * (k + 1) / staves
        poly = []
        for a in (a0 + 0.012, a1 - 0.012):
            poly.append((math.cos(a) * r, math.sin(a) * r))
        for a in (a1 - 0.012, a0 + 0.012):
            poly.append((math.cos(a) * (r - 0.02), math.sin(a) * (r - 0.02)))
        # poly is in (y, z) -> build as a prism along X
        xf = tr(0, 0, h) @ rot_y(math.pi / 2) @ rot_z(math.pi / 2)
        b.prism([(p[0], p[1]) for p in poly], -(w / 2 - 0.02), w / 2 - 0.02, 'wood', xf=xf, color=tint_wood())
    # lid end caps
    for sx in (-1, 1):
        cap = [(math.cos(math.pi * i / 12) * (r - 0.004), math.sin(math.pi * i / 12) * (r - 0.004)) for i in range(13)]
        xf = tr(sx * (w / 2 - 0.012), 0, h) @ rot_y(math.pi / 2) @ rot_z(math.pi / 2)
        b.prism(cap, -0.012, 0.012, 'wood', xf=xf, color=tint_wood())
    # iron straps around body and lid
    for sx in (-0.32, 0.32):
        x = sx * w
        b.box((x, 0, h / 2), (0.036, d + 0.012, h + 0.004), 'iron', bevel=0.003)
        ring = [(math.cos(math.pi * i / 16) * (r + 0.006), math.sin(math.pi * i / 16) * (r + 0.006)) for i in range(17)]
        inner = [(math.cos(math.pi * i / 16) * (r - 0.004), math.sin(math.pi * i / 16) * (r - 0.004)) for i in range(16, -1, -1)]
        xf = tr(x, 0, h) @ rot_y(math.pi / 2) @ rot_z(math.pi / 2)
        b.prism(ring + inner, -0.018, 0.018, 'iron', xf=xf)
        for k in range(5):
            a = math.pi * (k + 0.5) / 5
            p = xf @ Vector((math.cos(a) * (r + 0.008), math.sin(a) * (r + 0.008), 0))
            b.sphere(p, (0.006, 0.006, 0.006), 'iron', segs=6, rings=3)
        for z in (0.06, 0.15, 0.24):
            for sy in (-1, 1):
                b.sphere((x, sy * (d / 2 + 0.008), z), (0.006, 0.006, 0.006), 'iron', segs=6, rings=3)
    # corner brackets
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * (w / 2 - 0.012), sy * (d / 2 - 0.012), 0.05), (0.032, 0.032, 0.1), 'iron', bevel=0.004)
    # side handles
    for sx in (-1, 1):
        b.box((sx * (w / 2 + 0.004), 0, h * 0.62), (0.012, 0.07, 0.04), 'iron', bevel=0.003)
        b.cylinder((sx * (w / 2 + 0.012), -0.05, h * 0.55), (sx * (w / 2 + 0.012), 0.05, h * 0.55), 0.008, 0.008, 6, 'iron')
    # gold lock plate and keyhole on the front (-Y)
    plate = [(-0.04, -0.05), (0.04, -0.05), (0.045, 0.02), (0.0, 0.055), (-0.045, 0.02)]
    xf = tr(0, -d / 2 - 0.004, h - 0.02) @ rot_x(math.pi / 2)
    b.prism(plate, -0.004, 0.006, GOLD, bevel=0.002, xf=xf)
    b.box((0, -d / 2 - 0.012, h - 0.03), (0.01, 0.004, 0.024), 'iron')
    b.sphere((0, -d / 2 - 0.012, h - 0.015), (0.008, 0.004, 0.008), 'iron', segs=8, rings=4)
    return b.build(smooth_angle=35)


def tint_wood():
    k = R.uniform(0.8, 1.15)
    return (k, k * R.uniform(0.95, 1.02), k * R.uniform(0.9, 1.0), 1.0)


def t_vase():
    b = MeshBuilder('t_vase')
    outer = [(0, 0), (0.058, 0), (0.064, 0.012), (0.08, 0.04), (0.098, 0.08), (0.108, 0.115), (0.11, 0.14),
             (0.106, 0.17), (0.1, 0.2), (0.084, 0.23), (0.064, 0.255), (0.048, 0.278), (0.044, 0.29),
             (0.046, 0.31), (0.052, 0.328), (0.06, 0.34)]
    inner = [(0.05, 0.34), (0.036, 0.305), (0.0, 0.29)]
    b.lathe(outer + inner, 28, 'glaze_blue')
    # gold bands (slightly proud of the glaze)
    for z0, z1 in ((0.0, 0.014), (0.112, 0.122), (0.158, 0.168), (0.322, 0.34)):
        prof = []
        for r, z in outer:
            if z0 - 1e-6 <= z <= z1 + 1e-6:
                prof.append((r + 0.0025, z))
        if len(prof) < 2:
            prof = [(_radius_at(outer, z0) + 0.0025, z0), (_radius_at(outer, z1) + 0.0025, z1)]
        else:
            if prof[0][1] > z0:
                prof.insert(0, (_radius_at(outer, z0) + 0.0025, z0))
            if prof[-1][1] < z1:
                prof.append((_radius_at(outer, z1) + 0.0025, z1))
        b.lathe(prof, 28, GOLD, cap=False)
    # a frieze of gold lozenges between the bands
    for i in range(10):
        a = math.tau * (i + 0.5) / 10
        n = Vector((math.cos(a), math.sin(a), 0))
        p = n * (_radius_at(outer, 0.14) + 0.001) + Vector((0, 0, 0.14))
        xf = tr(*p) @ Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4()
        b.prism([(-0.008, 0), (0, -0.013), (0.008, 0), (0, 0.013)], 0.0, 0.002, GOLD, xf=xf @ rot_z(math.pi / 2))
    # two handles
    for s in (-1, 1):
        pts = []
        for i in range(9):
            t = i / 8
            a = math.pi * t
            x = s * (0.05 + 0.055 * math.sin(a) + 0.03 * t)
            z = 0.29 - 0.1 * t + 0.02 * math.sin(a)
            pts.append(Vector((x, 0, z)))
        for p, q in zip(pts, pts[1:]):
            b.cylinder(p, q, 0.007, 0.007, 8, GOLD)
            b.sphere(q, (0.007, 0.007, 0.007), GOLD, segs=8, rings=4)
    return b.build(smooth_angle=50)


def _radius_at(prof, z):
    for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
        if z0 <= z <= z1 and z1 > z0:
            return lib.lerp(r0, r1, (z - z0) / (z1 - z0))
    return prof[-1][0]


def t_sword():
    b = MeshBuilder('t_sword')
    blade_len = 0.62
    w, t = 0.026, 0.007
    y0, y1 = 0.04, 0.04 + blade_len
    # blade section with a fuller: (x, z), extruded along +Y
    sec = [(-w, 0), (-w * 0.55, t * 0.75), (-w * 0.25, t * 0.85), (-w * 0.12, t * 0.45), (w * 0.12, t * 0.45),
           (w * 0.25, t * 0.85), (w * 0.55, t * 0.75), (w, 0), (w * 0.55, -t * 0.75), (w * 0.25, -t * 0.85),
           (w * 0.12, -t * 0.45), (-w * 0.12, -t * 0.45), (-w * 0.25, -t * 0.85), (-w * 0.55, -t * 0.75)]
    xf = rot_x(-math.pi / 2)  # prism z -> -y ... use y = -z
    b.prism(sec, y0, y1 - 0.02, 'steel', xf=xf)
    # taper toward the tip: the last segment as a hull to the point
    tip = y1 + 0.07
    ring = [Vector((x, y1 - 0.02, z)) for x, z in [(-w, 0), (0, t), (w, 0), (0, -t)]]
    b.hull(ring + [Vector((0, tip, 0))], 'steel')
    # crossguard: a flared dwarven bar with knobs
    guard = [(-0.085, -0.01), (-0.06, -0.014), (-0.02, -0.012), (0.02, -0.012), (0.06, -0.014), (0.085, -0.01),
             (0.085, 0.012), (0.06, 0.016), (0.02, 0.02), (-0.02, 0.02), (-0.06, 0.016), (-0.085, 0.012)]
    b.prism([(x, y) for x, y in guard], -0.013, 0.013, GOLD, bevel=0.002, xf=tr(0, 0.025, 0) @ rot_x(math.pi / 2))
    for sx in (-1, 1):
        b.sphere((sx * 0.09, 0.025, 0), (0.013, 0.013, 0.013), GOLD, segs=10, rings=5)
    gem(b, (0, 0.025, 0.016), 0.008, 'ruby', xf=None, n=6)
    # grip: leather wrap ridges
    prof = []
    for i in range(13):
        z = 0.12 * i / 12
        prof.append((0.0155 if i % 2 == 0 else 0.0175, z))
    b.lathe([(0.0, 0.0)] + prof + [(0.0, 0.12)], 10, 'leather', xf=tr(0, 0.005, 0) @ rot_x(math.pi / 2))
    # pommel: faceted with a gem
    pom = [(0.0, -0.03), (0.016, -0.028), (0.027, -0.012), (0.027, 0.006), (0.018, 0.024), (0.0, 0.03)]
    b.lathe(pom, 8, GOLD, xf=tr(0, -0.125, 0) @ rot_x(math.pi / 2))
    gem(b, (0, -0.125, 0.024), 0.007, 'sapphire', n=6)
    return b.build(smooth_angle=30)


def t_tray():
    b = MeshBuilder('t_tray')
    w, d, t, rh, rt = 0.5, 0.34, 0.014, 0.032, 0.012
    b.box((0, 0, t / 2), (w, d, t), 'silver', bevel=0.003)
    for sy in (-1, 1):
        b.box((0, sy * (d / 2 - rt / 2), t + rh / 2 - 0.004), (w, rt, rh), 'silver', bevel=0.004, segments=2)
    for sx in (-1, 1):
        b.box((sx * (w / 2 - rt / 2), 0, t + rh / 2 - 0.004), (rt, d, rh), 'silver', bevel=0.004, segments=2)
    # engraved border and a central medallion (gilded)
    for sy in (-1, 1):
        b.box((0, sy * (d / 2 - 0.035), t + 0.0005), (w - 0.07, 0.004, 0.001), GOLD2)
    for sx in (-1, 1):
        b.box((sx * (w / 2 - 0.035), 0, t + 0.0005), (0.004, d - 0.07, 0.001), GOLD2)
    b.lathe([(0, t), (0.06, t), (0.06, t + 0.0015), (0.05, t + 0.0025), (0.0, t + 0.003)], 24, GOLD2)
    star = []
    for i in range(16):
        a = math.tau * i / 16
        rr = 0.045 if i % 2 == 0 else 0.02
        star.append((math.cos(a) * rr, math.sin(a) * rr))
    b.prism(star, t + 0.002, t + 0.0035, GOLD)
    # beaded rim top
    for sy in (-1, 1):
        for k in range(20):
            b.sphere((-w / 2 + 0.02 + (w - 0.04) * k / 19, sy * (d / 2 - rt / 2), t + rh - 0.003), (0.004,) * 3, 'silver',
                     segs=6, rings=3)
    return b.build(smooth_angle=40)


# --- decor -------------------------------------------------------------------------------------------------

def shield():
    b = MeshBuilder('shield')
    r = 0.42
    # convex round shield face up (+Z): planks under a bronze rim, iron boss, gold knotwork ring
    prof = [(0.0, 0.05), (0.2, 0.047), (0.3, 0.038), (r - 0.02, 0.02), (r, 0.0), (r, -0.02), (r - 0.03, -0.02),
            (0.0, 0.03)]
    b.lathe(prof, 32, 'wood')
    b.lathe([(r - 0.035, 0.018), (r + 0.006, -0.004), (r + 0.006, -0.022), (r - 0.035, -0.012), (r - 0.035, 0.0185)],
            40, 'bronze')
    b.lathe([(0.0, 0.11), (0.05, 0.1), (0.085, 0.075), (0.1, 0.06), (0.1, 0.05), (0.0, 0.06)], 20, 'iron')
    for k in range(16):
        a = math.tau * k / 16
        b.sphere((math.cos(a) * (r - 0.05), math.sin(a) * (r - 0.05), 0.018), (0.012,) * 3, 'bronze', segs=6, rings=3)
    ring = []
    for i in range(48):
        a = math.tau * i / 48
        rr = 0.2 + 0.015 * math.sin(a * 8)
        ring.append((math.cos(a) * rr, math.sin(a) * rr))
    b.prism(ring, 0.0, 0.006, GOLD2, xf=tr(0, 0, 0.047))
    b.prism([(math.cos(math.tau * i / 48) * 0.16, math.sin(math.tau * i / 48) * 0.16) for i in range(48)], 0.0, 0.004,
            'cloth_red', xf=tr(0, 0, 0.053))
    return b.build(smooth_angle=40)


def helmet():
    b = MeshBuilder('helmet')
    # a dwarven helm: dome, brow band, nasal, cheek guards, a crest
    dome = []
    for i in range(9):
        a = math.pi / 2 * i / 8
        dome.append((math.cos(a) * 0.13, 0.05 + math.sin(a) * 0.15))
    dome[-1] = (0.0, dome[-1][1])
    b.lathe([(0.12, 0.0), (0.13, 0.05)] + dome[1:], 20, 'steel')
    b.lathe([(0.134, 0.035), (0.142, 0.04), (0.142, 0.075), (0.134, 0.08)], 24, GOLD2, cap=False)
    b.box((0, 0, 0), (0.03, 0.012, 0.14), GOLD2, bevel=0.004, xf=tr(0, -0.137, 0.0) @ rot_x(0.08))
    for s in (-1, 1):
        b.box((0, 0, 0), (0.03, 0.11, 0.13), 'steel', bevel=0.01, xf=tr(s * 0.115, -0.06, -0.02) @ rot_z(s * 0.45))
    b.prism([(-0.11, 0.0), (0.11, 0.0), (0.06, 0.11), (-0.08, 0.125)], -0.008, 0.008, GOLD2,
            xf=tr(0, 0, 0.12) @ rot_y(math.pi / 2) @ rot_z(math.pi / 2))
    for s in (-1, 1):
        b.cylinder((s * 0.12, 0.0, 0.1), (s * 0.26, 0.04, 0.24), 0.025, 0.004, 8, 'pearl')
    return b.build(smooth_angle=40)


def plate():
    b = MeshBuilder('plate')
    prof = [(0.0, 0.0), (0.12, 0.0), (0.16, 0.012), (0.24, 0.03), (0.26, 0.036), (0.25, 0.04), (0.17, 0.02),
            (0.0, 0.012)]
    b.lathe(prof, 36, GOLD)
    bead_ring(b, 0.252, 0.036, 0.006, 40, GOLD)
    return b.build(smooth_angle=45)


def candelabra():
    b = MeshBuilder('candelabra')
    base = [(0.0, 0.0), (0.12, 0.0), (0.12, 0.02), (0.06, 0.05), (0.03, 0.08), (0.025, 0.2), (0.04, 0.22),
            (0.02, 0.25), (0.02, 0.5), (0.035, 0.52), (0.02, 0.55), (0.0, 0.56)]
    b.lathe(base, 16, GOLD)
    for s in (-1, 1):
        pts = [Vector((s * 0.02, 0, 0.42)), Vector((s * 0.12, 0, 0.42)), Vector((s * 0.18, 0, 0.48)),
               Vector((s * 0.18, 0, 0.56))]
        for p, q in zip(pts, pts[1:]):
            b.cylinder(p, q, 0.011, 0.011, 8, GOLD)
            b.sphere(q, (0.011,) * 3, GOLD, segs=8, rings=4)
        cup = [(0.0, 0.0), (0.03, 0.0), (0.035, 0.03), (0.028, 0.032), (0.0, 0.02)]
        b.lathe(cup, 12, GOLD, xf=tr(s * 0.18, 0, 0.56))
        b.cylinder((s * 0.18, 0, 0.57), (s * 0.18, 0, 0.66), 0.016, 0.015, 10, 'pearl')
    b.lathe([(0.0, 0.0), (0.03, 0.0), (0.035, 0.03), (0.028, 0.032), (0.0, 0.02)], 12, GOLD, xf=tr(0, 0, 0.56))
    b.cylinder((0, 0, 0.57), (0, 0, 0.7), 0.017, 0.016, 10, 'pearl')
    return b.build(smooth_angle=45)


def urn():
    b = MeshBuilder('urn')
    prof = [(0.0, 0.0), (0.12, 0.0), (0.13, 0.03), (0.1, 0.06), (0.16, 0.14), (0.24, 0.3), (0.26, 0.42),
            (0.24, 0.54), (0.17, 0.64), (0.12, 0.7), (0.11, 0.76), (0.14, 0.8), (0.15, 0.82), (0.12, 0.82), (0.0, 0.76)]
    b.lathe(prof, 32, GOLD)
    for z in (0.3, 0.42, 0.54):
        b.lathe([(_radius_at(prof, z - 0.012) + 0.004, z - 0.012), (_radius_at(prof, z + 0.012) + 0.004, z + 0.012)],
                32, GOLD2, cap=False)
    for i in range(8):
        a = math.tau * i / 8
        n = Vector((math.cos(a), math.sin(a), 0))
        p = n * 0.262 + Vector((0, 0, 0.42))
        xf = tr(*p) @ Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4()
        b.hull([xf @ Vector(q) for q in gem_points(0.02, n=6)], ('ruby', 'emerald', 'sapphire', 'ruby')[i % 4])
    for s in (-1, 1):
        pts = [Vector((s * 0.13, 0, 0.7)), Vector((s * 0.26, 0, 0.72)), Vector((s * 0.3, 0, 0.62)),
               Vector((s * 0.24, 0, 0.52))]
        for p, q in zip(pts, pts[1:]):
            b.cylinder(p, q, 0.015, 0.015, 8, GOLD)
            b.sphere(q, (0.015,) * 3, GOLD, segs=8, rings=4)
    return b.build(smooth_angle=50)


def coin_stacks():
    b = MeshBuilder('coin_stacks')
    rr = lib.rng(7)
    coin = [(0.0, 0.0), (0.033, 0.0), (0.035, 0.002), (0.035, 0.01), (0.033, 0.012), (0.0, 0.012)]
    for k in range(7):
        a = rr.uniform(0, math.tau)
        d = rr.uniform(0.0, 0.22)
        x, y = math.cos(a) * d, math.sin(a) * d
        n = rr.randint(4, 14)
        for i in range(n):
            ox = rr.uniform(-0.004, 0.004)
            oy = rr.uniform(-0.004, 0.004)
            b.lathe(coin, 10, GOLD, xf=tr(x + ox, y + oy, -0.03 + i * 0.012) @ rot_z(rr.uniform(0, 1)))
    return b.build(smooth_angle=50)


def chest_open():
    """A big treasure chest, open and overflowing with coins (the lid thrown back)."""
    b = MeshBuilder('chest_open')
    w, d, h = 1.2, 0.75, 0.6
    b.box((0, 0, h / 2 - 0.15), (w, d, h), 'wood_dark', bevel=0.02)
    for k in range(4):
        z = -0.15 + h * (k + 0.5) / 4
        for sy in (-1, 1):
            b.box((0, sy * (d / 2 + 0.005), z), (w - 0.06, 0.02, h / 4 - 0.01), 'wood', bevel=0.005, color=tint_wood())
    for sx in (-0.35, 0.0, 0.35):
        b.box((sx * w, 0, h / 2 - 0.15), (0.07, d + 0.03, h + 0.01), 'iron', bevel=0.006)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * (w / 2 - 0.03), sy * (d / 2 - 0.03), h / 2 - 0.15), (0.08, 0.08, h + 0.02), GOLD2, bevel=0.01)
    # the heap of coins inside, bulging over the rim
    heap = []
    for i in range(7):
        t = i / 6
        heap.append((math.cos(t * math.pi / 2) * (w / 2 - 0.03), h - 0.18 + math.sin(t * math.pi / 2) * 0.22))
    heap[-1] = (0.0, heap[-1][1])
    b.lathe(list(reversed(heap)), 24, 'gold_coins', xf=scale(1.0, (d - 0.06) / (w - 0.06), 1.0), cap=False)
    # the lid, open and leaning back (+Y)
    r = d / 2
    lid = []
    for i in range(13):
        a = math.pi * i / 12
        lid.append((math.cos(a) * r, math.sin(a) * r))
    inner = [(math.cos(math.pi * i / 12) * (r - 0.04), math.sin(math.pi * i / 12) * (r - 0.04)) for i in range(12, -1, -1)]
    xf = tr(0, d / 2, h - 0.15) @ rot_x(-1.9) @ tr(0, -r, 0) @ rot_y(math.pi / 2) @ rot_z(math.pi / 2)
    b.prism(lid + inner, -w / 2, w / 2, 'wood', xf=xf, color=tint_wood())
    for sx in (-0.35, 0.0, 0.35):
        ring = [(math.cos(math.pi * i / 12) * (r + 0.01), math.sin(math.pi * i / 12) * (r + 0.01)) for i in range(13)]
        inn = [(math.cos(math.pi * i / 12) * (r - 0.01), math.sin(math.pi * i / 12) * (r - 0.01)) for i in range(12, -1, -1)]
        xf2 = tr(0, d / 2, h - 0.15) @ rot_x(-1.9) @ tr(sx * w, -r, 0) @ rot_y(math.pi / 2) @ rot_z(math.pi / 2)
        b.prism(ring + inn, -0.035, 0.035, 'iron', xf=xf2)
    # a few things on the heap
    gem(b, (0.2, -0.05, h + 0.02), 0.04, 'ruby')
    gem(b, (-0.25, 0.08, h + 0.0), 0.035, 'emerald')
    b.lathe([(0.0, 0.0), (0.04, 0.0), (0.018, 0.02), (0.012, 0.09), (0.05, 0.12), (0.066, 0.2), (0.058, 0.2),
             (0.0, 0.12)], 16, GOLD, xf=tr(-0.05, -0.1, h - 0.02) @ rot_y(1.2))
    return b.build(smooth_angle=35)


def sword_stuck():
    """A great sword driven point-first into the gold (origin at the gold surface)."""
    b = MeshBuilder('sword_stuck')
    w, t = 0.05, 0.012
    sec = [(-w, 0), (-w * 0.5, t), (w * 0.5, t), (w, 0), (w * 0.5, -t), (-w * 0.5, -t)]
    b.prism(sec, -0.5, 0.9, 'steel')
    b.prism([(-0.2, -0.03), (0.2, -0.03), (0.24, 0.0), (0.2, 0.03), (-0.2, 0.03), (-0.24, 0.0)], 0.9, 0.95, GOLD,
            bevel=0.005, xf=None)
    for s in (-1, 1):
        b.sphere((s * 0.25, 0, 0.925), (0.03,) * 3, GOLD, segs=10, rings=5)
    prof = [(0.0, 0.0)] + [(0.025 if i % 2 == 0 else 0.028, 0.3 * i / 14) for i in range(15)] + [(0.0, 0.3)]
    b.lathe(prof, 10, 'leather', xf=tr(0, 0, 0.95))
    b.lathe([(0.0, 0.0), (0.03, 0.01), (0.045, 0.04), (0.04, 0.07), (0.0, 0.09)], 8, GOLD, xf=tr(0, 0, 1.25))
    gem(b, (0, 0, 0), 0.018, 'ruby', xf=tr(0, -0.03, 0.925) @ rot_x(math.pi / 2))
    return b.build(smooth_angle=30)


def axe():
    """A dwarven war axe lying flat (shaft along X)."""
    b = MeshBuilder('axe')
    b.cylinder((-0.55, 0, 0.03), (0.45, 0, 0.03), 0.022, 0.022, 10, 'wood_dark')
    for x in (-0.5, -0.3, 0.38):
        b.cylinder((x - 0.02, 0, 0.03), (x + 0.02, 0, 0.03), 0.026, 0.026, 10, GOLD2)
    blade = [(0.0, -0.03), (0.08, -0.05), (0.16, -0.17), (0.2, -0.16), (0.2, 0.16), (0.16, 0.17), (0.08, 0.05),
             (0.0, 0.03)]
    for s in (-1, 1):
        poly = [(0.35 + p[1], s * p[0]) for p in blade]
        if s < 0:
            poly = list(reversed(poly))
        b.prism(poly, 0.018, 0.042, 'steel', bevel=0.003)
    b.box((0.35, 0, 0.03), (0.08, 0.09, 0.06), GOLD2, bevel=0.01)
    return b.build(smooth_angle=30)


def goblet_tipped():
    b = MeshBuilder('goblet_tipped')
    prof = [(0, 0), (0.05, 0), (0.02, 0.02), (0.012, 0.1), (0.05, 0.13), (0.075, 0.2), (0.079, 0.24), (0.072, 0.24),
            (0.068, 0.2), (0.04, 0.14), (0.0, 0.13)]
    b.lathe(prof, 20, GOLD, xf=tr(0, 0, 0.06) @ rot_x(math.pi / 2 - 0.25))
    for i in range(9):
        b.lathe([(0.0, 0.0), (0.033, 0.0), (0.035, 0.006), (0.0, 0.006)], 10, GOLD,
                xf=tr(0.03 * math.sin(i * 2.1), -0.22 - 0.05 * i, -0.004 + 0.006 * (i % 3)) @ rot_x(0.2 * math.sin(i)))
    return b.build(smooth_angle=45)


def gem_cluster():
    b = MeshBuilder('gem_cluster')
    rr = lib.rng(3)
    for k in range(9):
        a = rr.uniform(0, math.tau)
        d = rr.uniform(0.0, 0.18)
        r = rr.uniform(0.025, 0.05)
        xf = tr(math.cos(a) * d, math.sin(a) * d, r * 0.3) @ rot_x(rr.uniform(-1.2, 1.2)) @ rot_y(rr.uniform(-1.2, 1.2))
        gem(b, (0, 0, 0), r, ('ruby', 'emerald', 'sapphire', 'ruby', 'sapphire')[k % 5], xf=xf)
    return b.build(smooth_angle=1)


def jar_spill():
    """A fat gold jar on its side, coins spilling out of its mouth."""
    b = MeshBuilder('jar_spill')
    prof = [(0.0, 0.0), (0.1, 0.0), (0.18, 0.08), (0.2, 0.18), (0.17, 0.28), (0.1, 0.33), (0.09, 0.37), (0.11, 0.39),
            (0.09, 0.39), (0.07, 0.34), (0.0, 0.33)]
    b.lathe(prof, 24, GOLD2, xf=tr(0, 0.15, 0.12) @ rot_x(math.pi / 2 + 0.15))
    rr = lib.rng(9)
    for i in range(26):
        y = -0.26 - rr.uniform(0, 0.45)
        x = rr.uniform(-0.1, 0.1) * (1 + (-y - 0.26) * 2)
        b.lathe([(0.0, 0.0), (0.033, 0.0), (0.035, 0.006), (0.0, 0.006)], 10, GOLD,
                xf=tr(x, y, -0.002 + rr.uniform(0, 0.02)) @ rot_x(rr.uniform(-0.4, 0.4)) @ rot_y(rr.uniform(-0.4, 0.4)))
    return b.build(smooth_angle=45)


def statuette():
    """A golden dwarf bust on a plinth (a lost heirloom)."""
    b = MeshBuilder('statuette')
    b.frustum((0, 0, -0.1), (0.3, 0.3), (0.26, 0.26), 0.2, 'stone_dark', bevel=0.01)
    b.box((0, 0, 0.11), (0.28, 0.28, 0.02), GOLD2, bevel=0.004)
    # shoulders, beard, head, helm
    b.sphere((0, 0, 0.2), (0.12, 0.08, 0.07), GOLD, segs=16, rings=8)
    b.hull([Vector(p) for p in [(-0.07, -0.05, 0.3), (0.07, -0.05, 0.3), (0.0, -0.09, 0.12), (-0.05, -0.06, 0.17),
                                 (0.05, -0.06, 0.17), (0.0, -0.02, 0.3)]], GOLD)
    b.sphere((0, 0, 0.33), (0.065, 0.07, 0.075), GOLD, segs=16, rings=8)
    b.lathe([(0.075, 0.0), (0.078, 0.02), (0.06, 0.06), (0.0, 0.085)], 16, GOLD2, xf=tr(0, 0, 0.34))
    b.sphere((0, -0.068, 0.335), (0.015, 0.02, 0.02), GOLD, segs=8, rings=4)
    for s in (-1, 1):
        gem(b, (s * 0.025, -0.06, 0.35), 0.008, 'ruby', n=6)
    return b.build(smooth_angle=40)


def harp():
    b = MeshBuilder('harp')
    pts = []
    for i in range(13):
        t = i / 12
        a = math.pi * 1.1 * t
        pts.append(Vector((0.0, 0.25 * math.sin(a) + 0.1 * t, 0.55 * (1 - math.cos(a)) / 2 + 0.25 * t)))
    for p, q in zip(pts, pts[1:]):
        b.cylinder(p, q, 0.018, 0.018, 8, GOLD)
        b.sphere(q, (0.018,) * 3, GOLD, segs=8, rings=4)
    b.cylinder(pts[0], pts[-1], 0.02, 0.02, 8, GOLD)
    for i in range(1, 9):
        t = i / 9
        a = pts[0].lerp(pts[-1], t)
        c = pts[min(12, int(round(t * 12)))]
        b.cylinder(a, c, 0.002, 0.002, 4, 'silver', cap=False)
    return b.build(smooth_angle=45)


# --- the dwarf's gauntlets (scripts/hands/hand_model.gd) --------------------------------------------------
# Hand frame (Blender): fingers toward +Y, back of the hand +Z, origin at the palm centre; built as a LEFT hand
# (thumb on +X); the game mirrors the thumb side for the right hand by placing the thumb, the pieces are symmetric.

def g_palm():
    b = MeshBuilder('g_palm')
    # leather palm: a rounded slab
    b.sphere((0, 0, 0), (0.05, 0.052, 0.022), 'leather', segs=18, rings=10)
    b.box((0, 0, -0.002), (0.088, 0.08, 0.03), 'leather', bevel=0.012, segments=3)
    # steel back plate, slightly domed, with a gilded edge and rivets
    prof = []
    for i in range(7):
        t = i / 6
        prof.append((0.046 * math.sin(t * math.pi / 2 + 1e-3), 0.0))
    plate = [(-0.044, -0.042), (0.044, -0.042), (0.047, 0.02), (0.04, 0.042), (-0.04, 0.042), (-0.047, 0.02)]
    b.prism(plate, 0.012, 0.02, 'steel', bevel=0.004, segments=2)
    b.prism([(x * 1.06, y * 1.06) for x, y in plate], 0.01, 0.0135, GOLD2, bevel=0.002)
    for x, y in ((-0.034, -0.032), (0.034, -0.032), (-0.036, 0.028), (0.036, 0.028)):
        b.sphere((x, y, 0.021), (0.0045, 0.0045, 0.003), GOLD2, segs=8, rings=4)
    # a raised rune lozenge in the middle
    b.prism([(0, -0.016), (0.011, 0), (0, 0.016), (-0.011, 0)], 0.019, 0.023, GOLD2, bevel=0.0015)
    # knuckle guards
    for i in range(4):
        x = -0.03 + i * 0.02
        b.box((x, 0.044, 0.012), (0.018, 0.014, 0.012), 'steel', bevel=0.004, segments=2)
    return b.build(smooth_angle=40)


def g_cuff():
    b = MeshBuilder('g_cuff')
    # a snug leather wrist band behind the palm (toward -Y); the forearm's bracer slides into it
    prof = [(0.043, 0.0), (0.047, 0.006), (0.048, 0.036), (0.045, 0.042), (0.039, 0.042), (0.038, 0.004),
            (0.038, 0.0)]
    xf = tr(0, -0.04, 0) @ rot_x(math.pi / 2) @ scale(1.0, 0.72, 1.0)
    b.lathe(prof, 20, 'leather', xf=xf)
    b.lathe([(0.0475, 0.012), (0.0505, 0.015), (0.0505, 0.027), (0.0475, 0.03)], 20, GOLD2, xf=xf)
    return b.build(smooth_angle=45)


def g_finger():
    """One finger, knuckle at the origin, toward +Y (0.055 long): leather with two steel plates on the back."""
    b = MeshBuilder('g_finger')
    b.cylinder((0, 0.0, 0), (0, 0.048, 0), 0.0125, 0.0115, 10, 'leather')
    b.sphere((0, 0.048, 0), (0.0115, 0.0115, 0.0115), 'leather', segs=10, rings=5)
    b.sphere((0, 0.0, 0), (0.0125, 0.0125, 0.0125), 'leather', segs=10, rings=5)
    for y0, y1 in ((0.004, 0.026), (0.03, 0.05)):
        b.box((0, (y0 + y1) / 2, 0.0095), (0.02, y1 - y0, 0.006), 'steel', bevel=0.0025, segments=2)
    return b.build(smooth_angle=45)


def g_thumb():
    b = MeshBuilder('g_thumb')
    b.cylinder((0, 0.0, 0), (0, 0.044, 0), 0.0145, 0.013, 10, 'leather')
    b.sphere((0, 0.044, 0), (0.013, 0.013, 0.013), 'leather', segs=10, rings=5)
    b.sphere((0, 0.0, 0), (0.0145, 0.0145, 0.0145), 'leather', segs=10, rings=5)
    b.box((0, 0.024, 0.011), (0.022, 0.036, 0.006), 'steel', bevel=0.0025, segments=2)
    return b.build(smooth_angle=45)


ARM_XF = rot_x(math.pi / 2) @ scale(1.0, 0.8, 1.0)   # lathe +Z -> -Y (toward the shoulder), lathe +Y -> up


def g_bracer():
    """Forearm guard, wrist at the origin, 20 cm toward -Y (the game aims -Y at the shoulder): padded leather
    under a steel vambrace with gilded bands."""
    b = MeshBuilder('g_bracer')
    b.lathe([(0.0, 0.0), (0.035, 0.0), (0.039, 0.02), (0.045, 0.11), (0.049, 0.2), (0.0, 0.2)], 20, 'leather',
            xf=ARM_XF)
    for k in range(5):
        a = (k - 2) * 0.42
        for z0, z1 in ((0.04, 0.115), (0.12, 0.185)):
            zm = (z0 + z1) / 2
            r = 0.041 + 0.04 * zm + 0.003
            xf = ARM_XF @ tr(math.sin(a) * r, math.cos(a) * r, zm) @ rot_z(-a)
            b.box((0, 0, 0), (0.026, 0.006, z1 - z0), 'steel', bevel=0.002, xf=xf)
    for z in (0.028, 0.192):
        r = 0.041 + 0.04 * z + 0.006
        b.lathe([(r - 0.004, z - 0.008), (r, z - 0.006), (r, z + 0.006), (r - 0.004, z + 0.008)], 20, GOLD2, xf=ARM_XF)
    # a rune lozenge on top
    b.prism([(0, -0.014), (0.01, 0), (0, 0.014), (-0.01, 0)], 0.0, 0.004, GOLD2, bevel=0.001,
            xf=ARM_XF @ tr(0, 0.0498, 0.078) @ rot_x(-math.pi / 2))
    return b.build(smooth_angle=40)


def g_sleeve():
    """Quilted sleeve, 1 m toward -Y from the origin: the game stretches it from the bracer to the shoulder."""
    b = MeshBuilder('g_sleeve')
    prof = [(0.0, 0.0), (0.044, 0.0)]
    for k in range(11):
        z = 0.02 + k * 0.09
        r = 0.047 + 0.02 * z
        prof += [(r, z), (r + 0.005, z + 0.045)]
    prof += [(0.068, 1.0), (0.0, 1.0)]
    b.lathe(prof, 18, 'cloth_red', xf=ARM_XF)
    return b.build(smooth_angle=50)


def main():
    lib.reset_scene()
    for f in (g_palm, g_cuff, g_finger, g_thumb, g_bracer, g_sleeve, t_coin, t_goblet, t_ingot, t_gem, t_crown, t_chest, t_vase, t_sword, t_tray,
              shield, helmet, plate, candelabra, urn, coin_stacks, chest_open, sword_stuck, axe, goblet_tipped,
              gem_cluster, jar_spill, statuette, harp):
        ob = f()
        print('%-14s %6d faces' % (ob.name, len(ob.data.polygons)))
    lib.export_glb(os.path.join(lib.MODELS, 'props.glb'))


if __name__ == '__main__':
    main()
