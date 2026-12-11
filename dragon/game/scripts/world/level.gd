class_name Level
extends Node3D
## Builds the static world: the dungeon (safe room with the gate, the sale crate and a table), the corridor, and the
## dragon's lair, with warm torch light, stone-block walls and flagstone floors. Placeholder geometry with a
## coherent palette; the final dwarven architecture comes in the art phase.
##
## Layout (metres, y up, the dwarf starts in the dungeon facing -Z):
##   dungeon  x [-4, 4]     z [-1, 7]    ceiling 3.2   gate on the south wall (z = 7)
##   corridor x [-1.1, 1.1] z [-6, -1]   ceiling 2.6
##   lair     x [-9.5, 9.5] z [-25, -6]  ceiling 6.5   the dragon sleeps on its hoard around (1.5, -20.5)

const DUNGEON := Rect2(-4.0, -1.0, 8.0, 8.0) # x, z, w, d
const CORRIDOR := Rect2(-1.1, -6.0, 2.2, 5.0)
const LAIR := Rect2(-9.5, -25.0, 19.0, 19.0)
const WALL_T := 0.6
const HOARD_CENTER := Vector3(1.5, 0.0, -20.5)
const HOARD_RADIUS := 4.3
const HOARD_HEIGHT := 0.72
const SPAWN := Vector3(0.0, 0.0, 4.6)
const SALE_CENTER := Vector3(-3.0, 0.0, 2.2)

var stone: SurfaceMaterial
var coin_heap: SurfaceMaterial
var wood: SurfaceMaterial
var straw: SurfaceMaterial
var sale_zone: SaleZone
var torches: Array[OmniLight3D] = []

var _rng := RandomNumberGenerator.new()
var _stone_mat: StandardMaterial3D
var _floor_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D
var _iron_mat: StandardMaterial3D
var _t := 0.0


func build() -> void:
	_rng.seed = 7 # architecture never changes between runs
	stone = load("res://data/materials/stone.tres")
	coin_heap = load("res://data/materials/coin_heap.tres")
	wood = load("res://data/materials/wood.tres")
	straw = load("res://data/materials/straw.tres")
	_stone_mat = _vc_mat(0.92)
	_floor_mat = _vc_mat(0.85)
	_wood_mat = TreasureFactory.material_for(wood)
	_iron_mat = TreasureFactory.material_for(load("res://data/materials/iron.tres"))
	_environment()
	_floor_and_ceilings()
	_walls()
	_dungeon_props()
	_lair_props()
	_lights()


## How much of a noise made at `p` reaches the dragon's lair: the dungeon is behind a corridor and thick walls.
func room_factor(p: Vector3) -> float:
	if p.z > -1.0:
		return 0.06
	if p.z > -6.0:
		return lerpf(0.12, 0.85, clampf((-1.0 - p.z) / 5.0, 0.0, 1.0))
	return 1.0


func in_lair(p: Vector3) -> bool:
	return p.z < -6.0


func _process(delta: float) -> void:
	_t += delta
	for i in torches.size():
		var l := torches[i]
		var f := 0.86 + 0.08 * sin(_t * 7.3 + i * 1.7) + 0.06 * sin(_t * 13.1 + i * 3.1)
		l.light_energy = l.get_meta(&"base") * f


# --- environment ---------------------------------------------------------------------------------------------

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.025, 0.02, 0.018)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.32, 0.25)
	env.ambient_light_energy = 0.45
	# Metals need something warm to reflect: a dim firelit "sky" used only for reflections (the background stays
	# the dark colour), otherwise gold and silver reflect black.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.1, 0.06)
	sky_mat.sky_horizon_color = Color(0.62, 0.38, 0.18)
	sky_mat.ground_horizon_color = Color(0.5, 0.3, 0.15)
	sky_mat.ground_bottom_color = Color(0.22, 0.14, 0.08)
	sky_mat.sky_curve = 0.25
	sky_mat.ground_curve = 0.2
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.07, 0.05, 0.04)
	env.fog_density = 0.012
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# --- floors, ceilings, walls ---------------------------------------------------------------------------------

