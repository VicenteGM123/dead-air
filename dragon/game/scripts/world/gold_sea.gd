class_name GoldSea
extends StaticBody3D
## The sea of coins that fills the vault: one height field shared by the collision (HeightMapShape3D), the visual
## mesh (coin shader, in chunks so they cull) and everything that sits on it (decor coins, clutter, loose
## treasures, the dragon). Walking or dropping things on it is loud (surface: coin_heap); the stone causeways
## that cross it are the quiet way.
##
## The shape: a low, rippled sea a little below the causeways, piled up against the walls, rising into the
## dragon's mountain in front of the great door. Around every platform the gold stays a step below the stone, so
## the causeways read as causeways and the dwarf can always climb back onto them.

const CELL := 0.25
const CHUNK := 32 ## cells per visual chunk side (8 m)

## Platforms the gold must stay below: Rect2(x, z, w, d) in world metres, with their top height.
var platforms: Array[Dictionary] = []
var origin := Vector2(-16.0, -54.0)
var nx := 129
var nz := 193
var heights := PackedFloat32Array()
var mountain_center := Vector2(0.5, -46.5)
var mountain_radius := 11.5
var mountain_height := 5.6
var base_level := -2.85

var _noise := FastNoiseLite.new()
var _ripple := FastNoiseLite.new()
var _dunes := FastNoiseLite.new()
var _base := PackedFloat32Array() ## the sea without the dunes
var _dune := PackedFloat32Array() ## dunes, flattened near the dragon


func setup(p_origin: Vector2, size: Vector2, p_platforms: Array[Dictionary]) -> void:
	origin = p_origin
	nx = int(round(size.x / CELL)) + 1
	nz = int(round(size.y / CELL)) + 1
	platforms = p_platforms
	_noise.seed = 31
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.07
	_noise.fractal_octaves = 3
	_ripple.seed = 77
	_ripple.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ripple.frequency = 0.35
	_dunes.seed = 5
	_dunes.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_dunes.frequency = 0.075
	_dunes.fractal_octaves = 2
	heights.resize(nx * nz)
	_base.resize(nx * nz)
	_dune.resize(nx * nz)
	for j in nz:
		for i in nx:
			var x := origin.x + i * CELL
			var z := origin.y + j * CELL
			_base[j * nx + i] = _shape(x, z)
			_dune[j * nx + i] = _dune_height(x, z)
	carve_nest([], 0.0)


## Surface height at a world (x, z): the higher of the two ways a cell can be split into triangles, so whatever
## is put at this height is never under the collision surface (in a crease the two differ by centimetres, and a
## coin that starts under a height field falls through it).
func height(x: float, z: float) -> float:
	var fx := clampf((x - origin.x) / CELL, 0.0, nx - 1.001)
	var fz := clampf((z - origin.y) / CELL, 0.0, nz - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00 := heights[j * nx + i]
	var h10 := heights[j * nx + i + 1]
	var h01 := heights[(j + 1) * nx + i]
	var h11 := heights[(j + 1) * nx + i + 1]
	var a := h00 + (h10 - h00) * tx + (h11 - h10) * tz if tx >= tz else h00 + (h01 - h00) * tz + (h11 - h01) * tx
	var b := h00 + (h10 - h00) * tx + (h01 - h00) * tz if tx + tz <= 1.0 else h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)
	return maxf(a, b)


