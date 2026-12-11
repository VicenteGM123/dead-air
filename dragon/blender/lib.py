"""Don't Wake the Dragon: geometry helpers for the Blender build scripts.

Run the build scripts with a Python that has the `bpy` module (Blender as a module, 4.2+/5.x):

    python dragon/blender/build_all.py            # every kit
    python dragon/blender/build_arch.py           # one kit

Everything is generated from code (no .blend files): MeshBuilder accumulates bmesh geometry with per-part bevels
and named material slots; the Godot side (scripts/world/mat_lib.gd) replaces each slot by name with the game's
shaders, so the GLBs carry no textures. Axes: Blender is Z-up; the glTF exporter converts to Godot's Y-up
(Blender (x, y, z) -> Godot (x, z, -y)). Build helpers take Blender coordinates.
"""
from __future__ import annotations

import math
import os
import random

import bpy  # noqa: I001 (bpy first: it makes bmesh / mathutils importable)
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.abspath(os.path.join(HERE, '..', 'game'))
MODELS = os.path.join(GAME, 'assets', 'models')

GLTF_SETTINGS = dict(
    export_format='GLB', export_yup=True, export_apply=True, export_texcoords=True, export_normals=True,
    export_tangents=False, export_materials='EXPORT', export_image_format='NONE', export_cameras=False,
    export_lights=False, export_animations=False, export_skins=False, export_morph=False, use_selection=False,
    use_visible=False, use_renderable=False, export_vertex_color='ACTIVE', export_all_vertex_colors=True,
    export_extras=False, check_existing=False,
)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    try:
        import addon_utils
        addon_utils.enable('io_scene_gltf2', default_set=True, persistent=False)
    except Exception:
        pass
    return bpy.context.scene


def export_glb(path, **overrides):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    kw = dict(GLTF_SETTINGS)
    kw.update(overrides)
    props = {p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties}
    kw = {k: v for k, v in kw.items() if k in props}
    bpy.ops.export_scene.gltf(filepath=path, **kw)
    print('exported', os.path.relpath(path, GAME), '%.0f KB' % (os.path.getsize(path) / 1024))
    return path


