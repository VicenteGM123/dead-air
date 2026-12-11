class_name Kit
## Meshes of the Blender kits (assets/models/*.glb), by object name, with MatLib materials applied. One GLB holds
## many pieces; each piece is loaded once and shared (MeshInstance3D and MultiMesh alike).

static var _meshes := {}
static var _loaded := {}


## The mesh of piece `piece` in kit `kit` (e.g. Kit.mesh("arch", "pillar")).
static func mesh(kit: String, piece: String) -> Mesh:
	_load(kit)
	var key := kit + "/" + piece
	if not _meshes.has(key):
		push_error("Kit: no piece '%s'" % key)
		return BoxMesh.new()
	return _meshes[key]


static func has(kit: String, piece: String) -> bool:
	_load(kit)
	return _meshes.has(kit + "/" + piece)


static func pieces(kit: String) -> Array:
	_load(kit)
	var out := []
	for k: String in _meshes:
		if k.begins_with(kit + "/"):
			out.append(k.substr(kit.length() + 1))
	return out


## A MeshInstance3D of a piece (no collision).
static func instance(kit: String, piece: String, xf := Transform3D.IDENTITY, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(kit, piece)
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _load(kit: String) -> void:
	if _loaded.has(kit):
		return
	_loaded[kit] = true
	var ps: PackedScene = load("res://assets/models/%s.glb" % kit)
	if ps == null:
		push_error("Kit: cannot load %s.glb" % kit)
		return
	var root := ps.instantiate()
	_collect(kit, root)
	root.free()


static func _collect(kit: String, n: Node) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var m: Mesh = (n as MeshInstance3D).mesh
		for i in m.get_surface_count():
			var old := m.surface_get_material(i)
			var mat_name := old.resource_name if old else "stone"
			m.surface_set_material(i, MatLib.get_mat(mat_name))
		_meshes[kit + "/" + String(n.name)] = m
	for c in n.get_children():
		_collect(kit, c)