func normal(x: float, z: float) -> Vector3:
	var e := CELL
	var dx := height(x + e, z) - height(x - e, z)
	var dz := height(x, z + e) - height(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


func contains(x: float, z: float) -> bool:
	return x > origin.x and x < origin.x + (nx - 1) * CELL and z > origin.y and z < origin.y + (nz - 1) * CELL


## Distance outside the nearest platform (negative inside) and that platform's top.
func platform_distance(x: float, z: float) -> Vector2:
	var best := 1e9
	var top := 0.0
	for p in platforms:
		var r: Rect2 = p.rect
		var dx := maxf(r.position.x - x, x - r.end.x)
		var dz := maxf(r.position.y - z, z - r.end.y)
		var d := Vector2(maxf(dx, 0.0), maxf(dz, 0.0)).length() + minf(maxf(dx, dz), 0.0)
		if d < best:
			best = d
			top = p.top
	return Vector2(best, top)


func _shape(x: float, z: float) -> float:
	var h := base_level + _noise.get_noise_2d(x, z) * 0.45 + _ripple.get_noise_2d(x, z) * 0.06
	# Piled up against the side walls, the far wall and the entrance wall beside the landing: seen from the landing,
	# the hall is gold up to the walls.
	h += 3.2 * smoothstep(9.5, 15.8, absf(x)) * (0.7 + 0.3 * _noise.get_noise_2d(z * 2.0, 5.0))
	h += 2.4 * smoothstep(-48.0, -53.5, z)
	h += 2.2 * smoothstep(-17.0, -7.0, z) * smoothstep(6.5, 11.0, absf(x))
	# The dragon's mountain.
	var m := Vector2((x - mountain_center.x) * 0.92, z - mountain_center.y)
	var r := m.length() / mountain_radius
	if r < 1.0:
		h += mountain_height * pow(1.0 - r * r, 1.7) * (0.9 + 0.1 * _noise.get_noise_2d(x * 3.0, z * 3.0))
	return h


## Heaps of coins between the causeways, rising toward the walls: the causeways run through valleys of gold.
func _dune_height(x: float, z: float) -> float:
	var d := 0.5 + 0.5 * _dunes.get_noise_2d(x, z)
	var side := smoothstep(2.5, 11.0, absf(x))
	var h := d * d * 3.4 * (0.4 + 0.6 * side) + side * 0.9
	# lower toward the entrance in the middle, where the landing looks out over the sea
	var calm := lerpf(0.45, 1.0, smoothstep(-13.0, -22.0, z))
	return h * lerpf(calm, 1.0, smoothstep(6.0, 10.0, absf(x)))


## Below every platform's edge, sloping up away from it.
func _below_platforms(x: float, z: float, h: float) -> float:
	var pd := platform_distance(x, z)
	var edge := pd.y - 0.24 - 0.1 * (0.5 + 0.5 * _ripple.get_noise_2d(x * 0.5, z * 0.5))
	# Under the stone it stays at the edge height: no crease at the foot of the wall (a coin pushed into a crease
	# between a height field and a box can slip through).
	return minf(h, edge + maxf(pd.x, 0.0) * 0.55)


## Composes the surface: the sea, its dunes (flattened around the dragon) and a bed pressed into the gold under the
## dragon's body, so it neither pokes through nor floats: `nest` holds circles [world_x, world_z, bottom_y, radius]
## along the body (dragon.json), `sink` is how deep the body lies in the coins. Each cell follows the circle that
## covers it most. The gold stays under every platform's edge.
func carve_nest(nest: Array, sink: float) -> void:
	var n := nx * nz
	var best_w := PackedFloat32Array()
	var best_t := PackedFloat32Array()
	var calm := PackedFloat32Array()
	best_w.resize(n)
	best_t.resize(n)
	calm.resize(n)
	best_w.fill(0.0)
	calm.fill(0.0)
	var blend := 1.6
	var quiet := 5.0 # no dunes this close to the body
	for c in nest:
		var cx: float = c[0]
		var cz: float = c[1]
		var bottom: float = c[2] + sink * 0.85
		var r: float = c[3]
		var reach := r + quiet
		var i0 := maxi(0, int(floor((cx - reach - origin.x) / CELL)))
		var i1 := mini(nx - 1, int(ceil((cx + reach - origin.x) / CELL)))
		var j0 := maxi(0, int(floor((cz - reach - origin.y) / CELL)))
		var j1 := mini(nz - 1, int(ceil((cz + reach - origin.y) / CELL)))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var d := Vector2(origin.x + i * CELL - cx, origin.y + j * CELL - cz).length()
				if d > reach:
					continue
				var k := j * nx + i
				calm[k] = maxf(calm[k], 1.0 - smoothstep(r + 1.0, reach, d))
				if d > r + blend:
					continue
				var u := minf(d / r, 0.95)
				# the underside of a round body, a little inside it (the coins hug the scales)
				var t := bottom + 0.8 * r * (1.0 - sqrt(1.0 - u * u))
				var w := 1.0 - smoothstep(r * 0.95, r + blend, d)
				if w > best_w[k] + 1e-4 or (absf(w - best_w[k]) <= 1e-4 and t < best_t[k]):
					best_w[k] = w
					best_t[k] = t
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var h := _base[k] + _dune[k] * (1.0 - calm[k])
			h = lerpf(h, best_t[k], best_w[k])
			heights[k] = _below_platforms(origin.x + i * CELL, origin.y + j * CELL, h)


func build_body(coin_heap: SurfaceMaterial) -> void:
	collision_layer = Layers.WORLD
	set_meta(&"surface", coin_heap)
	var pm := PhysicsMaterial.new()
	pm.friction = coin_heap.friction
	pm.bounce = coin_heap.bounce
	physics_material_override = pm
	var shape := HeightMapShape3D.new()
	shape.map_width = nx
	shape.map_depth = nz
	var scaled := PackedFloat32Array()
	scaled.resize(heights.size())
	for k in heights.size():
		scaled[k] = heights[k] / CELL
	shape.map_data = scaled
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(CELL, CELL, CELL)
	cs.position = Vector3(origin.x + (nx - 1) * CELL * 0.5, 0.0, origin.y + (nz - 1) * CELL * 0.5)
	add_child(cs)
	# Visual chunks.
	var mat := MatLib.get_mat("gold_coins")
	var ci := 0
	while ci < nx - 1:
		var cj := 0
		while cj < nz - 1:
			var mi := MeshInstance3D.new()
			mi.mesh = _chunk_mesh(ci, cj, mini(CHUNK, nx - 1 - ci), mini(CHUNK, nz - 1 - cj))
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mi)
			cj += CHUNK
		ci += CHUNK


