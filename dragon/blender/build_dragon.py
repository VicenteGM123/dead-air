"""The dragon -> game/assets/models/dragon.glb (+ dragon.json)

A big red-bronze dragon asleep on its mountain of gold, built from code:

  * the body is one lofted tube from the tail tip to the snout (elliptic rings along a smooth curve, with a head
    profile at the front: brow ridges, cheeks, a flat jaw and the mouth line); legs are lofted tubes too;
  * horns, cheek and dorsal spikes, claws and teeth are separate shapes merged in; the wings are folded leathery
    sheets draped along the flanks;
  * it lies ON the vault's gold: the ground function below copies the gold sea of scripts/world/gold_sea.gd (same
    mountain, same platform clamps, without the noise), and the level presses the gold into a nest under the
    body (dragon.json "nest") so they always touch;
  * a skeleton (spine, neck, head, tail, legs, wings) with smooth weights lets the game breathe, sway the tail and
    lift the head (scripts/dragon/dragon_model.gd);
  * UVs carry the scale layout for the shader (assets/shaders/dragon_scales.gdshader): UV = (metres along the
    body, metres around it), UV2 = (belly-plate mask, scale size).

Coordinates: Blender, Z up, the dragon's local origin = Level.DRAGON_POS (Godot world (0.5, -2.85, -46.5)),
Godot local = (x, z, -y).
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
import bpy  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ROOT_WORLD = (0.5, -2.85, -46.5)  # Godot world position of the model's origin (Level.DRAGON_POS)
BASE = -2.85                       # GoldSea.base_level
MOUNT = dict(cx=0.5, cz=-46.5, radius=11.5, height=5.6 * 0.95, xs=0.92)
STONE_TOP = -2.4
# Platform rects of Level._platform_rects(): (x, z, w, d, top) in Godot world metres.
PLATFORMS = [(-1.6, -37.5, 3.2, 20.0, STONE_TOP), (-3.0, -27.5, 6.0, 6.0, STONE_TOP), (-3.0, -37.5, 6.0, 6.0, STONE_TOP),
             (-6.25, -26.1, 12.5, 3.2, STONE_TOP), (-6.25, -36.1, 12.5, 3.2, STONE_TOP)]
for px, pz in ((-9, -16), (9, -16), (-9, -26), (9, -26), (-9, -36), (9, -36)):
    PLATFORMS.append((px - 4.0, pz - 4.0, 8.0, 8.0, STONE_TOP))
SINK = 0.28  # how deep the body rests in the coins


def to_world(lx, ly):
    return lx + ROOT_WORLD[0], -ly + ROOT_WORLD[2]


def ground(lx, ly):
    """Local z of the gold surface under (lx, ly) (the gold sea without its noise)."""
    wx, wz = to_world(lx, ly)
    h = BASE
    mx = (wx - MOUNT['cx']) * MOUNT['xs']
    mz = wz - MOUNT['cz']
    r = math.hypot(mx, mz) / MOUNT['radius']
    if r < 1.0:
        h += MOUNT['height'] * (1.0 - r * r) ** 1.7
    best, top = 1e9, 0.0
    for x, z, w, d, t in PLATFORMS:
        dx = max(x - wx, wx - (x + w))
        dz = max(z - wz, wz - (z + d))
        dist = math.hypot(max(dx, 0.0), max(dz, 0.0)) + min(max(dx, dz), 0.0)
        if dist < best:
            best, top = dist, t
    if best < 0.0:
        h = min(h, top - 0.6)
    else:
        h = min(h, top - 0.29 + best * 0.55)
    return h - ROOT_WORLD[1]


# --- the main curve: tail tip -> snout tip (x, y, lift, rx, rz) ------------------------------------------------
MAIN = [
    (3.0, -6.9, 0.0, 0.07, 0.06),
    (4.2, -6.0, 0.0, 0.18, 0.15),
    (5.5, -4.4, 0.0, 0.29, 0.25),
    (6.4, -2.2, 0.0, 0.41, 0.35),
    (6.5, 0.3, 0.0, 0.54, 0.46),
    (5.5, 2.4, 0.0, 0.69, 0.59),
    (3.7, 3.5, 0.0, 0.88, 0.76),
    (1.8, 3.2, 0.0, 1.16, 1.0),     # hips
    (0.0, 2.0, 0.0, 1.45, 1.26),
    (-1.5, 0.5, 0.0, 1.56, 1.36),   # chest
    (-2.6, -1.0, 0.0, 1.32, 1.18),  # shoulders
    (-3.2, -2.5, 0.05, 0.92, 0.88),  # neck base
    (-3.35, -3.8, 0.12, 0.78, 0.76),
    (-2.95, -5.0, 0.08, 0.68, 0.67),
    (-2.2, -5.9, 0.0, 0.6, 0.58),   # neck end
    (-1.55, -6.5, 0.0, 0.7, 0.6),   # skull
    (-1.15, -7.1, 0.0, 0.66, 0.56),  # eyes
    (-0.78, -7.75, 0.0, 0.47, 0.42),  # snout
    (-0.5, -8.3, 0.0, 0.35, 0.32),   # nose
    (-0.36, -8.58, 0.0, 0.17, 0.15),  # tip
]
# Arc-length landmarks (filled in by sample_main()).
LM = {}

LEGS = {
    # name: (points (x, y, height above ground), radii, parent bone)
    'fore_r': ([(-1.7, -1.3, 1.05), (-0.55, -2.9, 0.6), (-0.15, -4.6, 0.3), (-0.05, -5.35, 0.16)], [0.74, 0.52, 0.37, 0.32], 'spine2'),
    'fore_l': ([(-3.3, -0.4, 1.05), (-4.7, -1.9, 0.62), (-4.75, -3.9, 0.3), (-4.6, -4.7, 0.16)], [0.74, 0.52, 0.37, 0.32], 'spine2'),
    'hind_r': ([(2.1, 2.0, 1.15), (3.8, 0.2, 0.9), (3.25, -1.2, 0.42), (2.4, -1.9, 0.16)], [1.0, 0.7, 0.43, 0.35], 'spine0'),
    'hind_l': ([(0.7, 3.9, 1.1), (-0.7, 5.2, 0.85), (-1.7, 4.6, 0.38), (-2.5, 4.0, 0.16)], [1.0, 0.7, 0.43, 0.35], 'spine0'),
}

SCALES, HORN, MEMBRANE = 'dragon_scales', 'dragon_horn', 'dragon_membrane'


def catmull(points, t):
    n = len(points)
    i = min(int(t), n - 2)
    u = t - i
    p0 = points[max(i - 1, 0)]
    p1 = points[i]
    p2 = points[i + 1]
    p3 = points[min(i + 2, n - 1)]
    return [0.5 * ((2 * b) + (-a + c) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (-a + 3 * b - 3 * c + d) * u ** 3)
            for a, b, c, d in zip(p0, p1, p2, p3)]


def sample_main(step=0.1):
    """Dense samples of the main curve: list of dict(p, t, rx, rz, s) with p in local Blender coords."""
    fine = []
    for k in range((len(MAIN) - 1) * 40 + 1):
        t = k / 40.0
        x, y, lift, rx, rz = catmull(MAIN, t)
        z = ground(x, y) - SINK + rz + lift
        fine.append((Vector((x, y, z)), rx, rz, t))
    # Smooth the heights a little (the ground has creases at the platform clamps).
    for _ in range(6):
        for k in range(1, len(fine) - 1):
            p = fine[k][0]
            p.z = p.z * 0.5 + (fine[k - 1][0].z + fine[k + 1][0].z) * 0.25
    out, s = [], 0.0
    acc = 0.0
    prev = fine[0][0]
    out.append(dict(p=fine[0][0].copy(), rx=fine[0][1], rz=fine[0][2], t=fine[0][3], s=0.0))
    for p, rx, rz, t in fine[1:]:
        d = (p - prev).length
        s += d
        acc += d
        prev = p
        if acc >= step:
            acc = 0.0
            out.append(dict(p=p.copy(), rx=rx, rz=rz, t=t, s=s))
    for k, name in ((7, 'hips'), (9, 'chest'), (10, 'shoulders'), (11, 'neck0'), (14, 'neck_end'), (15, 'skull'),
                    (16, 'eyes'), (17, 'snout'), (19, 'tip')):
        LM[name] = min(out, key=lambda q: abs(q['t'] - k))['s']
    LM['length'] = out[-1]['s']
    return out


def frames(samples):
    """Tangent / side / up per sample (up kept as close to world up as possible)."""
    for k, q in enumerate(samples):
        a = samples[max(k - 1, 0)]['p']
        b = samples[min(k + 1, len(samples) - 1)]['p']
        tan = (b - a).normalized()
        up = Vector((0, 0, 1))
        up = (up - tan * up.dot(tan)).normalized()
        side = tan.cross(up).normalized()
        q['tan'], q['up'], q['side'] = tan, up, side


def head_profile(s, theta):
    """Radius multiplier of the head's cross-section at arc length s, angle theta (0 = top, +pi/2 = side)."""
    k = 1.0
    sk, ey, sn, tip = LM['skull'], LM['eyes'], LM['snout'], LM['tip']
    if s < LM['neck_end'] - 0.3:
        return 1.0
    c, sn_ = math.cos(theta), math.sin(theta)
    # Brow ridges: two lobes over the eyes.
    brow = math.exp(-((s - ey + 0.08) / 0.32) ** 2)
    k += 0.26 * brow * math.exp(-((abs(theta) - 0.62) / 0.28) ** 2)
    # Cheeks behind the eyes.
    cheek = math.exp(-((s - sk) / 0.45) ** 2)
    k += 0.14 * cheek * math.exp(-((abs(theta) - 1.75) / 0.45) ** 2)
    # A flatter top on the snout, a flat jaw underneath.
    snout = lib.smoothstep(ey - 0.2, sn, s)
    k -= 0.12 * snout * max(c, 0.0) ** 4
    if c < -0.35:
        k -= 0.1 * (-c - 0.35)
    # The mouth line: a crease along each side from the snout back to below the eyes.
    mouth = lib.smoothstep(sk - 0.1, ey, s) * (1.0 - lib.smoothstep(sn + 0.3, tip, s))
    k -= 0.075 * mouth * math.exp(-((abs(theta) - 1.95) / 0.07) ** 2)
    # Nostril bumps at the tip.
    nose = math.exp(-((s - (tip - 0.32)) / 0.12) ** 2)
    k += 0.1 * nose * math.exp(-((abs(theta) - 0.55) / 0.25) ** 2)
    return k