func _floor_and_ceilings() -> void:
	# One collision slab for every floor; the flagstones are visual.
	var floor_body := _static_box(Vector3(0.0, -0.25, -9.0), Vector3(22.0, 0.5, 36.0), stone)
	floor_body.name = "Floor"
	_flagstones(DUNGEON, 0.7, Color(0.5, 0.46, 0.42))
	_flagstones(CORRIDOR, 0.55, Color(0.47, 0.43, 0.39))
	_flagstones(LAIR, 0.95, Color(0.55, 0.47, 0.4))
	# Ceilings (collide too: nothing can be thrown out of the world).
	_ceiling(DUNGEON, 3.2)
	_ceiling(CORRIDOR, 2.6)
	_ceiling(LAIR, 6.5)


func _ceiling(r: Rect2, h: float) -> void:
	var c := Vector3(r.position.x + r.size.x * 0.5, h + 0.25, r.position.y + r.size.y * 0.5)
	var body := _static_box(c, Vector3(r.size.x + 0.2, 0.5, r.size.y + 0.2), stone)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(r.size.x, 0.1, r.size.y)
	m.mesh = bm
	m.material_override = _plain(Color(0.2, 0.17, 0.15), 1.0)
	m.position = Vector3(0.0, -0.3, 0.0)
	body.add_child(m)


func _flagstones(r: Rect2, tile: float, base: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := int(ceil(r.size.x / tile))
	var nz := int(ceil(r.size.y / tile))
	var tx := r.size.x / nx
	var tz := r.size.y / nz
	for i in nx:
		for j in nz:
			var x0 := r.position.x + i * tx + 0.015
			var z0 := r.position.y + j * tz + 0.015
			var x1 := x0 + tx - 0.03
			var z1 := z0 + tz - 0.03
			var k := _rng.randf_range(0.82, 1.12)
			var col := Color(base.r * k, base.g * k * _rng.randf_range(0.97, 1.02), base.b * k)
			var y := _rng.randf_range(-0.012, 0.0)
			_box_faces(st, Vector3(x0, y - 0.05, z0), Vector3(x1, y, z1), col, true)
	# Grout underneath.
	_box_faces(st, Vector3(r.position.x, -0.06, r.position.y), Vector3(r.end.x, -0.035, r.end.y), base * 0.45, true)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = _floor_mat
	add_child(m)


func _walls() -> void:
	var d := DUNGEON
	var c := CORRIDOR
	var l := LAIR
	# Dungeon: north wall has the corridor opening; south wall has the gate opening.
	_wall_x(d.position.x, c.position.x, d.position.y, 3.2, -1.0)
	_wall_x(c.end.x, d.end.x, d.position.y, 3.2, -1.0)
	_lintel_x(c.position.x, c.end.x, d.position.y, 2.6, 3.2, -1.0)
	_wall_x(d.position.x, -0.8, d.end.y, 3.2, 1.0)
	_wall_x(0.8, d.end.x, d.end.y, 3.2, 1.0)
	_lintel_x(-0.8, 0.8, d.end.y, 2.2, 3.2, 1.0)
	_wall_z(d.position.y, d.end.y, d.position.x, 3.2, -1.0)
	_wall_z(d.position.y, d.end.y, d.end.x, 3.2, 1.0)
	# Corridor sides.
	_wall_z(c.position.y, c.end.y, c.position.x, 2.6, -1.0)
	_wall_z(c.position.y, c.end.y, c.end.x, 2.6, 1.0)
	# Lair: south wall with the corridor opening.
	_wall_x(l.position.x, c.position.x, l.end.y, 6.5, 1.0)
	_wall_x(c.end.x, l.end.x, l.end.y, 6.5, 1.0)
	_lintel_x(c.position.x, c.end.x, l.end.y, 2.6, 6.5, 1.0)
	_wall_x(l.position.x, l.end.x, l.position.y, 6.5, -1.0)
	_wall_z(l.position.y, l.end.y, l.position.x, 6.5, -1.0)
	_wall_z(l.position.y, l.end.y, l.end.x, 6.5, 1.0)
	# Doorway frames (thick dwarven lintels).
	for z in [d.position.y, l.end.y]:
		for x in [c.position.x - 0.18, c.end.x + 0.18]: # flush with the corridor walls
			_deco_box(Vector3(x, 1.3, z), Vector3(0.36, 2.6, 0.8), Color(0.58, 0.52, 0.46))
		_deco_box(Vector3(0.0, 2.72, z), Vector3(2.9, 0.34, 0.86), Color(0.6, 0.54, 0.47))


## Wall along X at z, from x0 to x1; `side` = which side of z the room is NOT on (+1: wall face looks to -z).
func _wall_x(x0: float, x1: float, z: float, h: float, side: float) -> void:
	if x1 - x0 < 0.01:
		return
	_static_box(Vector3((x0 + x1) * 0.5, h * 0.5, z + side * WALL_T * 0.5), Vector3(x1 - x0, h, WALL_T), stone)
	_blocks(Vector3(x0, 0.0, z), Vector3(1, 0, 0), x1 - x0, h, Vector3(0, 0, -side))


func _wall_z(z0: float, z1: float, x: float, h: float, side: float) -> void:
	_static_box(Vector3(x + side * WALL_T * 0.5, h * 0.5, (z0 + z1) * 0.5), Vector3(WALL_T, h, z1 - z0), stone)
	_blocks(Vector3(x, 0.0, z0), Vector3(0, 0, 1), z1 - z0, h, Vector3(-side, 0, 0))


func _lintel_x(x0: float, x1: float, z: float, y0: float, y1: float, side: float) -> void:
	_static_box(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, z + side * WALL_T * 0.5), Vector3(x1 - x0, y1 - y0, WALL_T), stone)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(x1 - x0, y1 - y0, WALL_T)
	m.mesh = bm
	m.material_override = _plain(Color(0.45, 0.4, 0.36), 0.95)
	m.position = Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, z + side * WALL_T * 0.5)
	add_child(m)


