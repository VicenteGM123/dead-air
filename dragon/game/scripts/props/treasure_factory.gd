class_name TreasureFactory
## Builds Treasure bodies from TreasureData: the placeholder mesh and the collision shapes of each Shape.
## Meshes, shapes and materials are cached and shared (hundreds of coins = one mesh, one shape, one material).
## All sizes are metres at 1:1 with the dwarf (1.25 m tall), slightly exaggerated so everything reads well.

static var _mesh_cache := {}
static var _shape_cache := {}
static var _mat_cache := {}


static func create(data: TreasureData) -> Treasure:
	var t := Treasure.new()
	t.name = String(data.id).capitalize().replace(" ", "")
	var parts := _parts(data)
	for v in parts.visuals:
		t.add_child(v)
	for s in parts.shapes:
		t.add_child(s)
	if parts.has("com"):
		t.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		t.center_of_mass = parts.com
	t.setup(data)
	return t


## Material of a SurfaceMaterial (+ tint), cached.
static func material_for(sm: SurfaceMaterial, tint := Color(1, 1, 1), vertex_colors := false) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [sm.resource_path if sm.resource_path != "" else str(sm.get_instance_id()), tint.to_html(), vertex_colors]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = sm.albedo * tint
	m.metallic = sm.metallic
	m.roughness = sm.roughness
	m.metallic_specular = 0.6
	if vertex_colors:
		m.vertex_color_use_as_albedo = true
	if sm.emission.get_luminance() > 0.0:
		m.emission_enabled = true
		m.emission = sm.emission * tint
	_mat_cache[key] = m
	return m


static func coin_mesh() -> ArrayMesh:
	return _cached_mesh("coin", func(): return MeshKit.lathe(_coin_profile(Vector3.ONE), 14))


static func _cached_mesh(key: String, maker: Callable) -> Mesh:
	if not _mesh_cache.has(key):
		_mesh_cache[key] = maker.call()
	return _mesh_cache[key]


static func _cached_shape(key: String, maker: Callable) -> Shape3D:
	if not _shape_cache.has(key):
		_shape_cache[key] = maker.call()
	return _shape_cache[key]


static func _mi(mesh: Mesh, mat: Material, xf := Transform3D.IDENTITY) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.transform = xf
	return m


static func _cs(shape: Shape3D, xf := Transform3D.IDENTITY) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	c.shape = shape
	c.transform = xf
	return c


static func _box(size: Vector3) -> BoxShape3D:
	var b := BoxShape3D.new()
	b.size = size
	return b


static func _convex(points: PackedVector3Array) -> ConvexPolygonShape3D:
	var c := ConvexPolygonShape3D.new()
	c.points = points
	return c


static func _coin_profile(s: Vector3) -> PackedVector2Array:
	var r := 0.035 * s.x
	var h := 0.012 * s.y
	return PackedVector2Array([Vector2(0, -h * 0.5), Vector2(r - 0.004, -h * 0.5), Vector2(r, -h * 0.5 + 0.003),
		Vector2(r, h * 0.5 - 0.003), Vector2(r - 0.004, h * 0.5), Vector2(0, h * 0.5)])