func _chunk_mesh(i0: int, j0: int, w: int, d: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in d + 1:
		for i in w + 1:
			var gi := i0 + i
			var gj := j0 + j
			var x := origin.x + gi * CELL
			var z := origin.y + gj * CELL
			verts.append(Vector3(x, heights[gj * nx + gi], z))
			var hl := heights[gj * nx + maxi(gi - 1, 0)]
			var hr := heights[gj * nx + mini(gi + 1, nx - 1)]
			var hd := heights[maxi(gj - 1, 0) * nx + gi]
			var hu := heights[mini(gj + 1, nz - 1) * nx + gi]
			norms.append(Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized())
	for j in d:
		for i in w:
			var a := j * (w + 1) + i
			var b := a + 1
			var c := a + (w + 1)
			var e := c + 1
			idx.append_array([a, b, c, b, e, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Decorative coins and clutter lying on the surface (MultiMesh, no collision). Denser near the causeways where
## the dwarf walks; each chunk fades out with distance.
func scatter(rng: RandomNumberGenerator, coin_mesh: Mesh, coin_mat: Material, per_m2: float) -> void:
	var chunk_m := 8.0
	var cx := origin.x
	while cx < origin.x + (nx - 1) * CELL:
		var cz := origin.y
		while cz < origin.y + (nz - 1) * CELL:
			var xfs: Array[Transform3D] = []
			var n := int(chunk_m * chunk_m * per_m2)
			for k in n:
				var x := cx + rng.randf() * chunk_m
				var z := cz + rng.randf() * chunk_m
				var pd := platform_distance(x, z)
				if pd.x < 0.05:
					continue
				# Keep the densest coins near where the dwarf walks.
				if pd.x > 3.0 and rng.randf() < clampf((pd.x - 3.0) / 6.0, 0.0, 0.85):
					continue
				var y := height(x, z)
				var nrm := normal(x, z)
				var b := _basis_on(nrm, rng.randf() * TAU)
				b = b * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.FORWARD, rng.randf_range(-0.5, 0.5))
				xfs.append(Transform3D(b, Vector3(x, y + 0.003, z)))
			if xfs.size() > 0:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = coin_mesh
				mm.instance_count = xfs.size()
				for k in xfs.size():
					mm.set_instance_transform(k, xfs[k])
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.material_override = coin_mat
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.visibility_range_end = 26.0
				mmi.visibility_range_end_margin = 4.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				add_child(mmi)
			cz += chunk_m
		cx += chunk_m


## Safety net: anything that slipped under the coins (a thin coin can tunnel through the height field in a crease)
## is put back on top. Checked a few times a second.
var _net_t := 0.0


func _physics_process(dt: float) -> void:
	_net_t += dt
	if _net_t < 0.25:
		return
	_net_t = 0.0
	for n in get_tree().get_nodes_in_group(&"treasure"):
		var b := n as RigidBody3D
		var p := b.global_position
		if not contains(p.x, p.z) or platform_distance(p.x, p.z).x < 0.3:
			continue
		var h := height(p.x, p.z)
		if p.y < h - 0.25:
			b.global_position = Vector3(p.x, h + 0.15, p.z)
			b.linear_velocity = Vector3.ZERO
			b.angular_velocity = Vector3.ZERO
			b.reset_physics_interpolation()


static func _basis_on(n: Vector3, yaw: float) -> Basis:
	var x := n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(n)
	return Basis(x, n, z) * Basis(Vector3.UP, yaw)
