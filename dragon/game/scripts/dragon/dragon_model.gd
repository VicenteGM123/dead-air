class_name DragonModel
extends Node3D
## Placeholder dragon built from primitives: big, round and soft (it should read as adorable while asleep), curled
## on its hoard with the head resting between the front paws, facing -X. Exposes the pivots Dragon animates and
## builds its static collision (group "dragon", layer DRAGON).

const HIDE := Color(0.24, 0.47, 0.44)
const HIDE_DARK := Color(0.16, 0.33, 0.33)
const BELLY := Color(0.9, 0.79, 0.58)
const IVORY := Color(0.94, 0.89, 0.77)
const EYE_WHITE := Color(0.97, 0.94, 0.84)
const IRIS := Color(1.0, 0.62, 0.12)

var body_pivot: Node3D
var neck_pivot: Node3D
var head_pivot: Node3D
var eyelids: Array[Node3D] = []
var irises: Array[Node3D] = []
var tail: Array[Node3D] = []
var tail_rest: Array[Vector3] = []
var nostrils: Array[Node3D] = []
var collider: StaticBody3D

var _hide: StandardMaterial3D
var _dark: StandardMaterial3D
var _belly: StandardMaterial3D
var _ivory: StandardMaterial3D


func build() -> void:
	_hide = _mat(HIDE, 0.6)
	_dark = _mat(HIDE_DARK, 0.65)
	_belly = _mat(BELLY, 0.75)
	_ivory = _mat(IVORY, 0.5)
	collider = StaticBody3D.new()
	collider.name = "DragonBody"
	collider.collision_layer = Layers.DRAGON
	collider.collision_mask = 0
	collider.add_to_group(&"dragon")
	collider.set_meta(&"surface", load("res://data/materials/dragon_hide.tres"))
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	collider.physics_material_override = pm
	add_child(collider)

	# Body (breathes: Dragon scales body_pivot).
	body_pivot = Node3D.new()
	body_pivot.position = Vector3(0.2, 0.05, 0.0)
	add_child(body_pivot)
	_ellipsoid(body_pivot, Vector3(0.0, 0.8, 0.0), Vector3(2.0, 0.95, 1.35), _hide)
	_ellipsoid(body_pivot, Vector3(-0.25, 0.58, 0.42), Vector3(1.65, 0.62, 1.0), _belly)
	for s in [-1.0, 1.0]:
		var wing := _ellipsoid(body_pivot, Vector3(0.45, 1.5, 0.5 * s), Vector3(1.35, 0.16, 0.75), _dark)
		wing.rotation = Vector3(0.28 * s, 0.0, -0.12)
		var bone := _capsule(body_pivot, Vector3(-0.2, 1.62, 0.62 * s), 0.07, 1.5, _hide)
		bone.rotation = Vector3(0.0, 0.0, PI * 0.5 - 0.15)
	for i in 7:
		var t := i / 6.0
		var spike := _cone(body_pivot, Vector3(lerpf(-1.4, 1.85, t), lerpf(1.68, 1.28, t) + sin(t * PI) * 0.1, 0.0), 0.11 - t * 0.04, 0.24 - t * 0.08, _ivory)
		spike.rotation = Vector3(0.0, 0.0, -0.35)
	_hull_shape(Vector3(0.2, 0.85, 0.0), Vector3(2.0, 0.95, 1.35))

	# Legs.
	for s in [-1.0, 1.0]:
		_ellipsoid(self, Vector3(1.15, 0.55, 0.95 * s), Vector3(0.75, 0.58, 0.5), _hide)
		var foot := _capsule(self, Vector3(0.75, 0.16, 1.2 * s), 0.17, 0.62, _hide)
		foot.rotation = Vector3(0.0, 0.0, PI * 0.5)
		var fore := _capsule(self, Vector3(-2.05, 0.2, 0.62 * s), 0.18, 0.95, _hide)
		fore.rotation = Vector3(0.0, 0.25 * s, PI * 0.5)
		var paw := _ellipsoid(self, Vector3(-2.62, 0.14, 0.72 * s), Vector3(0.24, 0.14, 0.24), _hide)
		for c in 3:
			var claw := _cone(self, Vector3(-2.84, 0.1, 0.72 * s + (c - 1) * 0.1), 0.035, 0.1, _ivory)
			claw.rotation = Vector3(0.0, 0.0, PI * 0.5)
		_capsule_shape(Vector3(-2.2, 0.2, 0.65 * s), 0.2, 1.1, Basis(Vector3.FORWARD, PI * 0.5))
		_capsule_shape(Vector3(1.0, 0.45, 1.0 * s), 0.45, 1.2, Basis(Vector3.FORWARD, PI * 0.5))

	# Neck and head (Dragon lifts / turns neck_pivot).
	neck_pivot = Node3D.new()
	neck_pivot.position = Vector3(-1.55, 1.0, 0.05)
	add_child(neck_pivot)
	var neck := _capsule(neck_pivot, Vector3(-0.6, -0.22, 0.0), 0.36, 1.5, _hide)
	neck.rotation = Vector3(0.0, 0.0, PI * 0.5 + 0.35)
	head_pivot = Node3D.new()
	head_pivot.position = Vector3(-1.25, -0.48, 0.12)
	neck_pivot.add_child(head_pivot)
	_ellipsoid(head_pivot, Vector3.ZERO, Vector3(0.62, 0.42, 0.5), _hide)
	_ellipsoid(head_pivot, Vector3(-0.48, -0.1, 0.0), Vector3(0.46, 0.27, 0.37), _hide)
	_ellipsoid(head_pivot, Vector3(-0.46, -0.2, 0.0), Vector3(0.4, 0.12, 0.3), _belly)
	for s in [-1.0, 1.0]:
		var nos := _ellipsoid(head_pivot, Vector3(-0.88, 0.02, 0.12 * s), Vector3(0.05, 0.035, 0.04), _mat(Color(0.08, 0.12, 0.12), 0.8))
		nostrils.append(nos)
		var horn := _cone(head_pivot, Vector3(0.32, 0.32, 0.24 * s), 0.08, 0.42, _ivory)
		horn.rotation = Vector3(-0.35 * s, 0.0, -1.1)
		var frill := _cone(head_pivot, Vector3(0.15, 0.18, 0.46 * s), 0.12, 0.3, _dark)
		frill.rotation = Vector3(-1.2 * s, 0.0, -0.4)
		# Eye: white ball, amber iris with a slit, and a lid that covers it while asleep.
		var eye_pos := Vector3(-0.2, 0.17, 0.31 * s)
		_ellipsoid(head_pivot, eye_pos, Vector3(0.115, 0.115, 0.115), _mat(EYE_WHITE, 0.25))
		var iris := Node3D.new()
		iris.position = eye_pos
		head_pivot.add_child(iris)
		var iris_m := _mat(IRIS, 0.3)
		iris_m.emission_enabled = true
		iris_m.emission = IRIS * 0.35
		_ellipsoid(iris, Vector3(-0.065, 0.0, 0.05 * s), Vector3(0.06, 0.07, 0.04), iris_m)
		_ellipsoid(iris, Vector3(-0.1, 0.0, 0.07 * s), Vector3(0.012, 0.055, 0.02), _mat(Color(0.05, 0.03, 0.02), 0.5))
		irises.append(iris)
		var lid := Node3D.new()
		lid.position = eye_pos
		head_pivot.add_child(lid)
		_ellipsoid(lid, Vector3.ZERO, Vector3(0.128, 0.128, 0.128), _hide)
		eyelids.append(lid)
	# Head collision is static at the resting pose (the head only lifts once the dragon is awake).
	_hull_shape(neck_pivot.position + head_pivot.position + Vector3(-0.2, 0.0, 0.0), Vector3(0.95, 0.45, 0.5))
	_capsule_shape(neck_pivot.position + Vector3(-0.6, -0.22, 0.0), 0.36, 1.5, Basis(Vector3.FORWARD, PI * 0.5 + 0.35))

	# Tail curling around the body toward the front.
	var n := 10
	for i in n:
		var t := i / float(n - 1)
		var ang := lerpf(-0.15, PI * 1.12, t)
		var rad := lerpf(2.05, 2.5, t)
		var p := Vector3(0.4 + cos(ang) * rad, lerpf(0.55, 0.15, t), sin(ang) * rad * 0.9)
		var r := lerpf(0.42, 0.1, t)
		var seg := Node3D.new()
		seg.position = p
		add_child(seg)
		_ellipsoid(seg, Vector3.ZERO, Vector3(r * 1.25, r, r * 1.25), _hide)
		if i % 2 == 1 and i < n - 1:
			_cone(seg, Vector3(0, r * 0.9, 0), r * 0.35, r * 0.6, _ivory)
		tail.append(seg)
		tail_rest.append(p)
		_sphere_shape(p, r * 0.95)
	var spade := _cone(tail[n - 1], Vector3(-0.12, 0.0, 0.08), 0.16, 0.3, _dark)
	spade.rotation = Vector3(0.0, 0.0, PI * 0.5)
	spade.scale = Vector3(1.0, 1.0, 0.35)


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _ellipsoid(parent: Node3D, pos: Vector3, radii: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	m.mesh = sm
	m.material_override = mat
	m.position = pos
	m.scale = radii
	parent.add_child(m)
	return m


func _capsule(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	cm.radial_segments = 16
	cm.rings = 6
	m.mesh = cm
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


func _cone(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 10
	m.mesh = cm
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


func _hull_shape(center: Vector3, radii: Vector3) -> void:
	var pts := PackedVector3Array()
	for i in 8:
		var lat := lerpf(-PI * 0.5, PI * 0.5, i / 7.0)
		for j in 12:
			var lon := TAU * j / 12.0
			pts.append(Vector3(cos(lat) * cos(lon) * radii.x, sin(lat) * radii.y, cos(lat) * sin(lon) * radii.z))
	var s := ConvexPolygonShape3D.new()
	s.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = s
	cs.position = center
	collider.add_child(cs)


func _capsule_shape(center: Vector3, radius: float, height: float, b: Basis) -> void:
	var s := CapsuleShape3D.new()
	s.radius = radius
	s.height = height
	var cs := CollisionShape3D.new()
	cs.shape = s
	cs.transform = Transform3D(b, center)
	collider.add_child(cs)


func _sphere_shape(center: Vector3, radius: float) -> void:
	var s := SphereShape3D.new()
	s.radius = radius
	var cs := CollisionShape3D.new()
	cs.shape = s
	cs.position = center
	collider.add_child(cs)