## Staggered stone blocks on the inner face of a wall (visual only).
func _blocks(origin: Vector3, along: Vector3, length: float, height: float, inward: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var row_h := 0.46
	var rows := int(ceil(height / row_h))
	for r in rows:
		var y0 := r * row_h
		var y1 := minf(height, y0 + row_h)
		var x := -(_rng.randf_range(0.0, 0.5) if r % 2 == 1 else 0.0)
		while x < length:
			var w := _rng.randf_range(0.55, 1.0)
			var a := maxf(x, 0.0)
			var b := minf(x + w, length)
			if b - a > 0.05:
				var k := _rng.randf_range(0.78, 1.1)
				var col := Color(0.56 * k, 0.5 * k, 0.45 * k)
				var depth := _rng.randf_range(0.03, 0.07)
				var p0 := origin + along * (a + 0.012) + Vector3(0, y0 + 0.012, 0)
				var p1 := origin + along * (b - 0.012) + Vector3(0, y1 - 0.012, 0) + inward * depth
				_box_faces(st, _vmin(p0, p1), _vmax(p0, p1), col, false)
			x += w
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = _stone_mat
	add_child(m)


# --- dungeon -------------------------------------------------------------------------------------------------

func _dungeon_props() -> void:
	# The gate (the way out; the key opens it in a later phase).
	var gate := StaticBody3D.new()
	gate.name = "Gate"
	gate.collision_layer = Layers.WORLD
	gate.set_meta(&"surface", load("res://data/materials/iron.tres"))
	add_child(gate)
	var gs := CollisionShape3D.new()
	var gb := BoxShape3D.new()
	gb.size = Vector3(1.6, 2.2, 0.12)
	gs.shape = gb
	gs.position = Vector3(0.0, 1.1, DUNGEON.end.y)
	gate.add_child(gs)
	var bar := CylinderMesh.new()
	bar.top_radius = 0.022
	bar.bottom_radius = 0.022
	bar.height = 2.2
	bar.radial_segments = 8
	for i in 11:
		var m := MeshInstance3D.new()
		m.mesh = bar
		m.material_override = _iron_mat
		m.position = Vector3(-0.75 + i * 0.15, 1.1, DUNGEON.end.y)
		gate.add_child(m)
	for y in [0.35, 1.2, 2.05]:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.6, 0.06, 0.05)
		m.mesh = bm
		m.material_override = _iron_mat
		m.position = Vector3(0.0, y, DUNGEON.end.y)
		gate.add_child(m)
	var lock := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.16, 0.2, 0.1)
	lock.mesh = lm
	lock.material_override = TreasureFactory.material_for(load("res://data/materials/gold.tres"), Color(0.7, 0.6, 0.5))
	lock.position = Vector3(0.62, 1.15, DUNGEON.end.y - 0.04)
	gate.add_child(lock)
	# Beyond the gate: a short dark passage with a cold light (the outside).
	_static_box(Vector3(0.0, -0.25, DUNGEON.end.y + 1.5), Vector3(2.0, 0.5, 3.0), stone)
	var out := OmniLight3D.new()
	out.light_color = Color(0.55, 0.65, 0.85)
	out.light_energy = 0.9
	out.omni_range = 3.5
	out.position = Vector3(0.0, 1.6, DUNGEON.end.y + 2.2)
	add_child(out)
	for x in [-1.0, 1.0]:
		_deco_box(Vector3(x * 1.0, 1.4, DUNGEON.end.y + 1.6), Vector3(0.3, 2.8, 2.6), Color(0.3, 0.28, 0.27))
	_deco_box(Vector3(0.0, 2.6, DUNGEON.end.y + 1.6), Vector3(2.0, 0.3, 2.6), Color(0.25, 0.23, 0.22))
	_deco_box(Vector3(0.0, 1.2, DUNGEON.end.y + 3.0), Vector3(2.0, 2.6, 0.2), Color(0.05, 0.05, 0.06))

	# The provisional sale crate: an open wooden bin against the west wall.
	_sale_crate(SALE_CENTER, Vector3(0.95, 0.55, 1.4))
	# A table for keeping things.
	_table(Vector3(3.05, 0.0, 2.6), Vector3(0.95, 0.78, 1.7))
	# Straw bedding in the corner.
	var straw_mound := _mound(Vector3(-2.9, 0.0, 5.7), 0.9, 0.16, straw, Color(0.78, 0.64, 0.35))
	straw_mound.name = "Straw"