def material(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    return m


def V(*a):
    if len(a) == 1:
        return Vector(a[0])
    return Vector(a)


class MeshBuilder:
    """Accumulates geometry in one bmesh. Every add_* call takes a material name and returns the new faces."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []
        self.col = self.bm.loops.layers.color.new('Col')
        self.color = (1.0, 1.0, 1.0, 1.0)

    # --- materials / colours ------------------------------------------------------------------------------
    def mat(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def _finish_faces(self, faces, mat, color=None):
        mi = self.mat(mat)
        c = color if color is not None else self.color
        if len(c) == 3:
            c = (c[0], c[1], c[2], 1.0)
        for f in faces:
            f.material_index = mi
            for lp in f.loops:
                lp[self.col] = c
        return faces

    # --- primitives ---------------------------------------------------------------------------------------
    def box(self, center, size, mat, bevel=0.0, segments=1, xf=None, color=None):
        """Axis-aligned box (then transformed by xf, a Matrix) with bevelled edges."""
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = res['verts']
        m = Matrix.Translation(V(center)) @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        if xf is not None:
            m = xf @ m
        bmesh.ops.transform(self.bm, matrix=m, verts=verts)
        faces = list({f for v in verts for f in v.link_faces})
        if bevel > 0.0:
            faces = self._bevel(verts, bevel, segments)
        return self._finish_faces(faces, mat, color)

    def _bevel(self, verts, width, segments):
        edges = list({e for v in verts for e in v.link_edges})
        res = bmesh.ops.bevel(self.bm, geom=edges + list(verts), offset=width, offset_type='OFFSET',
                              segments=segments, profile=0.5, affect='EDGES', clamp_overlap=True)
        faces = set(res.get('faces', []))
        for v in verts:
            if v.is_valid:
                faces.update(v.link_faces)
        for e in edges:
            if e.is_valid:
                faces.update(e.link_faces)
        # Collect the whole connected island (bevel creates new verts/faces).
        seed = next(iter(faces))
        island, stack = set(), [seed]
        while stack:
            f = stack.pop()
            if f in island:
                continue
            island.add(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in island:
                        stack.append(g)
        return list(island)

    def prism(self, poly, z0, z1, mat, bevel=0.0, segments=1, xf=None, color=None):
        """Extrude a convex-or-concave polygon (list of (x, y), counter-clockwise) from z0 to z1."""
        bot = [self.bm.verts.new((p[0], p[1], z0)) for p in poly]
        top = [self.bm.verts.new((p[0], p[1], z1)) for p in poly]
        faces = [self.bm.faces.new(list(reversed(bot))), self.bm.faces.new(top)]
        n = len(poly)
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new((bot[i], bot[j], top[j], top[i])))
        verts = bot + top
        if xf is not None:
            bmesh.ops.transform(self.bm, matrix=xf, verts=verts)
        if bevel > 0.0:
            faces = self._bevel(verts, bevel, segments)
        return self._finish_faces(faces, mat, color)

    def frustum(self, center, size_bottom, size_top, height, mat, bevel=0.0, segments=1, xf=None, color=None):
        """Box tapering from size_bottom (x, y) at center.z to size_top at center.z + height."""
        cx, cy, cz = center
        bx, by = size_bottom[0] * 0.5, size_bottom[1] * 0.5
        tx, ty = size_top[0] * 0.5, size_top[1] * 0.5
        b = [self.bm.verts.new((cx + x, cy + y, cz)) for x, y in ((-bx, -by), (bx, -by), (bx, by), (-bx, by))]
        t = [self.bm.verts.new((cx + x, cy + y, cz + height)) for x, y in ((-tx, -ty), (tx, -ty), (tx, ty), (-tx, ty))]
        faces = [self.bm.faces.new(list(reversed(b))), self.bm.faces.new(t)]
        for i in range(4):
            j = (i + 1) % 4
            faces.append(self.bm.faces.new((b[i], b[j], t[j], t[i])))
        verts = b + t
        if xf is not None:
            bmesh.ops.transform(self.bm, matrix=xf, verts=verts)
        if bevel > 0.0:
            faces = self._bevel(verts, bevel, segments)
        return self._finish_faces(faces, mat, color)

    def lathe(self, profile, segments, mat, xf=None, color=None, angle0=0.0, cap=True):
        """Surface of revolution around +Z. profile: list of (radius, z) from the bottom centre outward and up."""
        rings = []
        for r, z in profile:
            if r < 1e-6:
                rings.append([self.bm.verts.new((0.0, 0.0, z))])
            else:
                rings.append([self.bm.verts.new((math.cos(angle0 + math.tau * s / segments) * r,
                                                 math.sin(angle0 + math.tau * s / segments) * r, z))
                              for s in range(segments)])
        faces = []
        for a, b in zip(rings, rings[1:]):
            if len(a) == 1 and len(b) == 1:
                continue
            for s in range(segments):
                t = (s + 1) % segments
                if len(a) == 1:
                    faces.append(self.bm.faces.new((a[0], b[s], b[t])))
                elif len(b) == 1:
                    faces.append(self.bm.faces.new((a[s], b[0], a[t])))
                else:
                    faces.append(self.bm.faces.new((a[s], a[t], b[t], b[s])))
        verts = [v for r in rings for v in r]
        if xf is not None:
            bmesh.ops.transform(self.bm, matrix=xf, verts=verts)
        return self._finish_faces(faces, mat, color)

    def cylinder(self, p0, p1, r0, r1, segments, mat, color=None, cap=True):
        """Cylinder/cone from p0 to p1 (radii r0, r1)."""
        p0, p1 = V(p0), V(p1)
        d = p1 - p0
        length = d.length
        prof = [(0.0, 0.0), (r0, 0.0), (r1, length), (0.0, length)] if cap else [(r0, 0.0), (r1, length)]
        if r1 < 1e-6:
            prof = [(0.0, 0.0), (r0, 0.0), (0.0, length)]
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        xf = Matrix.Translation(p0) @ q.to_matrix().to_4x4()
        return self.lathe(prof, segments, mat, xf=xf, color=color)

    def sphere(self, center, radii, mat, segs=16, rings=8, color=None):
        prof = []
        for i in range(rings + 1):
            a = -math.pi / 2 + math.pi * i / rings
            prof.append((math.cos(a), math.sin(a)))
        prof[0] = (0.0, -1.0)
        prof[-1] = (0.0, 1.0)
        xf = Matrix.Translation(V(center)) @ Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
        return self.lathe(prof, segs, mat, xf=xf, color=color)

    def quad(self, points, mat, color=None):
        """One face from 3 or 4 points (counter-clockwise seen from the front)."""
        verts = [self.bm.verts.new(p) for p in points]
        return self._finish_faces([self.bm.faces.new(verts)], mat, color)

    def hull(self, points, mat, color=None):
        verts = [self.bm.verts.new(p) for p in points]
        res = bmesh.ops.convex_hull(self.bm, input=verts)
        faces = [g for g in res['geom'] if isinstance(g, bmesh.types.BMFace)]
        for g in res.get('geom_interior', []) + res.get('geom_unused', []):
            if isinstance(g, bmesh.types.BMVert) and g.is_valid and not g.link_faces:
                self.bm.verts.remove(g)
        return self._finish_faces(faces, mat, color)

    def merge(self, other, xf=None):
        """Append another builder's geometry (materials by name)."""
        remap = [self.mat(n) for n in other.mats]
        tmp = bpy.data.meshes.new('_tmp')
        other.bm.to_mesh(tmp)
        if xf is not None:
            tmp.transform(xf)
        n0 = len(self.bm.faces)
        self.bm.from_mesh(tmp)
        self.bm.faces.ensure_lookup_table()
        for f in list(self.bm.faces)[n0:]:
            f.material_index = remap[f.material_index] if f.material_index < len(remap) else 0
        bpy.data.meshes.remove(tmp)

    def transform(self, xf, faces=None):
        verts = self.bm.verts if faces is None else list({v for f in faces for v in f.verts})
        bmesh.ops.transform(self.bm, matrix=xf, verts=list(verts))

    # --- output -------------------------------------------------------------------------------------------
    def build(self, smooth_angle=35.0, merge_dist=0.0, collection=None, location=(0, 0, 0)):
        if merge_dist > 0.0:
            bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=merge_dist)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for n in self.mats:
            me.materials.append(material(n))
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(smooth_angle))
        ob = bpy.data.objects.new(self.name, me)
        ob.location = location
        (collection or bpy.context.scene.collection).objects.link(ob)
        return ob


# --- small math helpers -----------------------------------------------------------------------------------

def rot_z(a):
    return Matrix.Rotation(a, 4, 'Z')


def rot_x(a):
    return Matrix.Rotation(a, 4, 'X')


def rot_y(a):
    return Matrix.Rotation(a, 4, 'Y')


def tr(x, y, z):
    return Matrix.Translation((x, y, z))


def scale(x, y, z):
    return Matrix.Diagonal((x, y, z, 1.0))


def lerp(a, b, t):
    return a + (b - a) * t


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def rng(seed):
    return random.Random(seed)