def ring_point(q, theta, s, rx, rz):
    """A point on the tube's ring at angle theta (0 = top of the back, increasing toward the dragon's right)."""
    c, sn = math.cos(theta), math.sin(theta)
    k = head_profile(s, theta)
    # A slight dorsal ridge and a flatter belly where it rests.
    ridge = 1.0 + 0.06 * max(c, 0.0) ** 8
    flat = 1.0 - 0.18 * max(-c, 0.0) ** 3
    return q['p'] + q['side'] * (sn * rx * k) + q['up'] * (c * rz * k * ridge * flat)


class Rig:
    """Bones as segments in local Blender coords; weights are assigned by arc length (body) or distance."""

    def __init__(self):
        self.bones = []  # dict(name, head, tail, parent)

    def add(self, name, head, tail, parent=None):
        self.bones.append(dict(name=name, head=Vector(head), tail=Vector(tail), parent=parent))

    def names(self):
        return [b['name'] for b in self.bones]


def body_bones(samples, rig):
    def at(s):
        return min(samples, key=lambda q: abs(q['s'] - s))['p']

    hips, shoulders, neck_end, tip = LM['hips'], LM['shoulders'], LM['neck_end'], LM['tip']
    rig.add('root', at(hips) - Vector((0, 0, 1.0)), at(hips))
    # spine: hips -> shoulders in 3
    sp = [hips + (shoulders - hips) * i / 3 for i in range(4)]
    for i in range(3):
        rig.add('spine%d' % i, at(sp[i]), at(sp[i + 1]), 'root' if i == 0 else 'spine%d' % (i - 1))
    nk = [shoulders + (neck_end - shoulders) * i / 4 for i in range(5)]
    for i in range(4):
        rig.add('neck%d' % i, at(nk[i]), at(nk[i + 1]), 'spine2' if i == 0 else 'neck%d' % (i - 1))
    rig.add('head', at(neck_end), at(tip), 'neck3')
    tl = [hips - hips * i / 10 for i in range(11)]  # hips -> tail tip (s = 0)
    for i in range(10):
        rig.add('tail%d' % i, at(tl[i]), at(tl[i + 1]), 'root' if i == 0 else 'tail%d' % (i - 1))
    return dict(spine=sp, neck=nk, tail=tl)


