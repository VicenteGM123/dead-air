class_name HandModel
extends Node3D
## Placeholder dwarf hand: a thick palm, four short fat fingers, a thumb and a leather cuff, built from primitives.
## Local frame: fingers point along -Z, the back of the hand faces +Y (palm faces -Y), the thumb is on the inner
## side (+X for the left hand, -X for the right). `curl` 0 = open, 1 = closed around something.

const SKIN := Color(0.87, 0.63, 0.47)
const CUFF := Color(0.42, 0.27, 0.16)
const NAIL := Color(0.95, 0.8, 0.7)

var curl := 0.0:
	set(value):
		curl = clampf(value, 0.0, 1.0)
		_apply_pose()

var _fingers: Array[Node3D] = []
var _thumb: Node3D
var _left := true


static func create(left: bool) -> HandModel:
	var h := HandModel.new()
	h._left = left
	h._build()
	return h


func _build() -> void:
	var skin := _mat(SKIN, 0.75)
	var cuff := _mat(CUFF, 0.85)
	var side := 1.0 if _left else -1.0
	# Palm: a squashed sphere reads rounder and chunkier than a box.
	var palm := MeshInstance3D.new()
	var pm := SphereMesh.new()
	pm.radius = 0.05
	pm.height = 0.1
	pm.radial_segments = 16
	pm.rings = 8
	palm.mesh = pm
	palm.material_override = skin
	palm.scale = Vector3(1.0, 0.45, 1.05)
	add_child(palm)
	# Fingers: short fat capsules hinged at the front edge of the palm.
	var finger_mesh := CapsuleMesh.new()
	finger_mesh.radius = 0.0125
	finger_mesh.height = 0.055
	finger_mesh.radial_segments = 10
	finger_mesh.rings = 3
	for i in 4:
		var pivot := Node3D.new()
		var x := (-0.03 + i * 0.02) * side
		pivot.position = Vector3(x, 0.0, -0.042)
		add_child(pivot)
		var f := MeshInstance3D.new()
		f.mesh = finger_mesh
		f.material_override = skin
		f.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		var length_scale := 0.85 if i == 3 else (1.0 if i != 1 else 1.08)
		f.scale = Vector3(1.0, length_scale, 1.0)
		f.position = Vector3(0.0, 0.0, -0.022 * length_scale)
		pivot.add_child(f)
		_fingers.append(pivot)
	# Thumb on the inner side, angled forward.
	_thumb = Node3D.new()
	_thumb.position = Vector3(0.042 * side, -0.006, -0.005)
	add_child(_thumb)
	var t := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.014
	tm.height = 0.05
	t.mesh = tm
	t.material_override = skin
	t.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	t.position = Vector3(0.0, 0.0, -0.02)
	_thumb.add_child(t)
	# Leather cuff around the wrist.
	var c := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.041
	cm.bottom_radius = 0.045
	cm.height = 0.05
	cm.radial_segments = 14
	c.mesh = cm
	c.material_override = cuff
	c.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	c.scale = Vector3(1.0, 1.0, 0.62)
	c.position = Vector3(0.0, 0.0, 0.058)
	add_child(c)
	for n in find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_apply_pose()


func _apply_pose() -> void:
	if _thumb == null:
		return
	var side := 1.0 if _left else -1.0
	for i in _fingers.size():
		_fingers[i].rotation = Vector3(-curl * deg_to_rad(80.0 + i * 4.0), 0.0, 0.0)
	_thumb.rotation = Vector3(-curl * 0.5, side * (0.55 - curl * 0.45), side * curl * 0.5)


static func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m