func _sale_crate(c: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "SaleCrate"
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", wood)
	add_child(body)
	var t := 0.06
	var parts := [
		[Vector3(0, t * 0.5, 0), Vector3(size.x, t, size.z)],
		[Vector3(0, size.y * 0.5, size.z * 0.5 - t * 0.5), Vector3(size.x, size.y, t)],
		[Vector3(0, size.y * 0.5, -size.z * 0.5 + t * 0.5), Vector3(size.x, size.y, t)],
		[Vector3(size.x * 0.5 - t * 0.5, size.y * 0.5, 0), Vector3(t, size.y, size.z)],
		[Vector3(-size.x * 0.5 + t * 0.5, size.y * 0.5, 0), Vector3(t, size.y, size.z)],
	]
	for p in parts:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = p[1]
		cs.shape = b
		cs.position = c + p[0]
		body.add_child(cs)
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[1]
		m.mesh = bm
		m.material_override = _wood_mat
		m.position = c + p[0]
		body.add_child(m)
	# Iron corner straps and a brass coin plaque on the front (no text: language-free).
	for zz in [-1.0, 1.0]:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(size.x + 0.02, 0.05, 0.03)
		m.mesh = bm
		m.material_override = _iron_mat
		m.position = c + Vector3(0, size.y - 0.06, zz * (size.z * 0.5 + 0.005))
		body.add_child(m)
	var plaque := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.11
	pm.bottom_radius = 0.11
	pm.height = 0.02
	pm.radial_segments = 20
	plaque.mesh = pm
	plaque.material_override = TreasureFactory.material_for(load("res://data/materials/gold.tres"))
	plaque.rotation = Vector3(0.0, 0.0, PI * 0.5)
	plaque.position = c + Vector3(size.x * 0.5 + 0.012, size.y * 0.55, 0)
	body.add_child(plaque)
	sale_zone = SaleZone.new()
	sale_zone.name = "SaleZone"
	sale_zone.position = c + Vector3(0, size.y * 0.5 + 0.02, 0)
	add_child(sale_zone)
	sale_zone.setup(Vector3(size.x - 0.14, size.y - 0.02, size.z - 0.14))


func _table(c: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Table"
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", wood)
	add_child(body)
	var top := 0.08
	_add_box(body, c + Vector3(0, size.y - top * 0.5, 0), Vector3(size.x, top, size.z), _wood_mat)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(body, c + Vector3(sx * (size.x * 0.5 - 0.08), (size.y - top) * 0.5, sz * (size.z * 0.5 - 0.1)), Vector3(0.1, size.y - top, 0.1), _wood_mat)


# --- lair ----------------------------------------------------------------------------------------------------

func _lair_props() -> void:
	for p in [Vector2(-4.2, -12.8), Vector2(4.2, -12.8), Vector2(-7.6, -19.6), Vector2(7.7, -18.2)]:
		_pillar(Vector3(p.x, 0.0, p.y), 0.55, 6.5)
	var hoard := _mound(HOARD_CENTER, HOARD_RADIUS, HOARD_HEIGHT, coin_heap, Color(1, 1, 1))
	hoard.name = "Hoard"
	_scatter_coins(HOARD_CENTER, HOARD_RADIUS, HOARD_HEIGHT, 520)


func _pillar(base: Vector3, r: float, h: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", stone)
	body.position = base
	add_child(body)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = h
	cs.shape = cyl
	cs.position.y = h * 0.5
	body.add_child(cs)
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(r + 0.22, 0), Vector2(r + 0.22, 0.3), Vector2(r + 0.08, 0.36),
		Vector2(r, 0.5), Vector2(r, h - 0.6), Vector2(r + 0.1, h - 0.45), Vector2(r + 0.25, h - 0.3), Vector2(r + 0.25, h), Vector2(0, h)])
	var m := MeshInstance3D.new()
	m.mesh = MeshKit.lathe(prof, 8, false)
	m.material_override = _plain(Color(0.55, 0.5, 0.45), 0.9)
	body.add_child(m)


## A smooth heap (coins or straw) with exact trimesh collision. Returns its body.
func _mound(c: Vector3, radius: float, height: float, surface: SurfaceMaterial, tint: Color) -> StaticBody3D:
	var prof := PackedVector2Array()
	var steps := 10
	for i in steps + 1:
		var r := radius * (1.0 - float(i) / steps)
		var u := r / radius
		prof.append(Vector2(r, height * pow(1.0 - u * u, 1.6) - 0.02))
	prof.insert(0, Vector2(radius + 0.05, -0.03))
	var mesh := MeshKit.lathe(prof, 28, true)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", surface)
	body.position = c
	add_child(body)
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = TreasureFactory.material_for(surface, tint)
	body.add_child(m)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	return body


## Height of a mound's surface at a horizontal distance from its centre (same profile as _mound()).
static func mound_height(radius: float, height: float, dist: float) -> float:
	if dist >= radius:
		return 0.0
	var u := dist / radius
	return height * pow(1.0 - u * u, 1.6) - 0.02


## Decorative (static, MultiMesh) coins lying on a heap: they read as a mountain of coins at the cost of one draw.
func _scatter_coins(c: Vector3, radius: float, height: float, count: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = TreasureFactory.coin_mesh()
	mm.instance_count = count
	for i in count:
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * radius * 0.97
		var y := mound_height(radius, height, d)
		# Tilt each coin along the slope, plus some randomness.
		var slope := atan(height * 3.2 * d / (radius * radius) * pow(maxf(0.0, 1.0 - d * d / (radius * radius)), 0.6))
		var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, slope * 0.8 + _rng.randf_range(-0.25, 0.25))
		mm.set_instance_transform(i, Transform3D(b, c + Vector3(cos(a) * d, y + 0.004, sin(a) * d)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = TreasureFactory.material_for(load("res://data/materials/gold.tres"))
	add_child(mmi)


## Extra coin heaps used by the layout (decor + its MultiMesh coins).
func coin_mound(c: Vector3, radius: float, height: float) -> StaticBody3D:
	var b := _mound(c, radius, height, coin_heap, Color(1, 1, 1))
	_scatter_coins(c, radius, height, int(radius * radius * 90.0))
	return b


# --- lights --------------------------------------------------------------------------------------------------

func _lights() -> void:
	# Dungeon: two warm torches.
	_torch(Vector3(-3.7, 2.0, 0.6), Vector3(1, 0, 0), 1.5, true)
	_torch(Vector3(3.7, 2.0, 5.2), Vector3(-1, 0, 0), 1.3, true)
	_torch(Vector3(0.83, 1.8, -3.5), Vector3(-1, 0, 0), 0.8, false)
	# Lair: torches on the walls, warmer and sparser toward the dragon.
	_torch(Vector3(-2.4, 2.4, -6.32), Vector3(0, 0, -1), 1.6, true)
	_torch(Vector3(2.4, 2.4, -6.32), Vector3(0, 0, -1), 1.6, false)
	_torch(Vector3(-9.2, 2.6, -13.5), Vector3(1, 0, 0), 1.8, true)
	_torch(Vector3(9.2, 2.6, -12.0), Vector3(-1, 0, 0), 1.8, true)
	_torch(Vector3(-9.2, 2.6, -22.5), Vector3(1, 0, 0), 1.4, false)
	# The gold of the hoard bounces warm light around the sleeping dragon.
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.72, 0.38)
	glow.light_energy = 1.5
	glow.omni_range = 9.0
	glow.omni_attenuation = 0.9
	glow.position = HOARD_CENTER + Vector3(-1.0, 2.8, 2.6)
	add_child(glow)
	# A cold shaft of light from a crack in the ceiling over the dragon (calm vs. danger).
	var shaft := SpotLight3D.new()
	shaft.light_color = Color(0.6, 0.7, 0.95)
	shaft.light_energy = 3.0
	shaft.spot_range = 9.0
	shaft.spot_angle = 24.0
	shaft.shadow_enabled = true
	shaft.position = HOARD_CENTER + Vector3(-0.8, 6.4, 0.8)
	shaft.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	add_child(shaft)


func _torch(p: Vector3, out: Vector3, energy: float, shadow: bool) -> void:
	var holder := Node3D.new()
	holder.position = p
	add_child(holder)
	var bracket := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.05
	bm.bottom_radius = 0.03
	bm.height = 0.36
	bm.radial_segments = 8
	bracket.mesh = bm
	bracket.material_override = _wood_mat
	bracket.rotation = Vector3(out.z * -0.5, 0.0, out.x * 0.5)
	bracket.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # it sits right next to its own light
	holder.add_child(bracket)
	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.07
	fm.height = 0.18
	fm.radial_segments = 10
	fm.rings = 5
	flame.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.62, 0.22)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.55, 0.18)
	fmat.emission_energy_multiplier = 2.5
	flame.material_override = fmat
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.position = out * 0.1 + Vector3(0, 0.22, 0)
	holder.add_child(flame)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.66, 0.36)
	l.light_energy = energy
	l.omni_range = 7.0
	l.omni_attenuation = 1.3
	l.shadow_enabled = shadow
	l.shadow_blur = 1.5
	l.position = out * 0.25 + Vector3(0, 0.25, 0)
	l.set_meta(&"base", energy)
	holder.add_child(l)
	torches.append(l)