def body_segments():
    """(s0, s1, bone) along the main curve."""
    hips, shoulders, neck_end = LM['hips'], LM['shoulders'], LM['neck_end']
    segs = []
    tl = [hips - hips * i / 10 for i in range(11)]
    for i in range(10):
        segs.append((tl[i + 1], tl[i], 'tail%d' % i))
    sp = [hips + (shoulders - hips) * i / 3 for i in range(4)]
    for i in range(3):
        segs.append((sp[i], sp[i + 1], 'spine%d' % i))
    nk = [shoulders + (neck_end - shoulders) * i / 4 for i in range(5)]
    for i in range(4):
        segs.append((nk[i], nk[i + 1], 'neck%d' % i))
    segs.append((neck_end, LM['length'] + 1.0, 'head'))
    return segs


def body_weights(s, blend=0.4):
    """Bone weights for a ring of the main tube at arc length s: 1 inside a bone's span, cross-fading over
    `blend` metres around each joint."""
    w = {}
    for s0, s1, b in body_segments():
        d = max(s0 - s, s - s1, 0.0)
        v = 1.0 - d / blend
        if v > 0.0:
            w[b] = v
    tot = sum(w.values()) or 1.0
    return {k: v / tot for k, v in w.items()}


class Part:
    """Geometry accumulated per material with per-vertex skin weights, uv, uv2 and colour."""

    def __init__(self):
        self.verts = []
        self.faces = []  # (indices, material)
        self.weights = []
        self.uv = {}      # (face_index, corner) -> (u, v)
        self.uv2 = {}
        self.vuv = []     # per-vertex uv (used unless a face overrides)
        self.vuv2 = []
        self.col = []

    def vert(self, p, weights, uv=(0, 0), uv2=(0, 1), col=(1, 1, 1, 1)):
        self.verts.append(Vector(p))
        self.weights.append(weights)
        self.vuv.append(uv)
        self.vuv2.append(uv2)
        self.col.append(col)
        return len(self.verts) - 1

    def face(self, idx, mat, uv=None, out=None):
        """Add a polygon; with `out` (an outward direction) its winding is fixed so its normal points that way."""
        idx = list(idx)
        if out is not None:
            n = Vector()
            pts = [self.verts[i] for i in idx]
            for a, b in zip(pts, pts[1:] + pts[:1]):
                n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
            if n.dot(out) < 0.0:
                idx.reverse()
                if uv is not None:
                    uv = list(reversed(uv))
        self.faces.append((tuple(idx), mat))
        if uv is not None:
            self.uv[len(self.faces) - 1] = uv

    def centre(self, idx):
        return sum((self.verts[i] for i in idx), Vector()) / len(idx)