## Returns {visuals: Array[Node3D], shapes: Array[CollisionShape3D], com?: Vector3 (custom centre of mass)}.
static func _parts(d: TreasureData) -> Dictionary:
	var s := d.size
	var key := "%s_%s" % [d.id, s]
	var mat := material_for(d.material, d.tint)
	var out := {"visuals": [], "shapes": []}
	match d.shape:
		TreasureData.Shape.COIN:
			var mesh := _cached_mesh("coin_" + key, func(): return MeshKit.lathe(_coin_profile(s), 14))
			out.visuals.append(_mi(mesh, mat))
			out.shapes.append(_cs(_cached_shape("coin_" + key, func():
				var c := CylinderShape3D.new()
				c.radius = 0.035 * s.x
				c.height = 0.012 * s.y
				return c)))
		TreasureData.Shape.GOBLET:
			var outer := PackedVector2Array([Vector2(0, 0), Vector2(0.042, 0), Vector2(0.044, 0.008), Vector2(0.018, 0.016),
				Vector2(0.01, 0.03), Vector2(0.01, 0.082), Vector2(0.018, 0.094), Vector2(0.045, 0.11), Vector2(0.06, 0.15),
				Vector2(0.064, 0.19), Vector2(0.066, 0.2)])
			var inner := PackedVector2Array([Vector2(0.058, 0.2), Vector2(0.054, 0.16), Vector2(0.034, 0.122), Vector2(0.0, 0.114)])
			var prof := _scale_profile(outer + inner, s)
			var mesh := _cached_mesh("gob_" + key, func(): return MeshKit.lathe(prof, 16))
			out.visuals.append(_mi(mesh, mat))
			out.shapes.append(_cs(_cached_shape("gob_" + key, func(): return _convex(MeshKit.lathe_points(_scale_profile(outer, s), 12)))))
		TreasureData.Shape.INGOT:
			var pts := _ingot_points(s)
			var mesh := _cached_mesh("ing_" + key, func(): return MeshKit.hull_mesh(pts))
			out.visuals.append(_mi(mesh, mat))
			out.shapes.append(_cs(_cached_shape("ing_" + key, func(): return _convex(pts))))
		TreasureData.Shape.GEM:
			var pts := _gem_points(s)
			var mesh := _cached_mesh("gem_" + key, func(): return MeshKit.hull_mesh(pts))
			out.visuals.append(_mi(mesh, mat))
			out.shapes.append(_cs(_cached_shape("gem_" + key, func(): return _convex(pts))))
		TreasureData.Shape.CROWN:
			_crown(d, s, key, mat, out)
		TreasureData.Shape.CHEST:
			_chest(d, s, key, mat, out)
		TreasureData.Shape.VASE:
			var outer := PackedVector2Array([Vector2(0, 0), Vector2(0.058, 0), Vector2(0.064, 0.012), Vector2(0.098, 0.08),
				Vector2(0.11, 0.14), Vector2(0.1, 0.2), Vector2(0.064, 0.255), Vector2(0.044, 0.29), Vector2(0.047, 0.318),
				Vector2(0.06, 0.34)])
			var inner := PackedVector2Array([Vector2(0.05, 0.34), Vector2(0.036, 0.305), Vector2(0.0, 0.29)])
			var prof := _scale_profile(outer + inner, s)
			var cols := PackedColorArray()
			for p in outer + inner:
				var band := p.y > 0.1 and p.y < 0.19
				cols.append(Color(1.0, 0.95, 0.82) if band else Color(1, 1, 1))
			var mesh := _cached_mesh("vase_" + key, func(): return MeshKit.lathe(prof, 18, true, cols))
			out.visuals.append(_mi(mesh, material_for(d.material, d.tint, true)))
			out.shapes.append(_cs(_cached_shape("vase_" + key, func(): return _convex(MeshKit.lathe_points(_scale_profile(outer, s), 12)))))
		TreasureData.Shape.SWORD:
			_sword(d, s, key, mat, out)
		TreasureData.Shape.TRAY:
			_tray(d, s, key, mat, out)
		TreasureData.Shape.KEY:
			_key(s, key, out)
		TreasureData.Shape.SHARD:
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			var variant := rng.randi() % 4
			var pts := _shard_points(variant, s)
			var mesh := _cached_mesh("shard_%d_%s" % [variant, key], func(): return MeshKit.hull_mesh(pts))
			out.visuals.append(_mi(mesh, mat))
			out.shapes.append(_cs(_cached_shape("shard_%d_%s" % [variant, key], func(): return _convex(pts))))
	# The detailed look comes from the props kit (dragon/blender/build_props.py), drawn over the same colliders.
	var piece := "t_" + String(KIT_PIECE.get(d.shape, ""))
	if KIT_PIECE.has(d.shape) and Kit.has("props", piece):
		var mi := MeshInstance3D.new()
		mi.mesh = Kit.mesh("props", piece)
		mi.scale = s
		if d.shape == TreasureData.Shape.GEM:
			var gm := MatLib.get_mat(_gem_kind(d))
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, gm)
		out.visuals = [mi]
	for v in out.visuals:
		(v as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return out


const KIT_PIECE := {
	TreasureData.Shape.COIN: "coin", TreasureData.Shape.GOBLET: "goblet", TreasureData.Shape.INGOT: "ingot",
	TreasureData.Shape.GEM: "gem", TreasureData.Shape.CROWN: "crown", TreasureData.Shape.CHEST: "chest",
	TreasureData.Shape.VASE: "vase", TreasureData.Shape.SWORD: "sword", TreasureData.Shape.TRAY: "tray",
	TreasureData.Shape.KEY: "key",
}


static func _gem_kind(d: TreasureData) -> String:
	var id := String(d.id)
	for k in ["ruby", "emerald", "sapphire"]:
		if id.contains(k):
			return k
	var t := d.tint
	if t.r >= t.g and t.r >= t.b:
		return "ruby"
	return "emerald" if t.g >= t.b else "sapphire"


static func _scale_profile(p: PackedVector2Array, s: Vector3) -> PackedVector2Array:
	var o := PackedVector2Array()
	for v in p:
		o.append(Vector2(v.x * s.x, v.y * s.y))
	return o


static func _ingot_points(s: Vector3) -> PackedVector3Array:
	var bl := 0.075 * s.x
	var bw := 0.036 * s.z
	var tl := 0.058 * s.x
	var tw := 0.024 * s.z
	var h := 0.045 * s.y
	var pts := PackedVector3Array()
	for y in [-h * 0.5, h * 0.5]:
		var l: float = bl if y < 0.0 else tl
		var w: float = bw if y < 0.0 else tw
		pts.append_array([Vector3(-l, y, -w), Vector3(l, y, -w), Vector3(l, y, w), Vector3(-l, y, w)])
	return pts


static func _gem_points(s: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var r := 0.032 * s.x
	for i in 8:
		var t := TAU * i / 8.0
		pts.append(Vector3(cos(t) * r, 0.0, sin(t) * r * s.z))
	for i in 4:
		var t := TAU * i / 4.0 + PI * 0.25
		pts.append(Vector3(cos(t) * r * 0.45, 0.022 * s.y, sin(t) * r * 0.45 * s.z))
	pts.append(Vector3(0.0, -0.042 * s.y, 0.0))
	return pts


static func _shard_points(variant: int, s: Vector3) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 991 + variant * 17
	var pts := PackedVector3Array()
	for i in 7:
		pts.append(Vector3(rng.randf_range(-0.05, 0.05) * s.x, rng.randf_range(-0.012, 0.012) * s.y, rng.randf_range(-0.04, 0.04) * s.z))
	return pts


static func _crown(d: TreasureData, s: Vector3, key: String, mat: Material, out: Dictionary) -> void:
	var r := 0.075
	var band := PackedVector2Array([Vector2(r, 0.0), Vector2(r + 0.006, 0.004), Vector2(r + 0.006, 0.046),
		Vector2(r, 0.05), Vector2(r - 0.008, 0.05), Vector2(r - 0.008, 0.0), Vector2(r, 0.0)])
	var mesh := _cached_mesh("crown_" + key, func(): return MeshKit.lathe(_scale_profile(band, s), 20, false))
	out.visuals.append(_mi(mesh, mat))
	var spike := _cached_mesh("crown_spike", func():
		var c := CylinderMesh.new()
		c.top_radius = 0.003
		c.bottom_radius = 0.018
		c.height = 0.04
		c.radial_segments = 6
		return c)
	var gem := _cached_mesh("crown_gem", func():
		var sp := SphereMesh.new()
		sp.radius = 0.011
		sp.height = 0.022
		sp.radial_segments = 8
		sp.rings = 4
		return sp)
	var ruby := material_for(load("res://data/materials/gem.tres"), Color(1.0, 0.25, 0.3))
	for i in 6:
		var t := TAU * i / 6.0
		var p := Vector3(cos(t) * r * s.x, 0.068 * s.y, sin(t) * r * s.z)
		out.visuals.append(_mi(spike, mat, Transform3D(Basis.IDENTITY, p)))
		out.visuals.append(_mi(gem, ruby, Transform3D(Basis.IDENTITY, Vector3(cos(t) * (r + 0.006) * s.x, 0.026 * s.y, sin(t) * (r + 0.006) * s.z))))
	out.shapes.append(_cs(_cached_shape("crown_" + key, func():
		var c := CylinderShape3D.new()
		c.radius = (r + 0.006) * s.x
		c.height = 0.086 * s.y
		return c), Transform3D(Basis.IDENTITY, Vector3(0, 0.043 * s.y, 0))))


static func _chest(d: TreasureData, s: Vector3, key: String, mat: Material, out: Dictionary) -> void:
	var w := 0.56 * s.x
	var h := 0.3 * s.y
	var dp := 0.38 * s.z
	var body := _cached_mesh("chest_body_" + key, func():
		var b := BoxMesh.new()
		b.size = Vector3(w, h, dp)
		return b)
	var lid := _cached_mesh("chest_lid_" + key, func():
		var c := CylinderMesh.new()
		c.top_radius = dp * 0.5
		c.bottom_radius = dp * 0.5
		c.height = w
		c.radial_segments = 18
		return c)
	var band := _cached_mesh("chest_band_" + key, func():
		var b := BoxMesh.new()
		b.size = Vector3(0.04, h + 0.01, dp + 0.012)
		return b)
	var lid_band := _cached_mesh("chest_lidband_" + key, func():
		var c := CylinderMesh.new()
		c.top_radius = dp * 0.5 + 0.006
		c.bottom_radius = dp * 0.5 + 0.006
		c.height = 0.04
		c.radial_segments = 18
		return c)
	var lock := _cached_mesh("chest_lock", func():
		var b := BoxMesh.new()
		b.size = Vector3(0.07, 0.08, 0.02)
		return b)
	var iron := material_for(load("res://data/materials/iron.tres"))
	var gold := material_for(load("res://data/materials/gold.tres"))
	out.visuals.append(_mi(body, mat, Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0))))
	var lid_xf := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0, h, 0))
	out.visuals.append(_mi(lid, mat, lid_xf))
	for x in [-w * 0.32, w * 0.32]:
		out.visuals.append(_mi(band, iron, Transform3D(Basis.IDENTITY, Vector3(x, h * 0.5, 0))))
		out.visuals.append(_mi(lid_band, iron, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(x, h, 0))))
	out.visuals.append(_mi(lock, gold, Transform3D(Basis.IDENTITY, Vector3(0, h * 0.9, dp * 0.5 + 0.008))))
	out.shapes.append(_cs(_cached_shape("chest_box_" + key, func(): return _box(Vector3(w, h, dp))), Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0))))
	# The rounded lid: a convex half cylinder.
	out.shapes.append(_cs(_cached_shape("chest_lidshape_" + key, func():
		var pts := PackedVector3Array()
		for i in 9:
			var t := PI * i / 8.0
			var y := sin(t) * dp * 0.5
			var z := cos(t) * dp * 0.5
			pts.append(Vector3(-w * 0.5, y, z))
			pts.append(Vector3(w * 0.5, y, z))
		return _convex(pts)), Transform3D(Basis.IDENTITY, Vector3(0, h, 0))))
	out.com = Vector3(0, h * 0.5, 0)