# --- helpers -------------------------------------------------------------------------------------------------

func _static_box(center: Vector3, size: Vector3, surface: SurfaceMaterial) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", surface)
	body.position = center
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	body.add_child(cs)
	add_child(body)
	return body


func _add_box(body: StaticBody3D, center: Vector3, size: Vector3, mat: Material) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = center
	body.add_child(cs)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = center
	body.add_child(m)


func _deco_box(center: Vector3, size: Vector3, col: Color) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = _plain(col, 0.92)
	m.position = center
	add_child(m)


func _plain(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _vc_mat(rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	return m


static func _vmin(a: Vector3, b: Vector3) -> Vector3:
	return Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))


static func _vmax(a: Vector3, b: Vector3) -> Vector3:
	return Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))


## Axis-aligned box faces (clockwise front faces). `top_only` skips the bottom face.
static func _box_faces(st: SurfaceTool, a: Vector3, b: Vector3, col: Color, top_only: bool) -> void:
	var faces := [
		[Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z), Vector3.UP],
		[Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z), Vector3.BACK],
		[Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z), Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3.FORWARD],
		[Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3.RIGHT],
		[Vector3(a.x, a.y, a.z), Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), Vector3(a.x, b.y, a.z), Vector3.LEFT],
	]
	if not top_only:
		faces.append([Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z), Vector3.DOWN])
	for f in faces:
		var n: Vector3 = f[4]
		var q := [f[0], f[1], f[2], f[3]]
		# Make the winding clockwise as seen from outside (Godot's front faces).
		var cr: Vector3 = (q[1] - q[0]).cross(q[2] - q[0])
		if cr.dot(n) > 0.0:
			q.reverse()
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(q[idx])