def loft_main(part, samples):
    seg = 40
    rings = []
    for q in samples:
        s = q['s']
        w = body_weights(s)
        size = max(0.05, min(q['rx'], q['rz'])) / 1.4  # scale size follows the local girth
        ring = []
        circ = 0.0
        prev = None
        pts = []
        for k in range(seg):
            theta = -math.pi + math.tau * k / seg  # seam (theta = +-pi) on the belly's centre line
            pts.append(ring_point(q, theta, s, q['rx'], q['rz']))
        for k in range(seg):
            circ += (pts[(k + 1) % seg] - pts[k]).length
        acc = 0.0
        for k in range(seg):
            theta = -math.pi + math.tau * k / seg
            belly = lib.smoothstep(0.62, 0.42, abs(abs(theta) - math.pi) / math.pi)
            if s > LM['neck_end'] - 0.1:
                belly *= 1.0 - lib.smoothstep(LM['neck_end'] - 0.1, LM['skull'], s)  # no plates on the head
            v = acc
            acc += (pts[(k + 1) % seg] - pts[k]).length
            top = max(0.0, math.cos(theta))
            col = (0.75 + 0.25 * (1 - top), 0.75 + 0.25 * (1 - top), 0.75 + 0.25 * (1 - top), 1.0)
            ring.append(part.vert(pts[k], w, uv=(s, v - circ * 0.5), uv2=(belly, size), col=col))
        rings.append((ring, circ))
    for r, ((a, ca), (b, cb)) in enumerate(zip(rings, rings[1:])):
        axis = samples[r]['p']
        for k in range(seg):
            k2 = (k + 1) % seg
            fi = (a[k], a[k2], b[k2], b[k])
            out = part.centre(fi) - axis
            if k2 == 0:  # the seam face: wrap v
                uv = []
                for idx, wrap in ((a[k], 0), (a[k2], ca), (b[k2], cb), (b[k], 0)):
                    u, v = part.vuv[idx]
                    uv.append((u, v + wrap))
                part.face(fi, SCALES, uv=uv, out=out)
            else:
                part.face(fi, SCALES, out=out)
    # caps
    for (ring, _), out in ((rings[0], -samples[0]['tan']), (rings[-1], samples[-1]['tan'])):
        c = sum((part.verts[i] for i in ring), Vector()) / len(ring)
        ci = part.vert(c, part.weights[ring[0]], uv=part.vuv[ring[0]], uv2=part.vuv2[ring[0]])
        for k in range(seg):
            part.face((ring[k], ring[(k + 1) % seg], ci), SCALES, out=out)
    return rings


