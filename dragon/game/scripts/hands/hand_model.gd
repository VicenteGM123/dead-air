class_name HandModel
extends Node3D
## The dwarf's hand: a gauntlet with four short fat fingers and a thumb on hinges (meshes from the props kit).
## Local frame: fingers point along -Z, the back of the hand faces +Y (palm faces -Y), the thumb is on the inner
## side (+X for the left hand, -X for the right). `curl` 0 = open, 1 = closed around something.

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
	var side := 1.0 if _left else -1.0
	# Dwarven gauntlets from the props kit (dragon/blender/build_props.py, g_*): leather glove, steel plates,
	# gilded trim. The fingers are separate pieces on hinges so the hand can close around what it holds.
	add_child(Kit.instance("props", "g_palm"))
	add_child(Kit.instance("props", "g_cuff"))
	for i in 4:
		var pivot := Node3D.new()
		var x := (-0.03 + i * 0.02) * side
		pivot.position = Vector3(x, 0.0, -0.042)
		add_child(pivot)
		var length_scale := 0.85 if i == 3 else (1.0 if i != 1 else 1.08)
		var f := Kit.instance("props", "g_finger")
		f.scale = Vector3(1.0, 1.0, length_scale)
		pivot.add_child(f)
		_fingers.append(pivot)
	# Thumb on the inner side, angled forward.
	_thumb = Node3D.new()
	_thumb.position = Vector3(0.042 * side, -0.006, -0.005)
	add_child(_thumb)
	_thumb.add_child(Kit.instance("props", "g_thumb"))
	_apply_pose()


func _apply_pose() -> void:
	if _thumb == null:
		return
	var side := 1.0 if _left else -1.0
	for i in _fingers.size():
		_fingers[i].rotation = Vector3(-curl * deg_to_rad(80.0 + i * 4.0), 0.0, 0.0)
	_thumb.rotation = Vector3(-curl * 0.5, side * (0.55 - curl * 0.45), side * curl * 0.5)