static func _sword(d: TreasureData, s: Vector3, key: String, mat: Material, out: Dictionary) -> void:
	var blade_len := 0.62 * s.z
	var blade := _cached_mesh("sword_blade_" + key, func():
		var w := 0.026 * s.x
		var t := 0.007 * s.y
		var z0 := -0.04
		var z1 := -0.04 - blade_len
		var tip := z1 - 0.07 * s.z
		# A diamond-section blade with a pointed tip.
		var ring0 := [Vector3(-w, 0, z0), Vector3(0, t, z0), Vector3(w, 0, z0), Vector3(0, -t, z0)]
		var ring1 := [Vector3(-w, 0, z1), Vector3(0, t, z1), Vector3(w, 0, z1), Vector3(0, -t, z1)]
		var pts := PackedVector3Array(ring0 + ring1 + [Vector3(0, 0, tip)])
		return MeshKit.hull_mesh(pts))
	var steel := mat
	var gold := material_for(load("res://data/materials/gold.tres"))
	var leather := material_for(load("res://data/materials/wood.tres"), Color(0.55, 0.32, 0.22))
	out.visuals.append(_mi(blade, steel))
	var guard := _cached_mesh("sword_guard", func():
		var b := BoxMesh.new()
		b.size = Vector3(0.17, 0.026, 0.03)
		return b)
	var grip := _cached_mesh("sword_grip", func():
		var c := CylinderMesh.new()
		c.top_radius = 0.016
		c.bottom_radius = 0.016
		c.height = 0.12
		c.radial_segments = 10
		return c)
	var pommel := _cached_mesh("sword_pommel", func():
		var sp := SphereMesh.new()
		sp.radius = 0.026
		sp.height = 0.052
		sp.radial_segments = 12
		sp.rings = 6
		return sp)
	out.visuals.append(_mi(guard, gold, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.025))))
	out.visuals.append(_mi(grip, leather, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.05))))
	out.visuals.append(_mi(pommel, gold, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.125))))
	out.shapes.append(_cs(_cached_shape("sword_blade_" + key, func(): return _box(Vector3(0.052 * s.x, 0.016 * s.y, blade_len + 0.05))), Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.04 - (blade_len + 0.05) * 0.5))))
	out.shapes.append(_cs(_cached_shape("sword_guard", func(): return _box(Vector3(0.17, 0.026, 0.03))), Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.025))))
	out.shapes.append(_cs(_cached_shape("sword_grip", func(): return _box(Vector3(0.034, 0.034, 0.2))), Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.06))))
	# Balanced like a real sword: the centre of mass sits a hand's width in front of the guard.
	out.com = Vector3(0, 0, -0.13 * s.z)


