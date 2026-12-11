"""Architecture kit of the vault and the dwarven halls -> game/assets/models/arch.glb

One GLB, one object per piece, each with its origin where the level places it (see scripts/world/level.gd).
Blender axes: +Z up, a piece's front faces -Y (Godot +Z). Sizes in metres:

  pillar         timber column (oak core, four posts, iron bands) on a stone base, 3 m square, from its plinth top
                 (z = 0) to the vault ceiling (z = 20.4)
  plinth         7 x 7 m stepped pillar base rising out of the gold (z from -1.4 to 0)
  arcade         arched wall between two pillars 10 m apart (springs at 12.4 m, closes the nave up to the ceiling)
  arch_side      arched wall from a pillar to the side wall (7 m)
  wall_bay       10 m of the vault's side wall: ashlar, a great carved niche, a frieze
  wall_plain     10 m of plain ashlar wall (behind the dragon's mountain, around the landing)
  ceiling_tile   10 x 10 m of coffered ceiling
  statue         a 16 m dwarf king leaning on his hammer (on a 2 m pedestal)
  great_door     the sealed great door with its stepped frame (14 x 16 m)
  causeway       4 m of raised stone causeway, 3.2 m wide, top at z = 0, 4 m deep
  causeway_end   square platform 6 x 6 m (causeway crossings and ends)
  stairs         12 steps from z = 0 down to z = -2.4 over 4.5 m (toward -Y = Godot +Z... see level.gd)
  balustrade     2 m of stout balustrade (rail at 1.0 m)
  baluster_post  end post of a balustrade
  brazier        bronze brazier on a pedestal (coals in the bowl)
  lamp           hanging dwarven lantern (glowing crystal) on 6 m of chain, origin at the chain's top
  rib            corridor rib arch for a 2.2 m wide, 2.6 m tall passage
  doorway        stepped doorway frame for a 2.2 x 2.6 m opening (3.6 m wide, 3.4 m tall)
  flag           one flagstone (1 x 1 m, 0.2 thick; the level scales and tints the instances)
  rubble         a few fallen blocks (decor)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
from lib import MeshBuilder, rot_x, rot_y, rot_z, tr, scale  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

R = lib.rng(11)

STONE = 'stone'
TRIM = 'stone_trim'
DARK = 'stone_dark'
GOLD = 'gold_trim'
BRONZE = 'bronze'
IRON = 'iron'
COAL = 'coal'
GLOW = 'lamp_glow'


def tint():
    k = R.uniform(0.86, 1.08)
    return (k, k * R.uniform(0.98, 1.02), k * R.uniform(0.97, 1.03), 1.0)


# --- reusable ornaments -----------------------------------------------------------------------------------

def lozenge(b, cx, cz, w, h, depth, mat, face_y=0.0, xf=None):
    """A diamond relief on a -Y facing surface at y = face_y."""
    poly = [(cx, cz - h / 2), (cx + w / 2, cz), (cx, cz + h / 2), (cx - w / 2, cz)]
    # prism() extrudes along +Z; rot_x(90) turns that into a relief in the XZ plane standing out toward -Y.
    return b.prism(poly, 0.0, depth, mat, bevel=min(w, h) * 0.08,
                   xf=(xf or lib.Matrix.Identity(4)) @ tr(0, face_y, 0) @ rot_x(math.pi / 2))


def chevron_band(b, x0, x1, z0, height, depth, mat, face_y=0.0, xf=None, step=1.2):
    """A row of stepped chevrons (dwarven frieze) on a -Y facing surface."""
    n = max(1, int((x1 - x0) / step))
    w = (x1 - x0) / n
    base = (xf or lib.Matrix.Identity(4)) @ tr(0, face_y, 0) @ rot_x(math.pi / 2)
    for i in range(n):
        cx = x0 + w * (i + 0.5)
        t = height * 0.28
        b.prism([(cx - w * 0.46, z0), (cx - w * 0.46 + t, z0), (cx, z0 + height - t * 1.2), (cx + w * 0.46 - t, z0),
                 (cx + w * 0.46, z0), (cx, z0 + height)], 0.0, depth, mat, xf=base)


def ashlar(b, x0, x1, z0, z1, face_y, depth=(0.05, 0.11), row=1.1, length=(1.3, 2.6), bevel=0.05, mat=STONE,
           xf=None, holes=()):
    """Staggered bevelled stone blocks covering a -Y facing wall face (y = face_y) from x0..x1, z0..z1, skipping
    blocks that overlap any (xa, za, xb, zb) rectangle in `holes`."""
    z = z0
    r = 0
    while z < z1 - 0.05:
        h = min(row, z1 - z)
        x = x0 - (R.uniform(0.3, 0.9) if r % 2 else 0.0)
        while x < x1 - 0.05:
            L = R.uniform(*length)
            a, c = max(x, x0), min(x + L, x1)
            blocked = any(a < hx1 and c > hx0 and z < hz1 and z + h > hz0 for hx0, hz0, hx1, hz1 in holes)
            if c - a > 0.2 and not blocked:
                d = R.uniform(*depth)
                b.box(((a + c) / 2, face_y - d / 2 + 0.02, z + h / 2), (c - a - 0.03, d + 0.04, h - 0.03), mat,
                      bevel=bevel, xf=xf, color=tint())
            x += L
        z += h
        r += 1


def door_shape(w, h):
    """Dwarven doorway outline (flat sides, cut corners, flat top), base on z = 0."""
    sh = w * 0.32
    return [(-w / 2, 0), (w / 2, 0), (w / 2, h - sh * 0.6), (sh * 0.6, h), (-sh * 0.6, h), (-w / 2, h - sh * 0.6)]


def door_ring(wo, ho, wi, hi):
    """The band between two doorway outlines, open at the bottom (one simple polygon)."""
    so, si = wo * 0.32, wi * 0.32
    return [(-wo / 2, 0), (-wi / 2, 0), (-wi / 2, hi - si * 0.6), (-si * 0.6, hi), (si * 0.6, hi), (wi / 2, hi - si * 0.6),
            (wi / 2, 0), (wo / 2, 0), (wo / 2, ho - so * 0.6), (so * 0.6, ho), (-so * 0.6, ho), (-wo / 2, ho - so * 0.6)]


# --- pieces -----------------------------------------------------------------------------------------------

def pillar():
    """A great timber column on a stepped stone base: a core of vertical oak planks, four round oak posts at the
    corners, black iron bands, a carved wooden belt where the arcades spring and big curved brackets near the top
    that carry the roof trusses. From the plinth top (z = 0) to the ceiling (z = 20.4); 3 m square."""
    b = MeshBuilder('pillar')
    H = 20.4
    WD, WL = 'wood_dark', 'wood'

    def ring(z, h, w, mat=STONE, bevel=0.08):
        b.box((0, 0, z + h / 2), (w, w, h), mat, bevel=bevel)

    # Stone base, stepped.
    ring(0.0, 0.7, 4.2, TRIM, 0.1)
    ring(0.7, 0.5, 3.8, STONE, 0.08)
    ring(1.2, 0.25, 3.5, GOLD, 0.03)
    # Oak core: chamfered square of vertical planks (grooves every 0.35 m).
    c, sq = 0.3, 1.4
    poly = [(-sq + c, -sq), (sq - c, -sq), (sq, -sq + c), (sq, sq - c), (sq - c, sq), (-sq + c, sq), (-sq, sq - c), (-sq, -sq + c)]
    b.prism(poly, 1.45, H, WD, bevel=0.03)
    for k in range(4):
        xf = rot_z(k * math.pi / 2)
        for n in range(-3, 4):
            b.box((n * 0.35, -sq - 0.005, (1.45 + H) / 2), (0.035, 0.02, H - 1.45), 'black', xf=xf)
    # Four round corner posts.
    for x in (-1.3, 1.3):
        for y in (-1.3, 1.3):
            b.cylinder((x, y, 1.45), (x, y, H), 0.28, 0.28, 14, WL)
            b.cylinder((x, y, 1.45), (x, y, 1.8), 0.33, 0.31, 14, IRON)
    # Iron bands with rivets every 2.6 m.
    for z in (3.4, 6.0, 8.6, 13.6, 18.8):
        for k in range(4):
            xf = rot_z(k * math.pi / 2)
            b.box((0, -1.47, z), (3.2, 0.1, 0.24), IRON, bevel=0.02, xf=xf)
            for x in (-0.9, -0.3, 0.3, 0.9):   # brass rivets
                b.box((x, -1.54, z), (0.08, 0.05, 0.08), GOLD, bevel=0.015, xf=xf)
    # A small gilded lozenge on each face between the bands (dwarven work on the oak).
    for k in range(4):
        xf = rot_z(k * math.pi / 2)
        for z in (4.7, 7.3):
            lozenge(b, 0.0, z, 0.5, 0.8, 0.1, GOLD, face_y=-sq, xf=xf)
    # Belt where the arcades spring: stacked beams on carved brackets.
    ring(11.3, 0.4, 3.4, WD, 0.04)
    ring(11.7, 0.15, 3.55, GOLD, 0.02)
    ring(11.85, 0.5, 3.7, WD, 0.05)
    for k in range(4):
        xf = rot_z(k * math.pi / 2)
        for x in (-0.75, 0.0, 0.75):
            # profile: x = out from the face (-Y), y = up (Z); extruded across the face (X)
            m = Matrix(((0, 0, -1, 0), (-1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
            b.prism([(0, 0), (0.55, 0), (0.12, -1.1), (0, -1.1)], -0.15, 0.15, WL, bevel=0.03,
                    xf=xf @ tr(x, -sq, 11.3) @ m)
    # Curved brackets near the top reaching out under the roof trusses.
    for k in range(4):
        xf = rot_z(k * math.pi / 2)
        prev = None
        for n in range(9):
            t = n / 8
            p = (0.0, -sq - 0.05 - 1.4 * (1 - math.cos(t * math.pi / 2)), 14.4 + 2.2 * math.sin(t * math.pi / 2))
            if prev is not None:
                q0 = xf @ Vector(prev)
                q1 = xf @ Vector(p)
                b.cylinder(tuple(q0), tuple(q1), 0.17, 0.17, 8, WL)
            prev = p
        b.box((0, -sq - 0.75, 16.65), (0.4, 1.7, 0.3), WD, bevel=0.03, xf=xf)
    ring(16.8, 0.35, 3.3, WD, 0.04)
    ring(19.6, 0.8, 4.2, WD, 0.06)
    ring(19.5, 0.12, 4.3, GOLD, 0.02)
    return b.build(smooth_angle=35)


def plinth():
    b = MeshBuilder('plinth')
    b.box((0, 0, -2.35), (7.0, 7.0, 3.3), STONE, bevel=0.12)  # goes down into the gold
    b.box((0, 0, -0.35), (6.6, 6.6, 0.7), TRIM, bevel=0.1)
    b.box((0, 0, -0.02), (6.4, 6.4, 0.06), STONE, bevel=0.02)
    for k in range(4):
        xf = rot_z(k * math.pi / 2)
        ashlar(b, -3.4, 3.4, -4.0, -0.7, -3.5, depth=(0.03, 0.08), row=0.8, length=(1.0, 2.0), bevel=0.04, xf=xf)
        b.box((0, -3.32, -0.35), (6.6, 0.06, 0.12), GOLD, bevel=0.01, xf=xf)
    return b.build()


def arch_wall(name, span, wall_w, H=8.0, depth=1.6, rise=3.1):
    """A wall `wall_w` wide (along X) and H tall (from the springing at z=0) with an angular arch opening of
    `span`, `rise` high, plus a protruding arch band and keystone on both faces. Depth along Y, centred."""
    b = MeshBuilder(name)
    s = span / 2
    W = wall_w / 2
    vert = rise * 0.35
    shoulder = s * 0.42
    # Build the wall polygon CCW: bottom-left, along the bottom to the opening, up and over it, down, to the
    # bottom-right, up the right side, across the top, down the left side.
    poly = [(-W, -1.0), (-s, -1.0), (-s, vert), (-shoulder, rise), (shoulder, rise), (s, vert), (s, -1.0), (W, -1.0),
            (W, H), (-W, H)]
    # prism extrudes along Z: build in XY then rotate so the polygon lies in XZ, extruded along Y.
    to_xz = tr(0, depth / 2, 0) @ rot_x(math.pi / 2)
    b.prism(poly, 0.0, depth, STONE, bevel=0.06, xf=to_xz)
    # Arch band (protrudes 0.25 on each face) and a gold inner lip.
    t = 0.75
    outer = [(-s - t, -1.0), (-s - t, vert + t * 0.4), (-shoulder - t * 0.4, rise + t), (shoulder + t * 0.4, rise + t),
             (s + t, vert + t * 0.4), (s + t, -1.0)]
    inner = [(s, -1.0), (s, vert), (shoulder, rise), (-shoulder, rise), (-s, vert), (-s, -1.0)]
    band = outer + inner
    b.prism(band, 0.0, depth + 0.5, TRIM, bevel=0.06, xf=tr(0, (depth + 0.5) / 2, 0) @ rot_x(math.pi / 2))
    lip_o = [(-s - 0.12, -1.0), (-s - 0.12, vert + 0.05), (-shoulder - 0.05, rise + 0.12), (shoulder + 0.05, rise + 0.12),
             (s + 0.12, vert + 0.05), (s + 0.12, -1.0)]
    b.prism(lip_o + inner, 0.0, depth + 0.62, GOLD, bevel=0.015, xf=tr(0, (depth + 0.62) / 2, 0) @ rot_x(math.pi / 2))
    # Keystone with a lozenge, both faces.
    for side in (-1, 1):
        xf = rot_z(0 if side < 0 else math.pi)
        b.frustum((0, -(depth / 2 + 0.25), rise - 0.1), (1.0, 0.3), (1.5, 0.5), t + 0.5, TRIM, bevel=0.05, xf=xf)
        lozenge(b, 0.0, rise + t * 0.5, 0.5, 0.7, 0.12, GOLD, face_y=-(depth / 2 + 0.45), xf=xf)
        # frieze over the arch
        chevron_band(b, -W + 0.4, W - 0.4, rise + t + 0.9, 0.9, 0.12, TRIM, face_y=-depth / 2, xf=xf, step=1.1)
        # Half-timbering above the arch: oak sill and head beams, posts and alternating braces on the stone.
        zt0, zt1 = rise + t + 2.1, H - 0.35
        if zt1 - zt0 > 0.8:
            for z in (zt0, zt1):
                b.box((0, -depth / 2 - 0.12, z), (wall_w - 0.1, 0.3, 0.42), 'wood_dark', bevel=0.03, xf=xf)
            n = max(2, int(wall_w / 2.2))
            xs = [-W + 0.35 + i * (wall_w - 0.7) / n for i in range(n + 1)]
            for i, x in enumerate(xs):
                b.box((x, -depth / 2 - 0.1, (zt0 + zt1) / 2), (0.3, 0.26, zt1 - zt0), 'wood_dark', bevel=0.03, xf=xf)
                if i < n:
                    x2 = xs[i + 1]
                    a = math.atan2(zt1 - zt0, x2 - x) * (1 if i % 2 == 0 else -1)
                    ln = math.hypot(x2 - x, zt1 - zt0) - 0.2
                    b.box((0, 0, 0), (ln, 0.22, 0.24), 'wood_dark', bevel=0.02,
                          xf=xf @ tr((x + x2) / 2, -depth / 2 - 0.08, (zt0 + zt1) / 2) @ rot_y(-a))
        else:
            b.box((0, -depth / 2 - 0.12, zt0), (wall_w - 0.1, 0.3, 0.42), 'wood_dark', bevel=0.03, xf=xf)
    return b.build()


def wall(name, niche):
    """10 m of side wall, front face at y = 0 facing -Y, from z = 0 (the vault's stone floor, under the gold) to
    z = 21.6 (ceiling). Pilasters at both ends."""
    b = MeshBuilder(name)
    W, H = 10.0, 21.6
    b.box((0, 0.8, H / 2), (W, 1.6, H), DARK)
    ashlar(b, -W / 2, W / 2, 0.0, 15.0, 0.0)
    for x in (-W / 2, W / 2):  # engaged pilasters (half of each falls in the next bay)
        b.box((x, -0.25, H / 2), (1.6, 0.6, H), STONE, bevel=0.08)
        b.box((x, -0.6, 2.0), (2.0, 0.6, 4.0), TRIM, bevel=0.08)
        b.box((x, -0.58, 14.9), (1.9, 0.6, 0.6), TRIM, bevel=0.06)
        b.box((x, -0.6, 15.2), (2.0, 0.2, 0.12), GOLD, bevel=0.02)
    # Frieze and upper courses.
    b.box((0, -0.12, 15.3), (W, 0.36, 0.5), TRIM, bevel=0.06)
    chevron_band(b, -W / 2 + 0.8, W / 2 - 0.8, 15.6, 1.2, 0.14, TRIM, face_y=-0.12, step=1.05)
    b.box((0, -0.18, 17.0), (W, 0.4, 0.35), TRIM, bevel=0.05)
    ashlar(b, -W / 2, W / 2, 17.2, H, 0.0, row=1.4, length=(1.8, 3.2), depth=(0.03, 0.06))
    if niche:
        # A great carved niche: stepped dwarven door-shape, a recessed dark panel with a mountain-and-sun relief.
        cx, z0, w, h = 0.0, 3.0, 4.6, 9.5
        # Three stepped orders around the opening: the outermost stands out the most, so it reads as a recess.
        for k, (grow, d, mat) in enumerate([(1.8, 0.95, TRIM), (1.1, 0.62, STONE), (0.5, 0.38, TRIM)]):
            b.prism(door_ring(w + grow * 2, h + grow, w + (grow - 0.6) * 2 if k < 2 else w, h + grow - 0.6 if k < 2 else h),
                    0.0, d, mat, bevel=0.05, xf=tr(cx, 0.02, z0) @ rot_x(math.pi / 2))
        # the dark panel and its relief
        b.prism(door_shape(w, h), 0.0, 0.17, 'wood_dark', xf=tr(cx, 0.02, z0) @ rot_x(math.pi / 2))
        base = tr(cx, -0.15, z0)
        # mountain: three stepped triangles
        for i, (pw, ph) in enumerate([(3.6, 3.2), (2.6, 2.5), (1.6, 1.7)]):
            b.prism([(-pw / 2, 0.6 + i * 0.25), (pw / 2, 0.6 + i * 0.25), (0, 0.6 + ph)], 0.0, 0.18 + i * 0.07,
                    TRIM if i < 2 else GOLD, bevel=0.03, xf=base @ rot_x(math.pi / 2))
        # sun with rays above the peak
        b.cylinder((0, -0.15, z0 + 5.6), (0, -0.45, z0 + 5.6), 0.7, 0.7, 16, GOLD)
        for k in range(12):
            a = k * math.tau / 12
            L = 1.6 if k % 2 == 0 else 1.15
            xf = base @ tr(0, 0, 5.6) @ rot_y(-a)
            b.prism([(0.85, -0.09), (L, -0.03), (L, 0.03), (0.85, 0.09)], 0.0, 0.16, GOLD, xf=xf @ rot_x(math.pi / 2))
        # two guardian hammers flanking the panel
        for x in (-1.75, 1.75):
            b.box((x, -0.25, z0 + 2.2), (0.18, 0.2, 3.6), TRIM, bevel=0.03)
            b.box((x, -0.28, z0 + 4.1), (0.8, 0.3, 0.5), TRIM, bevel=0.05)
    return b.build()


def ceiling_tile():
    b = MeshBuilder('ceiling_tile')
    # An oak ceiling (the hall is deep underground): a grid of heavy dark beams, each coffer a stepped oak frame
    # around a planked panel with a gilded boss.
    b.box((0, 0, 0.6), (10.0, 10.0, 1.2), 'wood_dark')
    for i in range(2):
        for j in range(2):
            cx, cy = -2.5 + i * 5, -2.5 + j * 5
            for k, (w, d) in enumerate([(4.6, 0.25), (3.9, 0.12), (3.7, 0.3)]):
                b.box((cx, cy, -d * (k + 0.5) - (0.06 if k == 2 else 0.0)), (w, w, d),
                      'wood_dark' if k == 0 else (GOLD if k == 1 else 'wood'), bevel=0.04 if k != 1 else 0.02)
            for n in range(-4, 5):   # plank seams on the panel
                b.box((cx + n * 0.4, cy, -1.0), (0.025, 3.6, 0.02), 'black')
            b.box((cx, cy, -1.06), (0.7, 0.7, 0.12), GOLD, bevel=0.03, xf=None)
    for k in (-5.0, 0.0, 5.0):
        b.box((k, 0, -0.55), (0.9, 10.0, 1.1), 'wood_dark', bevel=0.05)
        b.box((0, k, -0.55), (10.0, 0.9, 1.1), 'wood_dark', bevel=0.05)
        b.box((k, 0, -1.08), (0.94, 10.0, 0.06), IRON)
        b.box((0, k, -1.08), (10.0, 0.94, 0.06), IRON)
    return b.build()


def statue():
    """A dwarf king leaning on his war hammer. Origin at the pedestal's base centre, facing -Y."""
    b = MeshBuilder('statue')
    # Pedestal.
    b.box((0, 0, 0.6), (7.2, 6.0, 1.2), TRIM, bevel=0.1)
    b.box((0, 0, 1.55), (6.4, 5.2, 0.7), STONE, bevel=0.08)
    b.box((0, -2.62, 1.55), (6.0, 0.06, 0.16), GOLD, bevel=0.01)
    ashlar(b, -3.6, 3.6, 0.0, 1.2, -3.0, depth=(0.02, 0.05), row=0.6, length=(0.9, 1.6), bevel=0.03, mat=TRIM)
    z = 1.9
    # Boots.
    for x in (-1.1, 1.1):
        b.box((x, -0.7, z + 0.45), (1.3, 2.4, 0.9), STONE, bevel=0.15, segments=2)
        b.box((x, -1.6, z + 0.25), (1.2, 0.6, 0.5), TRIM, bevel=0.12, segments=2)
    # Robe / armoured skirt: a stack of tapering plates.
    for i in range(5):
        z0 = z + 0.7 + i * 1.0
        wb = 4.8 - i * 0.22
        b.frustum((0, 0.1, z0), (wb, 3.2 - i * 0.12), (wb - 0.25, 3.05 - i * 0.12), 1.02, STONE if i % 2 else TRIM, bevel=0.08)
        b.box((0, -1.55 + i * 0.06, z0 + 0.12), (wb - 0.4, 0.12, 0.1), GOLD, bevel=0.02)
    # Belt with a great buckle.
    zb = z + 5.7
    b.box((0, 0.1, zb + 0.35), (4.0, 2.9, 0.75), TRIM, bevel=0.1)
    b.box((0, -1.42, zb + 0.35), (1.2, 0.3, 0.95), GOLD, bevel=0.06)
    b.box((0, -1.6, zb + 0.35), (0.6, 0.12, 0.45), TRIM, bevel=0.04)
    # Torso: a broad armoured chest.
    zt = zb + 0.7
    b.frustum((0, 0.1, zt), (3.8, 2.7), (4.8, 2.9), 3.6, STONE, bevel=0.12, segments=2)
    for i in range(3):
        b.frustum((0, -1.25, zt + 0.4 + i * 1.05), (2.9 + i * 0.4, 0.3), (3.2 + i * 0.4, 0.34), 0.8, TRIM, bevel=0.06)
    # Pauldrons.
    for s in (-1, 1):
        for i in range(3):
            b.box((s * (2.55 + i * 0.1), 0.15, zt + 3.4 - i * 0.55), (1.9 - i * 0.1, 2.8 - i * 0.15, 0.7), TRIM if i == 0 else STONE,
                  bevel=0.12, segments=2, xf=None)
        b.box((s * 2.6, -1.25, zt + 3.4), (1.7, 0.08, 0.14), GOLD, bevel=0.02)
        # Arms: upper arm down, forearm forward to the hammer's pommel.
        ua = tr(s * 2.5, -0.05, zt + 2.1) @ rot_x(0.12)
        b.box((0, 0, 0), (1.3, 1.4, 2.8), STONE, bevel=0.15, segments=2, xf=ua)
        fa = tr(s * 1.45, -1.2, zt + 0.7) @ rot_z(-s * 0.75) @ rot_x(math.pi / 2 + 0.1)
        b.box((0, 0, 0), (1.15, 1.2, 2.6), STONE, bevel=0.15, segments=2, xf=fa)
        b.box((0, 0, 1.0), (1.3, 1.35, 0.4), GOLD, bevel=0.05, xf=fa)  # bracer ring
        # Fists on the pommel.
        b.box((s * 0.55, -2.25, zt + 0.55), (1.0, 1.1, 1.05), STONE, bevel=0.2, segments=2)
    # The hammer: haft down to a head resting on the pedestal.
    b.cylinder((0, -2.3, z + 0.95), (0, -2.3, zt + 1.3), 0.28, 0.28, 10, TRIM)
    b.box((0, -2.3, zt + 1.25), (0.75, 0.75, 0.45), GOLD, bevel=0.06)
    b.box((0, -2.3, z + 0.55), (2.8, 1.3, 1.1), STONE, bevel=0.12, segments=2)
    for x in (-1.25, 1.25):
        b.box((x, -2.3, z + 0.55), (0.3, 1.4, 1.2), GOLD, bevel=0.03)
    lozenge(b, 0.0, z + 0.55, 0.5, 0.7, 0.1, GOLD, face_y=-2.95)
    # Head: helmet, face, the beard.
    zh = zt + 3.7
    b.box((0, 0.15, zh + 0.95), (1.9, 1.9, 1.9), STONE, bevel=0.2, segments=2)  # face block
    b.box((0, -0.85, zh + 1.15), (0.42, 0.5, 0.75), STONE, bevel=0.12, segments=2)  # nose
    b.box((0, -0.86, zh + 1.6), (1.6, 0.35, 0.28), TRIM, bevel=0.08)  # brow
    for x in (-0.45, 0.45):
        b.box((x, -0.82, zh + 1.38), (0.38, 0.1, 0.12), DARK)  # eyes in shadow
    # helmet: a tall angular helm with cheek guards and a crest
    b.frustum((0, 0.15, zh + 1.75), (2.3, 2.3), (1.6, 1.8), 1.3, TRIM, bevel=0.1)
    b.box((0, 0.15, zh + 1.8), (2.4, 2.4, 0.3), GOLD, bevel=0.05)
    b.frustum((0, 0.15, zh + 3.05), (0.5, 1.6), (0.25, 1.2), 1.2, GOLD, bevel=0.05)
    for s in (-1, 1):
        b.frustum((s * 1.05, 0.0, zh + 0.6), (0.35, 1.6), (0.3, 1.9), 1.3, TRIM, bevel=0.06)
        b.prism([(0, 0), (0.9, 0.3), (1.6, 1.3), (0.4, 0.7)], -0.15, 0.15, GOLD, bevel=0.03,
                xf=tr(s * 1.15, 0.2, zh + 2.4) @ rot_x(math.pi / 2) @ scale(s, 1, 1))  # wings on the helm
    # Beard: from the face down over the chest in stepped, banded plaits.
    for i, x in enumerate((-0.62, 0.0, 0.62)):
        top = zh + 0.7
        bot = zt + (1.2 if i == 1 else 1.9)
        b.frustum((x, -1.55, bot), (0.42, 0.35), (0.62, 0.45), top - bot, STONE, bevel=0.1, segments=2)
        for k in range(int((top - bot) / 0.7)):
            b.box((x, -1.58, bot + 0.3 + k * 0.7), (0.6, 0.5, 0.12), GOLD if k % 2 == 0 else TRIM, bevel=0.03)
    b.frustum((0, -1.0, zh + 0.45), (2.2, 0.9), (1.9, 0.9), 0.8, STONE, bevel=0.15, segments=2)  # moustache mass
    return b.build()


def great_door():
    b = MeshBuilder('great_door')
    W, H = 8.0, 12.0
    # Stepped frame (three nested angular frames).
    for i, (grow, d, mat) in enumerate([(3.0, 1.2, STONE), (2.0, 1.6, TRIM), (1.0, 2.0, STONE)]):
        ww, hh = W + grow * 2, H + grow
        sh = ww * 0.22
        outer = [(-ww / 2, 0), (ww / 2, 0), (ww / 2, hh - sh), (sh * 0.8, hh), (-sh * 0.8, hh), (-ww / 2, hh - sh)]
        inner_w = W + (grow - 1.0) * 2
        inner_h = H + grow - 1.0
        ish = inner_w * 0.22
        inner = [(inner_w / 2, 0), (inner_w / 2, inner_h - ish), (ish * 0.8, inner_h), (-ish * 0.8, inner_h),
                 (-inner_w / 2, inner_h - ish), (-inner_w / 2, 0)]
        poly = [(-ww / 2, 0), (-inner_w / 2, 0), (-inner_w / 2, inner_h - ish), (-ish * 0.8, inner_h), (ish * 0.8, inner_h),
                (inner_w / 2, inner_h - ish), (inner_w / 2, 0), (ww / 2, 0), (ww / 2, hh - sh), (sh * 0.8, hh),
                (-sh * 0.8, hh), (-ww / 2, hh - sh)]
        b.prism(poly, 0.0, d, mat, bevel=0.08, xf=tr(0, 0.4, 0) @ rot_x(math.pi / 2))
    # Door leaves (closed) with geometric gold inlay.
    sh = W * 0.22
    leaf = [(-W / 2, 0), (W / 2, 0), (W / 2, H - sh), (sh * 0.8, H), (-sh * 0.8, H), (-W / 2, H - sh)]
    b.prism(leaf, 0.0, 0.6, 'wood_dark', xf=tr(0, 0.5, 0) @ rot_x(math.pi / 2))
    # Oak planks (grooves) and black iron straps with rivets across both leaves.
    for k in range(1, 10):
        x = -W / 2 + k * W / 10
        top = H if abs(x) < sh * 0.8 else H - sh + (W / 2 - abs(x)) * (sh / (W / 2 - sh * 0.8))
        b.box((x, -0.11, top / 2), (0.05, 0.04, top - 0.05), 'black')
    for z in (1.2, 9.8):
        b.box((0, -0.16, z), (W - 0.1, 0.1, 0.42), IRON, bevel=0.03)
        for k in range(17):
            b.sphere((-W / 2 + 0.35 + k * (W - 0.7) / 16, -0.22, z), (0.06, 0.05, 0.06), IRON, segs=8, rings=4)
    base = tr(0, -0.12, 0) @ rot_x(math.pi / 2)
    b.prism([(-0.06, 0.0), (0.06, 0.0), (0.06, H - 0.1), (-0.06, H - 0.1)], 0.0, 0.1, GOLD, xf=base)  # the seam
    for k, (rw, rh) in enumerate([(6.4, 8.0), (4.6, 5.8), (2.8, 3.6), (1.2, 1.6)]):
        cz = 5.6
        t = 0.12
        outer = [(0, cz - rh / 2), (rw / 2, cz), (0, cz + rh / 2), (-rw / 2, cz)]
        inner = [(0, cz - rh / 2 + t * 1.6), (rw / 2 - t * 1.6, cz), (0, cz + rh / 2 - t * 1.6), (-rw / 2 + t * 1.6, cz)]
        for i in range(4):  # the diamond ring as four bars
            j = (i + 1) % 4
            b.prism([outer[i], outer[j], inner[j], inner[i]], 0.0, 0.1, GOLD, xf=base)
    for x in (-2.9, 2.9):  # great ring handles
        b.cylinder((x, -0.1, 4.6), (x, -0.4, 4.6), 0.35, 0.35, 12, GOLD)
        b.box((x, -0.42, 3.9), (0.16, 0.16, 1.4), GOLD, bevel=0.03)
    # The lintel's emblem: a hammer over the peak.
    b.box((0, -1.65, H + 1.6), (2.4, 0.4, 1.6), TRIM, bevel=0.08)
    lozenge(b, 0.0, H + 1.6, 1.4, 1.2, 0.18, GOLD, face_y=-1.85)
    return b.build()


def causeway():
    b = MeshBuilder('causeway')
    W, L, D = 3.2, 4.0, 4.0
    b.box((0, 0, -D / 2), (W, L, D), STONE)
    # paving
    n = 4
    for i in range(n):
        for j, (x0, x1) in enumerate([(-1.35, -0.15), (-0.15, 1.35)] if i % 2 == 0 else [(-1.35, 0.45), (0.45, 1.35)]):
            b.box(((x0 + x1) / 2, -L / 2 + (i + 0.5) * L / n, -0.08 + R.uniform(-0.01, 0.0)), (x1 - x0 - 0.03, L / n - 0.03, 0.16),
                  STONE, bevel=0.025, color=tint())
    # kerbs
    for s in (-1, 1):
        b.box((s * 1.475, 0, 0.04), (0.25, L - 0.02, 0.24), TRIM, bevel=0.04)
        b.box((s * 1.62, 0, -0.06), (0.06, L, 0.08), GOLD, bevel=0.01)
        # side faces with ashlar and a buttress in the middle
        xf = rot_z(s * math.pi / 2)
        ashlar(b, -L / 2, L / 2, -D, -0.3, -W / 2, row=0.7, length=(0.9, 1.8), depth=(0.03, 0.07), bevel=0.03, xf=xf)
        b.box((s * (W / 2 + 0.25), 0, -D / 2 - 0.4), (0.5, 1.0, D - 0.8), TRIM, bevel=0.06)
        b.frustum((s * (W / 2 + 0.15), 0, -0.8), (0.3, 1.0), (0.05, 1.0), 0.6, TRIM, bevel=0.03)
    return b.build()


def causeway_end():
    """6 x 6 m platform (crossings, the dais): open on every side so causeways join it; corner posts only."""
    b = MeshBuilder('causeway_end')
    S, D = 6.0, 4.0
    b.box((0, 0, -D / 2), (S, S, D), STONE)
    for i in range(5):
        for j in range(5):
            b.box((-S / 2 + 0.15 + (i + 0.5) * (S - 0.3) / 5, -S / 2 + 0.15 + (j + 0.5) * (S - 0.3) / 5, -0.08 + R.uniform(-0.012, 0.0)),
                  ((S - 0.3) / 5 - 0.03, (S - 0.3) / 5 - 0.03, 0.16), STONE, bevel=0.025, color=tint())
    b.box((0, 0, -0.07), (1.6, 1.6, 0.16), GOLD, bevel=0.02, xf=rot_z(math.pi / 4))
    b.box((0, 0, -0.06), (1.2, 1.2, 0.16), TRIM, bevel=0.02, xf=rot_z(math.pi / 4))
    for k in range(4):
        xf = rot_z(k * math.pi / 2)
        b.box((0, -S / 2 + 0.06, -0.12), (S, 0.12, 0.12), TRIM, bevel=0.02, xf=xf)
        ashlar(b, -S / 2, S / 2, -D, -0.3, -S / 2, row=0.7, length=(0.9, 1.8), depth=(0.03, 0.07), bevel=0.03, xf=xf)
        b.box((0, -S / 2 - 0.03, -0.24), (S, 0.06, 0.08), GOLD, bevel=0.01, xf=xf)
        b.box((S / 2 - 0.2, -S / 2 + 0.2, 0.1), (0.4, 0.4, 0.4), TRIM, bevel=0.05, xf=xf)
        b.frustum((S / 2 - 0.2, -S / 2 + 0.2, 0.3), (0.3, 0.3), (0.05, 0.05), 0.25, GOLD, bevel=0.01, xf=xf)
    return b.build()


def stairs():
    """12 steps going down toward -Y: the top step's edge at y = 0, z = 0; the bottom at y = -4.5, z = -2.4.
    4.4 m wide with cheek walls."""
    b = MeshBuilder('stairs')
    n = 12
    run, rise = 4.5 / n, 2.4 / n
    for i in range(n):
        top = -rise * (i + 1)
        y0 = -run * i
        b.box((0, y0 - run / 2 - 0.02, top - 0.5), (4.0, run + 0.04, 1.0), STONE, bevel=0.03, color=tint())
        b.box((0, y0 - run + 0.04, top + 0.005), (4.0, 0.08, 0.03), TRIM, bevel=0.01)
    for s in (-1, 1):
        # cheek walls: a sloped parapet
        b.prism([(0.3, -3.2), (0.3, 0.85), (-4.6, -1.55), (-4.6, -3.2)], 0.0, 0.4, TRIM, bevel=0.05,
                xf=tr(s * 2.2 - 0.2, 0, 0) @ YZ)
    return b.build()


# Maps a prism built in XY (extruded along Z) to a polygon in the YZ plane extruded along X.
YZ = lib.Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def balustrade():
    b = MeshBuilder('balustrade')
    L = 2.0
    b.box((0, 0, 0.1), (L, 0.5, 0.2), TRIM, bevel=0.03)
    b.box((0, 0, 0.97), (L, 0.4, 0.16), TRIM, bevel=0.04)
    b.box((0, 0, 1.08), (L, 0.32, 0.06), GOLD, bevel=0.01)
    for i in range(4):
        x = -L / 2 + (i + 0.5) * L / 4
        b.frustum((x, 0, 0.2), (0.26, 0.26), (0.18, 0.18), 0.3, STONE, bevel=0.03)
        b.frustum((x, 0, 0.5), (0.18, 0.18), (0.3, 0.3), 0.21, STONE, bevel=0.03)
        b.frustum((x, 0, 0.71), (0.3, 0.3), (0.2, 0.2), 0.18, STONE, bevel=0.03)
    return b.build()


def baluster_post():
    b = MeshBuilder('baluster_post')
    b.box((0, 0, 0.55), (0.5, 0.5, 1.1), TRIM, bevel=0.05)
    b.box((0, 0, 1.15), (0.6, 0.6, 0.12), STONE, bevel=0.03)
    b.frustum((0, 0, 1.21), (0.4, 0.4), (0.1, 0.1), 0.3, GOLD, bevel=0.02)
    return b.build()


def brazier():
    b = MeshBuilder('brazier')
    prof = [(0.0, 0.0), (0.42, 0.0), (0.42, 0.06), (0.3, 0.12), (0.12, 0.2), (0.09, 0.75), (0.14, 0.82), (0.11, 0.9),
            (0.25, 0.95), (0.5, 1.05), (0.62, 1.22), (0.64, 1.3), (0.58, 1.3), (0.52, 1.2), (0.0, 1.14)]
    b.lathe(prof, 18, BRONZE)
    for k in range(6):  # feet / claws
        a = k * math.tau / 6
        xf = rot_z(a)
        b.box((0.36, 0, 0.05), (0.18, 0.12, 0.1), BRONZE, bevel=0.02, xf=xf)
        b.frustum((0.58, 0, 1.12), (0.08, 0.1), (0.04, 0.06), 0.28, BRONZE, bevel=0.01, xf=xf @ tr(0, 0, 0))
    b.lathe([(0.66, 1.18), (0.68, 1.22), (0.66, 1.26)], 18, GOLD)
    rr = lib.rng(4)
    for k in range(14):  # coals
        a = rr.uniform(0, math.tau)
        d = rr.uniform(0.0, 0.42)
        c = (math.cos(a) * d, math.sin(a) * d, 1.2 + rr.uniform(0, 0.06))
        pts = [(c[0] + rr.uniform(-0.1, 0.1), c[1] + rr.uniform(-0.1, 0.1), c[2] + rr.uniform(-0.05, 0.07)) for _ in range(7)]
        b.hull(pts, COAL)
    return b.build()


def lamp():
    b = MeshBuilder('lamp')
    # chain: 6 m of links from z = 0 down
    n = 30
    for i in range(n):
        z = -0.1 - i * 0.2
        xf = tr(0, 0, z) @ rot_z(0 if i % 2 == 0 else math.pi / 2)
        b.box((0.0, 0, 0), (0.12, 0.04, 0.24), IRON, bevel=0.012, xf=xf)
    z0 = -6.1
    # lantern: hexagonal bronze cage with a crystal
    b.lathe([(0.0, 0.0), (0.12, 0.0), (0.42, -0.25), (0.48, -0.32), (0.0, -0.32)], 6, BRONZE, xf=tr(0, 0, z0))
    for k in range(6):
        a = k * math.tau / 6
        xf = tr(0, 0, z0) @ rot_z(a)
        b.box((0.4, 0, -0.75), (0.06, 0.06, 0.85), BRONZE, bevel=0.01, xf=xf)
    b.lathe([(0.0, -1.15), (0.44, -1.15), (0.3, -1.35), (0.08, -1.45), (0.0, -1.7)], 6, BRONZE, xf=tr(0, 0, z0))
    pts = [(0, 0, z0 - 0.35), (0, 0, z0 - 1.12)] + [(math.cos(k * math.tau / 6) * 0.2, math.sin(k * math.tau / 6) * 0.2,
                                                       z0 - 0.75 + (0.08 if k % 2 else -0.08)) for k in range(6)]
    b.hull(pts, GLOW)
    return b.build()


def rib():
    b = MeshBuilder('rib')
    for s in (-1, 1):
        b.box((s * 1.0, 0, 1.2), (0.36, 0.5, 2.4), TRIM, bevel=0.04)
        b.box((s * 1.0, 0, 0.12), (0.46, 0.6, 0.24), STONE, bevel=0.03)
        b.prism([(0, 0), (0.42, 0), (0.0, 0.42)], -0.25, 0.25, TRIM, bevel=0.03,
                xf=tr(s * 0.82, 0, 2.2) @ rot_x(math.pi / 2) @ scale(-s, 1, 1))
    b.box((0, 0, 2.5), (2.3, 0.5, 0.24), TRIM, bevel=0.04)
    b.box((0, -0.26, 2.5), (0.3, 0.06, 0.18), GOLD, bevel=0.01)
    return b.build()


def doorway():
    b = MeshBuilder('doorway')
    for s in (-1, 1):
        b.box((s * 1.4, 0, 1.3), (0.6, 0.9, 2.6), TRIM, bevel=0.05)
        b.box((s * 1.6, -0.05, 1.3), (0.3, 0.9, 2.6), STONE, bevel=0.05)
        b.box((s * 1.45, 0, 0.15), (0.8, 1.0, 0.3), STONE, bevel=0.04)
    poly = [(-1.9, 2.55), (1.9, 2.55), (1.9, 3.0), (0.8, 3.55), (-0.8, 3.55), (-1.9, 3.0)]
    b.prism(poly, -0.48, 0.48, TRIM, bevel=0.05, xf=rot_x(math.pi / 2) @ tr(0, 0, 0))
    lozenge(b, 0.0, 3.05, 0.5, 0.42, 0.08, GOLD, face_y=-0.48)
    lozenge(b, 0.0, 3.05, 0.5, 0.42, 0.08, GOLD, face_y=-0.48, xf=rot_z(math.pi))
    return b.build()


def gate_wall():
    """The vault's south wall above the landing: 12 m wide, from the landing (z = 0) to the ceiling (z = 18), with
    the corridor's mouth (2.2 x 2.6 m) inside a great stepped portal. Front face at y = 0, facing -Y."""
    b = MeshBuilder('gate_wall')
    W, H, T = 12.0, 18.0, 1.4
    poly = [(-W / 2, 0), (-1.1, 0), (-1.1, 2.6), (1.1, 2.6), (1.1, 0), (W / 2, 0), (W / 2, H), (-W / 2, H)]
    b.prism(poly, 0.0, T, DARK, xf=tr(0, T, 0) @ rot_x(math.pi / 2))
    ashlar(b, -W / 2, W / 2, 0.0, 12.5, 0.0, holes=[(-3.4, -1.0, 3.4, 6.6)])
    ashlar(b, -W / 2, W / 2, 13.5, H, 0.0, row=1.4, length=(1.8, 3.2), depth=(0.03, 0.06))
    # The portal: three orders and a lintel crest.
    for k, (wo, ho, wi, hi, d, mat) in enumerate([(6.6, 6.4, 5.0, 5.2, 0.7, TRIM), (5.0, 5.2, 3.6, 4.1, 0.5, STONE),
                                                  (3.6, 4.1, 2.2, 2.6, 0.32, TRIM)]):
        if k < 2:
            ring = door_ring(wo, ho, wi, hi)
        else:
            ring = [(-wo / 2, 0), (-wi / 2, 0), (-wi / 2, hi), (wi / 2, hi), (wi / 2, 0), (wo / 2, 0), (wo / 2, ho - 0.7),
                    (0.8, ho), (-0.8, ho), (-wo / 2, ho - 0.7)]
        b.prism(ring, 0.0, d, mat, bevel=0.05, xf=tr(0, 0.02, 0) @ rot_x(math.pi / 2))
    b.prism(door_ring(5.0, 5.2, 4.75, 5.0), 0.0, 0.56, GOLD, xf=tr(0, 0.02, 0) @ rot_x(math.pi / 2))
    lozenge(b, 0.0, 4.75, 0.9, 0.8, 0.12, GOLD, face_y=-0.5)
    b.box((0, -0.45, 7.0), (7.4, 0.9, 0.6), TRIM, bevel=0.06)
    chevron_band(b, -3.3, 3.3, 7.3, 1.1, 0.15, TRIM, face_y=-0.3, step=1.1)
    b.box((0, -0.3, 13.0), (W, 0.6, 0.5), TRIM, bevel=0.05)
    b.box((0, -0.62, 13.0), (W, 0.06, 0.12), GOLD, bevel=0.01)
    return b.build()


def landing():
    """The balcony at the end of the corridor, overlooking the vault: 12 x 7 m, top at z = 0, back edge at y = 0,
    front edge at y = -7 (facing -Y), down to the vault's stone floor at z = -3.6."""
    b = MeshBuilder('landing')
    W, Dp, H = 12.0, 7.0, 3.6
    b.box((0, -Dp / 2, -H / 2 - 0.25), (W, Dp, H + 0.3), DARK)   # the core stops 10 cm under the deck
    # an oak deck: planks across the balcony in staggered lengths
    rr = lib.rng(12)
    pw = 0.34
    rows = int((Dp - 0.3) / pw)
    for j in range(rows):
        y = -Dp + 0.3 + (j + 0.5) * (Dp - 0.3) / rows
        x = -W / 2 + 0.3 - rr.uniform(0.0, 1.6)
        while x < W / 2 - 0.3:
            ln = rr.uniform(1.6, 3.4)
            x0, x1 = max(x, -W / 2 + 0.3), min(x + ln, W / 2 - 0.3)
            if x1 - x0 > 0.25:
                v = rr.uniform(0.82, 1.05)
                b.box(((x0 + x1) / 2, y, -0.06 + rr.uniform(-0.006, 0.0)), (x1 - x0 - 0.025, (Dp - 0.3) / rows - 0.025, 0.12),
                      'wood', bevel=0.012, color=(v, v * 0.96, v * 0.92))
            x += ln
    b.box((0, -Dp / 2 - 0.3, -0.07), (2.2, 2.2, 0.16), GOLD, bevel=0.02, xf=tr(0, -Dp / 2 - 0.3, 0) @ rot_z(math.pi / 4) @ tr(0, Dp / 2 + 0.3, 0))
    b.box((0, -Dp / 2 - 0.3, -0.06), (1.7, 1.7, 0.16), TRIM, bevel=0.02, xf=tr(0, -Dp / 2 - 0.3, 0) @ rot_z(math.pi / 4) @ tr(0, Dp / 2 + 0.3, 0))
    # kerb, frieze and faces (front and both sides) with a blind arcade
    for face, length, xf in (('front', W, tr(0, -Dp, 0)), ('left', Dp, tr(-W / 2, -Dp / 2, 0) @ rot_z(-math.pi / 2)),
                             ('right', Dp, tr(W / 2, -Dp / 2, 0) @ rot_z(math.pi / 2))):
        b.box((0, 0.15, -0.0), (length + 0.3, 0.3, 0.2), TRIM, bevel=0.04, xf=xf)
        b.box((0, -0.02, -0.16), (length + 0.3, 0.06, 0.08), GOLD, bevel=0.01, xf=xf)
        chevron_band(b, -length / 2 + 0.3, length / 2 - 0.3, -0.95, 0.6, 0.1, TRIM, face_y=0.0, xf=xf, step=0.8)
        b.box((0, 0.05, -1.1), (length, 0.25, 0.2), TRIM, bevel=0.03, xf=xf)
        ashlar(b, -length / 2, length / 2, -H, -1.2, 0.0, row=0.8, length=(1.0, 2.0), depth=(0.03, 0.08), bevel=0.04, xf=xf)
        n = max(2, int(length / 3.0))
        for i in range(n + 1):
            x = -length / 2 + i * length / n
            b.box((x, -0.18, -H / 2 - 0.7), (0.6, 0.4, H - 1.0), TRIM, bevel=0.05, xf=xf)
    return b.build()


def flag():
    b = MeshBuilder('flag')
    b.box((0, 0, -0.1), (1.0, 1.0, 0.2), STONE, bevel=0.04, segments=1)
    return b.build()


def rubble():
    b = MeshBuilder('rubble')
    rr = lib.rng(5)
    for k in range(6):
        s = (rr.uniform(0.6, 1.3), rr.uniform(0.5, 1.0), rr.uniform(0.4, 0.8))
        xf = tr(rr.uniform(-1.2, 1.2), rr.uniform(-1.0, 1.0), s[2] / 2 - 0.15) @ rot_z(rr.uniform(0, 3)) @ rot_x(rr.uniform(-0.3, 0.3))
        b.box((0, 0, 0), s, STONE, bevel=0.08, xf=xf, color=tint())
    return b.build()


def main():
    lib.reset_scene()
    pillar()
    plinth()
    arch_wall('arcade', span=5.6, wall_w=7.2, rise=3.4)
    arch_wall('arch_side', span=3.8, wall_w=5.6, rise=2.6)
    wall('wall_bay', niche=True)
    wall('wall_plain', niche=False)
    ceiling_tile()
    statue()
    great_door()
    causeway()
    causeway_end()
    stairs()
    balustrade()
    baluster_post()
    brazier()
    lamp()
    rib()
    doorway()
    gate_wall()
    landing()
    flag()
    rubble()
    lib.export_glb(os.path.join(lib.MODELS, 'arch.glb'))


if __name__ == '__main__':
    main()