def loft_leg(part, name, pts, radii):
    """Leg tube with a paw and four claws."""
    seg = 18
    ctrl = []
    for (x, y, h), r in zip(pts, radii):
        ctrl.append((x, y, ground(x, y) - SINK * 0.5 + h, r))
    samples = []
    n = (len(ctrl) - 1) * 12
    s = 0.0
    prev = None
    for k in range(n + 1):
        x, y, z, r = catmull(ctrl, k / 12.0)
        p = Vector((x, y, z))
        if prev is not None:
            s += (p - prev).length
        prev = p
        samples.append(dict(p=p, rx=r, rz=r * 0.92, s=s))
    total = s
    up = Vector((0, 0, 1))
    for k, q in enumerate(samples):
        a = samples[max(k - 1, 0)]['p']
        b = samples[min(k + 1, len(samples) - 1)]['p']
        tan = (b - a).normalized()
        up = (up - tan * up.dot(tan)).normalized()
        q['tan'], q['up'], q['side'] = tan, up, tan.cross(up).normalized()
    bone_names = [name + '_upper', name + '_lower', name + '_paw']
    bounds = [0.0, total * 0.45, total * 0.85, total + 1]
    rings = []
    for q in samples:
        s = q['s']
        w = {}
        for i, bn in enumerate(bone_names):
            d = max(bounds[i] - s, s - bounds[i + 1], 0.0)
            v = max(0.0, 1.0 - d / 0.25)
            if v > 0:
                w[bn] = v
        tot = sum(w.values())
        w = {k: v / tot for k, v in w.items()}
        ring = []
        circ = math.tau * q['rx']
        for k in range(seg):
            theta = math.tau * k / seg
            p = q['p'] + q['side'] * (math.sin(theta) * q['rx']) + q['up'] * (math.cos(theta) * q['rz'])
            ring.append(part.vert(p, w, uv=(s + 40.0, circ * k / seg), uv2=(0.0, q['rx'] / 1.6)))
        rings.append((ring, circ))
    for r, ((a, ca), (b, cb)) in enumerate(zip(rings, rings[1:])):
        axis = samples[r]['p']
        for k in range(seg):
            k2 = (k + 1) % seg
            fi = (a[k], a[k2], b[k2], b[k])
            out = part.centre(fi) - axis
            if k2 == 0:
                uv = [(part.vuv[a[k]][0], part.vuv[a[k]][1]), (part.vuv[a[k2]][0], part.vuv[a[k2]][1] + ca),
                      (part.vuv[b[k2]][0], part.vuv[b[k2]][1] + cb), (part.vuv[b[k]][0], part.vuv[b[k]][1])]
                part.face(fi, SCALES, uv=uv, out=out)
            else:
                part.face(fi, SCALES, out=out)
    # paw: a flattened blob at the end, claws forward
    end = samples[-1]
    fw = Vector((end['tan'].x, end['tan'].y, 0)).normalized()
    side = fw.cross(Vector((0, 0, 1))).normalized()
    pc = end['p'] + fw * 0.15
    pc.z = ground(pc.x, pc.y) - SINK * 0.4 + 0.16
    paw_w = {bone_names[2]: 1.0}
    blob(part, pc, fw, side, (0.52, 0.44, 0.23), paw_w, SCALES, uv0=(total + 40.5, 0.0))
    cap = samples[-1]['p']
    for i in range(4):
        off = (i - 1.5) * 0.21
        base = pc + fw * (0.38 - abs(off) * 0.25) + side * off
        base.z = pc.z - 0.02
        claw(part, base, fw + Vector((0, 0, -0.35)) + side * off * 0.4, 0.095, 0.44, paw_w)
    return dict(start=samples[0]['p'], knee=samples[len(samples) // 2]['p'], end=cap, bones=bone_names, total=total,
                samples=samples, paw=pc.copy(), paw_fw=fw.copy(), paw_side=side.copy(), paw_top=pc.z + 0.23)


def blob(part, c, fw, side, radii, w, mat, uv0=(0, 0)):
    up = side.cross(fw).normalized()
    rings = []
    seg, nr = 14, 7
    for i in range(nr + 1):
        a = -math.pi / 2 + math.pi * i / nr
        ring = []
        for k in range(seg):
            t = math.tau * k / seg
            p = c + fw * (math.sin(a) * radii[0]) + side * (math.cos(a) * math.cos(t) * radii[1]) + up * (math.cos(a) * math.sin(t) * radii[2])
            ring.append(part.vert(p, w, uv=(uv0[0] + a * 0.3, t * 0.3), uv2=(0.0, 0.18)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(seg):
            k2 = (k + 1) % seg
            fi = (a[k], b[k], b[k2], a[k2])
            part.face(fi, mat, out=part.centre(fi) - c)


def horn(part, base, direction, curl, r0, length, w, segs=10, ring=8, flat=1.0):
    """A curved cone: from `base` along `direction`, bending toward `curl` (a vector), radius r0 -> 0."""
    d = Vector(direction).normalized()
    pts = []
    p = Vector(base)
    for i in range(segs + 1):
        pts.append(p.copy())
        d = (d + Vector(curl) * (1.0 / segs)).normalized()
        p = p + d * (length / segs)
    t0 = (pts[1] - pts[0]).normalized()
    up = Vector((0, 0, 1)) if abs(t0.z) < 0.9 else Vector((1, 0, 0))
    rings = []
    for i, c in enumerate(pts):
        t = i / segs
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, segs)]
        tan = (b - a).normalized()
        up = (up - tan * up.dot(tan)).normalized()
        side = tan.cross(up)
        r = r0 * (1.0 - t) ** 0.9 + 0.004
        rr = []
        for k in range(ring):
            th = math.tau * k / ring
            rr.append(part.vert(c + side * math.cos(th) * r + up * math.sin(th) * r * flat, w, uv=(t, th / math.tau), uv2=(0.0, 1.0)))
        rings.append(rr)
    for i, (a, b) in enumerate(zip(rings, rings[1:])):
        for k in range(ring):
            k2 = (k + 1) % ring
            fi = (a[k], a[k2], b[k2], b[k])
            part.face(fi, HORN, out=part.centre(fi) - pts[i])
    ci = part.vert(pts[0], w, uv=(0, 0))
    for k in range(ring):
        part.face((rings[0][(k + 1) % ring], rings[0][k], ci), HORN, out=-t0)


def claw(part, base, direction, r0, length, w):
    horn(part, base, direction, Vector((0, 0, -1.4)), r0, length, w, segs=6, ring=6, flat=0.8)


def wing(part, samples, sign, rig):
    """A folded wing draped along one flank: the arm along the top, the membrane hanging in pleats."""
    s0, s1 = LM['shoulders'] + 0.3, LM['hips'] - 0.6  # along the body (s decreases toward the tail)
    nu, nv = 26, 9
    grid = []
    arm_pts = []
    for i in range(nu + 1):
        u = i / nu
        s = s0 + (s1 - s0) * u
        q = min(samples, key=lambda qq: abs(qq['s'] - s))
        row = []
        for j in range(nv + 1):
            v = j / nv
            # From over the back (theta ~ 25 deg) down the flank (theta ~ 105 deg); pleats between the fingers.
            th = sign * math.radians(22 + 88 * v)
            pleat = 0.12 * math.sin(u * math.pi * 4.0) * v
            hump = 0.35 * math.sin(math.pi * min(1.0, u * 1.6)) * (1.0 - v) ** 2
            out = 1.12 + pleat + hump * 0.4
            p = q['p'] + q['side'] * (math.sin(th) * q['rx'] * out) + q['up'] * (math.cos(th) * q['rz'] * out + hump)
            # scalloped lower edge: fingers reach lower than the membrane between them
            if j == nv:
                p += q['up'] * (0.22 * abs(math.sin(u * math.pi * 4.0)) - 0.1)
            bone = 'wing_' + ('r' if sign > 0 else 'l')
            wts = {bone: 0.65, nearest_body_bone(q['s']): 0.35}
            inward = (q['p'] - p).normalized() * 0.03
            # the membrane has two sides (separate vertices, 3 cm apart)
            row.append((part.vert(p, wts, uv=(u * 6.0, v * 2.5), uv2=(0.0, 1.0)),
                        part.vert(p + inward, wts, uv=(u * 6.0, v * 2.5), uv2=(0.0, 1.0))))
            if j == 0:
                arm_pts.append(p)
        grid.append(row)
    for i, (a, b) in enumerate(zip(grid, grid[1:])):
        s_row = s0 + (s1 - s0) * i / nu
        axis = min(samples, key=lambda qq: abs(qq['s'] - s_row))['p']
        for j in range(nv):
            fo = (a[j][0], b[j][0], b[j + 1][0], a[j + 1][0])
            fb = (a[j][1], b[j][1], b[j + 1][1], a[j + 1][1])
            out = part.centre(fo) - axis
            part.face(fo, MEMBRANE, out=out)
            part.face(fb, MEMBRANE, out=-out)
        if i == 0 or i == nu - 1:
            pass
    # The wing's arm (bony ridge along the top) and the wrist claw sticking up near the shoulder.
    bone = 'wing_' + ('r' if sign > 0 else 'l')
    w = {bone: 1.0}
    for a, b in zip(arm_pts[::2], arm_pts[2::2]):
        horn(part, a, b - a, Vector((0, 0, 0)), 0.13, (b - a).length * 1.05, w, segs=2, ring=8)
    wrist = arm_pts[int(nu * 0.62)]
    horn(part, wrist, Vector((0, 0, 1)) + (arm_pts[0] - wrist).normalized() * 0.6, Vector((0, 0, -0.5)), 0.1, 0.55, w, segs=6, ring=6)
    q0 = min(samples, key=lambda qq: abs(qq['s'] - s0))
    rig.add(bone, q0['p'] + q0['up'] * q0['rz'] * 0.9, arm_pts[int(nu * 0.62)], 'spine2')
    # finger ridges running down the membrane
    for fu in (0.22, 0.47, 0.72, 0.95):
        i = int(fu * nu)
        col = [grid[i][j][0] for j in range(nv + 1)]
        for a, b in zip(col, col[1:]):
            pa, pb = part.verts[a], part.verts[b]
            horn(part, pa, pb - pa, Vector((0, 0, 0)), 0.05, (pb - pa).length, w, segs=1, ring=5)


def nearest_body_bone(s):
    w = body_weights(s)
    return max(w, key=w.get)


def spikes(part, samples):
    """Dorsal spikes along the back, from the neck to the tail tip, leaning toward the tail."""
    s = LM['neck_end'] - 0.6
    while s > 0.4:
        q = min(samples, key=lambda qq: abs(qq['s'] - s))
        g = max(q['rx'], q['rz'])
        h = 0.22 + 0.45 * min(1.0, g / 1.4)
        if LM['hips'] < s < LM['shoulders']:
            h *= 1.25
        base = q['p'] + q['up'] * (q['rz'] * 1.02)
        back = -q['tan']
        horn(part, base, q['up'] + back * 0.55, back * 0.8, 0.05 + 0.13 * min(1.0, g / 1.3), h, {nearest_body_bone(s): 1.0},
             segs=5, ring=6, flat=1.0)
        s -= 0.32 + 0.22 * min(1.0, g / 1.3)


def head_details(part, samples, data):
    """Horns, brow and cheek spikes, teeth; eye and nostril positions for the game."""
    def frame_at(s):
        q = min(samples, key=lambda qq: abs(qq['s'] - s))
        return q

    w = {'head': 1.0}
    sk, ey, sn, tip = LM['skull'], LM['eyes'], LM['snout'], LM['tip']
    q = frame_at(sk)
    fw, side, up = q['tan'], q['side'], q['up']
    for sign in (-1, 1):
        # main horns: from the back of the skull, sweeping back and out, then up at the tips
        base = q['p'] + up * (q['rz'] * 0.55) + side * (sign * q['rx'] * 0.55) - fw * 0.2
        horn(part, base, -fw * 1.0 + up * 0.55 + side * sign * 0.25, up * 0.9 + side * sign * 0.2, 0.2, 2.0, w, segs=12, ring=10)
        base2 = q['p'] + up * (q['rz'] * 0.1) + side * (sign * q['rx'] * 0.85) - fw * 0.1
        horn(part, base2, -fw * 1.0 + side * sign * 0.5, -up * 0.3 + side * sign * 0.3, 0.12, 1.1, w, segs=8, ring=8)
        # cheek / jaw spikes, a fan behind the jaw
        for i in range(5):
            qq = frame_at(sk - 0.15 - i * 0.12)
            b = qq['p'] - qq['up'] * (qq['rz'] * (0.35 - i * 0.06)) + qq['side'] * (sign * qq['rx'] * 0.92)
            horn(part, b, -qq['tan'] + qq['side'] * sign * 0.7 - qq['up'] * 0.25, -qq['up'] * 0.3, 0.06, 0.38 + 0.06 * i,
                 w, segs=4, ring=6)
        # brow spikes over the eyes
        qe = frame_at(ey)
        for i in range(3):
            b = qe['p'] + qe['up'] * (qe['rz'] * 1.12) + qe['side'] * (sign * qe['rx'] * (0.55 + 0.1 * i)) - qe['tan'] * (0.1 + 0.18 * i)
            horn(part, b, -qe['tan'] + qe['up'] * 0.6 + qe['side'] * sign * 0.3, -qe['tan'] * 0.4, 0.045, 0.24 - 0.04 * i,
                 w, segs=4, ring=6)
        # eye: in the socket under the brow (the game puts the eyeball and its lid there)
        e = qe['p'] + qe['up'] * (qe['rz'] * 0.38) + qe['side'] * (sign * qe['rx'] * 0.86) + qe['tan'] * 0.05
        data['eyes'].append(e)
        data['eye_out'].append(qe['side'] * sign * 0.8 + qe['up'] * 0.35 + qe['tan'] * 0.2)
        # nostrils
        qn = frame_at(tip - 0.32)
        data['nostrils'].append(qn['p'] + qn['up'] * (qn['rz'] * 0.65) + qn['side'] * (sign * qn['rx'] * 0.5) + qn['tan'] * 0.05)
        # teeth: upper fangs along the mouth line, pointing down over the lower jaw
        s = sk + 0.1
        i = 0
        while s < tip - 0.05:
            qt = frame_at(s)
            th = math.radians(116)
            k = head_profile(s, sign * th)
            b = qt['p'] + qt['side'] * (math.sin(th) * sign * qt['rx'] * k * 0.98) + qt['up'] * (math.cos(th) * qt['rz'] * k)
            ln = 0.07 + (0.09 if i % 3 == 1 else 0.0) + 0.03 * math.sin(i * 1.7)
            horn(part, b, -qt['up'] + qt['side'] * sign * 0.15, -qt['tan'] * 0.4, 0.028 + ln * 0.15, ln, w, segs=3, ring=5)
            s += 0.13
            i += 1
    # a small nose horn
    qn = frame_at(tip - 0.42)
    horn(part, qn['p'] + qn['up'] * (qn['rz'] * 0.8), qn['up'] + qn['tan'] * 0.4, -qn['tan'] * 0.3, 0.07, 0.26, w, segs=4, ring=6)


def to_godot(v):
    return [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]


def main():
    lib.reset_scene()
    samples = sample_main()
    frames(samples)
    print('dragon length %.1f m, landmarks %s' % (LM['length'], {k: round(v, 2) for k, v in LM.items()}))
    rig = Rig()
    body_bones(samples, rig)
    part = Part()
    data = dict(eyes=[], eye_out=[], nostrils=[])
    loft_main(part, samples)
    legs = {}
    for name, (pts, radii, parent) in LEGS.items():
        lg = loft_leg(part, name, pts, radii)
        legs[name] = lg
        n = lg['samples']
        third = len(n) // 3
        rig.add(name + '_upper', n[0]['p'], n[int(len(n) * 0.45)]['p'], parent)
        rig.add(name + '_lower', n[int(len(n) * 0.45)]['p'], n[int(len(n) * 0.85)]['p'], name + '_upper')
        rig.add(name + '_paw', n[int(len(n) * 0.85)]['p'], n[-1]['p'] + (n[-1]['p'] - n[-2]['p']).normalized() * 0.4, name + '_lower')
    for sign in (-1, 1):
        wing(part, samples, sign, rig)
    spikes(part, samples)
    head_details(part, samples, data)

    # --- mesh ---
    me = bpy.data.meshes.new('dragon')
    me.from_pydata([tuple(v) for v in part.verts], [], [f for f, _ in part.faces])
    me.validate()
    assert len(me.polygons) == len(part.faces), 'invalid faces: %d -> %d' % (len(part.faces), len(me.polygons))
    mats = [SCALES, HORN, MEMBRANE]
    for m in mats:
        me.materials.append(lib.material(m))
    for i, (_, m) in enumerate(part.faces):
        me.polygons[i].material_index = mats.index(m)
        me.polygons[i].use_smooth = True
    me.uv_layers.new(name='UVMap')
    me.uv_layers.new(name='UV2')
    me.color_attributes.new(name='Col', type='BYTE_COLOR', domain='CORNER')
    # (fetch the layers only after creating all of them: adding a layer invalidates earlier handles)
    n = len(me.loops)
    lv = [0] * n
    me.loops.foreach_get('vertex_index', lv)
    uv_a = [0.0] * (2 * n)
    uv_b = [0.0] * (2 * n)
    cols = [0.0] * (4 * n)
    for pi, poly in enumerate(me.polygons):
        over = part.uv.get(pi)
        for c, li in enumerate(poly.loop_indices):
            vi = lv[li]
            u, v = over[c] if over else part.vuv[vi]
            uv_a[2 * li], uv_a[2 * li + 1] = u, v
            uv_b[2 * li], uv_b[2 * li + 1] = part.vuv2[vi]
            cols[4 * li:4 * li + 4] = part.col[vi]
    me.uv_layers['UVMap'].data.foreach_set('uv', uv_a)
    me.uv_layers['UV2'].data.foreach_set('uv', uv_b)
    me.color_attributes['Col'].data.foreach_set('color', cols)
    me.update()
    ob = bpy.data.objects.new('dragon_body', me)
    bpy.context.scene.collection.objects.link(ob)

    # --- armature ---
    arm = bpy.data.armatures.new('dragon_rig')
    rig_ob = bpy.data.objects.new('dragon_rig', arm)
    bpy.context.scene.collection.objects.link(rig_ob)
    bpy.context.view_layer.objects.active = rig_ob
    rig_ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    ebs = {}
    for b in rig.bones:
        eb = arm.edit_bones.new(b['name'])
        eb.head = b['head']
        eb.tail = b['tail'] if (b['tail'] - b['head']).length > 0.05 else b['head'] + Vector((0, 0, 0.2))
        eb.align_roll(Vector((0, 0, 1)))
        ebs[b['name']] = eb
    for b in rig.bones:
        if b['parent']:
            ebs[b['name']].parent = ebs[b['parent']]
    bpy.ops.object.mode_set(mode='OBJECT')
    for name in rig.names():
        ob.vertex_groups.new(name=name)
    for vi, w in enumerate(part.weights):
        for bn, val in w.items():
            if val > 0.001:
                ob.vertex_groups[bn].add([vi], val, 'REPLACE')
    mod = ob.modifiers.new('Armature', 'ARMATURE')
    mod.object = rig_ob
    ob.parent = rig_ob
    print('dragon: %d verts, %d faces, %d bones' % (len(me.vertices), len(me.polygons), len(rig.bones)))
    lib.export_glb(os.path.join(lib.MODELS, 'dragon.glb'), export_skins=True, export_apply=False)

    # --- game data ---
    def ss(s):
        return min(samples, key=lambda q: abs(q['s'] - s))

    head = ss(LM['eyes'])
    spheres = []
    s = 0.3
    while s < LM['length']:
        q = ss(s)
        spheres.append(to_godot(q['p']) + [round(min(q['rx'], q['rz']) * 0.95, 3)])
        s += max(0.25, min(q['rx'], q['rz']) * 0.8)
    for lg in legs.values():
        for q in lg['samples'][::4]:
            spheres.append(to_godot(q['p']) + [round(q['rx'] * 0.9, 3)])
    nest = []
    for q in samples[::2]:
        nest.append([round(q['p'].x + ROOT_WORLD[0], 3), round(-q['p'].y + ROOT_WORLD[2], 3),
                     round(q['p'].z + ROOT_WORLD[1] - q['rz'], 3), round(q['rx'], 3)])
    for lg in legs.values():
        for q in lg['samples'][-6::2]:
            nest.append([round(q['p'].x + ROOT_WORLD[0], 3), round(-q['p'].y + ROOT_WORLD[2], 3),
                         round(q['p'].z + ROOT_WORLD[1] - q['rz'], 3), round(q['rx'], 3)])
    # Where the key rests: along the paw, the spot whose surface under a 0.24 m disc is lowest; the rest's top is the
    # highest vertex under that disc.
    paw, pfw = legs['fore_r']['paw'], legs['fore_r']['paw_fw']
    best = None
    for k in range(9):
        c = paw + pfw * (-0.15 + 0.05 * k)
        top = max((v.z for v in part.verts if math.hypot(v.x - c.x, v.y - c.y) < 0.24), default=c.z)
        if best is None or top < best[0]:
            best = (top, c)
    key_spot = Vector((best[1].x, best[1].y, best[0] + 0.01))
    print('key rest at %s (paw centre %s)' % (tuple(round(x, 2) for x in key_spot), tuple(round(x, 2) for x in paw)))
    tipq = ss(LM['tip'])
    paw = legs['fore_r']['samples'][-1]['p']
    out = dict(
        root=list(ROOT_WORLD), sink=SINK,
        head=to_godot(head['p']), chest=to_godot(ss(LM['chest'])['p']),
        snout=to_godot(tipq['p']), snout_dir=to_godot(tipq['tan']),
        eyes=[to_godot(e) for e in data['eyes']], eye_out=[to_godot(e) for e in data['eye_out']],
        nostrils=[to_godot(n) for n in data['nostrils']],
        spheres=spheres, nest=nest,
        bait=[dict(id='crown', position=to_godot(tipq['p'] + tipq['tan'] * 1.2 + tipq['side'] * 0.5)),
              dict(id='goblet', position=to_godot(paw + Vector((0.9, -0.6, 0)))),
              dict(id='gem', position=to_godot(tipq['p'] + tipq['tan'] * 0.9 - tipq['side'] * 1.1))],
        # The dragon's key lies across the top of its right forepaw (the game adds a flat rest there), at the height
        # of the highest scale under it so it sits on the paw, not in it.
        key_rest=dict(position=to_godot(key_spot), forward=to_godot(legs['fore_r']['paw_fw']), size=[0.44, 0.04, 0.5]),
        bones=rig.names(),
        tail_bones=['tail%d' % i for i in range(10)],
        neck_bones=['neck%d' % i for i in range(4)],
        spine_bones=['spine%d' % i for i in range(3)],
    )
    path = os.path.join(lib.MODELS, 'dragon.json')
    with open(path, 'w') as f:
        json.dump(out, f, indent=1)
    print('wrote', path)


if __name__ == '__main__':
    main()