## The dragon's key, lying flat: a bow disc (r 7 cm) toward +Z, the shaft along Z, the bit toward +X at the -Z end.
## Its look is the kit piece t_key; the weight sits in the bow.
static func _key(s: Vector3, key: String, out: Dictionary) -> void:
	var bow := CylinderShape3D.new()
	bow.radius = 0.07 * s.x
	bow.height = 0.026 * s.y
	out.shapes.append(_cs(_cached_shape("key_bow_" + key, func(): return bow), Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.15 * s.z))))
	out.shapes.append(_cs(_cached_shape("key_shaft_" + key, func(): return _box(Vector3(0.026 * s.x, 0.026 * s.y, 0.3 * s.z))), Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.055 * s.z))))
	out.shapes.append(_cs(_cached_shape("key_bit_" + key, func(): return _box(Vector3(0.08 * s.x, 0.014 * s.y, 0.05 * s.z))), Transform3D(Basis.IDENTITY, Vector3(0.05 * s.x, 0, -0.172 * s.z))))
	out.com = Vector3(0, 0, 0.07 * s.z)


static func _tray(d: TreasureData, s: Vector3, key: String, mat: Material, out: Dictionary) -> void:
	var w := 0.5 * s.x
	var dp := 0.34 * s.z
	var t := 0.014 * s.y
	var rim_h := 0.032 * s.y
	var rim_t := 0.012
	var parts := [
		[Vector3(w, t, dp), Vector3(0, t * 0.5, 0)],
		[Vector3(w, rim_h, rim_t), Vector3(0, t + rim_h * 0.5 - 0.004, dp * 0.5 - rim_t * 0.5)],
		[Vector3(w, rim_h, rim_t), Vector3(0, t + rim_h * 0.5 - 0.004, -dp * 0.5 + rim_t * 0.5)],
		[Vector3(rim_t, rim_h, dp), Vector3(w * 0.5 - rim_t * 0.5, t + rim_h * 0.5 - 0.004, 0)],
		[Vector3(rim_t, rim_h, dp), Vector3(-w * 0.5 + rim_t * 0.5, t + rim_h * 0.5 - 0.004, 0)],
	]
	for i in parts.size():
		var size: Vector3 = parts[i][0]
		var pos: Vector3 = parts[i][1]
		var mesh := _cached_mesh("tray_%d_%s" % [i, key], func():
			var b := BoxMesh.new()
			b.size = size
			return b)
		out.visuals.append(_mi(mesh, mat, Transform3D(Basis.IDENTITY, pos)))
		out.shapes.append(_cs(_cached_shape("tray_%d_%s" % [i, key], func(): return _box(size)), Transform3D(Basis.IDENTITY, pos)))
	out.com = Vector3(0, t * 0.6, 0)
