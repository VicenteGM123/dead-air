class_name Gate
extends Node3D
## The dungeon's way out: an iron gate chained shut with the dragon's padlock. Touching the padlock with the
## dragon's key (any treasure whose data opens_gate) springs it: the shackle swings open, chain and padlock drop, the
## gate swings out into the passage and daylight comes in. Walking out through it wins the run (Run.escape()).
##
## The gate is hinged on its left post; its leaf is an AnimatableBody3D, so whatever leans on it is pushed as it opens.

const WIDTH := 1.6
const HEIGHT := 2.2
const OPEN_ANGLE := -1.62

var unlocked := false
## Where the padlock hangs (world): the HUD's "locked" note shows near it.
var lock_position := Vector3.ZERO

var _z := 0.0
var _leaf: AnimatableBody3D
var _lock: RigidBody3D
var _shackle: Node3D
var _out_light: OmniLight3D
var _iron: Material


## `z`: the doorway's plane (the dungeon's south wall); the passage is toward +Z.
func build(z: float, iron: Material) -> void:
	_z = z
	_iron = iron
	add_to_group(&"gate")
	_build_leaf()
	_build_lock()
	_build_exit()


func _build_leaf() -> void:
	_leaf = AnimatableBody3D.new()
	_leaf.name = "GateLeaf"
	_leaf.collision_layer = Layers.WORLD
	_leaf.sync_to_physics = true
	_leaf.set_meta(&"surface", load("res://data/materials/iron.tres"))
	_leaf.position = Vector3(-WIDTH * 0.5, 0.0, _z) # the hinge
	add_child(_leaf)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WIDTH, HEIGHT, 0.12)
	cs.shape = box
	cs.position = Vector3(WIDTH * 0.5, HEIGHT * 0.5, 0.0)
	_leaf.add_child(cs)
	var bar := CylinderMesh.new()
	bar.top_radius = 0.022
	bar.bottom_radius = 0.022
	bar.height = HEIGHT
	bar.radial_segments = 8
	for i in 11:
		var m := MeshInstance3D.new()
		m.mesh = bar
		m.material_override = _iron
		m.position = Vector3(0.05 + i * 0.15, HEIGHT * 0.5, 0.0)
		_leaf.add_child(m)
	var rail := BoxMesh.new()
	rail.size = Vector3(WIDTH, 0.06, 0.05)
	for y in [0.35, 1.2, 2.05]:
		var m := MeshInstance3D.new()
		m.mesh = rail
		m.material_override = _iron
		m.position = Vector3(WIDTH * 0.5, y, 0.0)
		_leaf.add_child(m)
	# Spear points along the top.
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = 0.035
	tip.height = 0.12
	tip.radial_segments = 6
	for i in 11:
		var m := MeshInstance3D.new()
		m.mesh = tip
		m.material_override = MatLib.get_mat("gold_trim")
		m.position = Vector3(0.05 + i * 0.15, HEIGHT + 0.03, 0.0)
		_leaf.add_child(m)


func _build_lock() -> void:
	# An eye bolt on the door post; the chain loops through it and around the gate's last bar.
	var post := Vector3(WIDTH * 0.5 + 0.1, 1.15, _z - 0.02)
	var eye := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.025
	tm.outer_radius = 0.04
	eye.mesh = tm
	eye.material_override = _iron
	eye.position = post
	eye.rotation = Vector3(0.0, 0.0, PI * 0.5)
	add_child(eye)
	# The chain and padlock are one body: held up (frozen) until the lock opens, then they drop.
	_lock = RigidBody3D.new()
	_lock.name = "Padlock"
	_lock.collision_layer = Layers.WORLD
	_lock.collision_mask = Layers.WORLD
	_lock.mass = 3.0
	_lock.freeze = true
	_lock.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	_lock.position = Vector3(WIDTH * 0.5 - 0.02, 1.15, _z)
	add_child(_lock)
	_lock.add_child(Kit.instance("props", "gate_chain"))
	var body := Kit.instance("props", "padlock_body")
	body.position = Vector3(0.0, -0.1, -0.05)
	_lock.add_child(body)
	_shackle = Node3D.new()
	_shackle.position = body.position + Vector3(0.045, 0.0, 0.0) # hinge on the right leg
	_lock.add_child(_shackle)
	var sh := Kit.instance("props", "padlock_shackle")
	sh.position = Vector3(-0.045, 0.0, 0.0)
	_shackle.add_child(sh)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.17, 0.19, 0.07)
	cs.shape = box
	cs.position = body.position + Vector3(0.0, -0.095, 0.0)
	_lock.add_child(cs)
	lock_position = _lock.position + Vector3(0.0, -0.2, -0.05) # local here; Level makes it global
	# Where the key has to touch.
	var zone := Area3D.new()
	zone.name = "LockZone"
	zone.collision_layer = Layers.ZONES
	zone.collision_mask = Layers.TREASURE
	zone.monitorable = false
	var zs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.26
	zs.shape = sp
	zone.add_child(zs)
	zone.position = _lock.position + Vector3(0.0, -0.18, -0.08)
	add_child(zone)
	zone.body_entered.connect(_on_lock_touched)


func _build_exit() -> void:
	# A cold light in the passage (the outside); it warms to daylight when the gate opens.
	_out_light = OmniLight3D.new()
	_out_light.light_color = Color(0.55, 0.65, 0.85)
	_out_light.light_energy = 0.9
	_out_light.omni_range = 3.5
	_out_light.position = Vector3(0.0, 1.6, _z + 2.2)
	add_child(_out_light)
	var exit := Area3D.new()
	exit.name = "Exit"
	exit.collision_layer = Layers.ZONES
	exit.collision_mask = Layers.PLAYER
	exit.monitorable = false
	var es := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 2.0, 1.0)
	es.shape = box
	exit.add_child(es)
	exit.position = Vector3(0.0, 1.0, _z + 1.9)
	add_child(exit)
	exit.body_entered.connect(func(b: Node) -> void:
		if unlocked and b is Player:
			Run.escape())


func _on_lock_touched(b: Node) -> void:
	var t := b as Treasure
	if unlocked or t == null or not t.data.opens_gate:
		return
	unlock()


## Springs the padlock and opens the gate.
func unlock() -> void:
	if unlocked:
		return
	unlocked = true
	var at := _lock.global_position
	Sfx.at(&"unlock", at, -2.0)
	var tw := create_tween()
	tw.tween_property(_shackle, "rotation:y", -1.2, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_lock.freeze = false
		_lock.apply_central_impulse(Vector3(0.0, 0.3, -0.6)))
	tw.tween_interval(0.35)
	tw.tween_callback(func() -> void: Sfx.at(&"gate", _leaf.global_position + Vector3(0.8, 1.0, 0.0), -4.0))
	tw.tween_property(_leaf, "rotation:y", OPEN_ANGLE, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var lt := create_tween()
	lt.tween_interval(0.6)
	lt.set_parallel(true)
	lt.tween_property(_out_light, "light_energy", 3.2, 2.5)
	lt.tween_property(_out_light, "light_color", Color(1.0, 0.93, 0.8), 2.5)
	lt.tween_property(_out_light, "omni_range", 6.0, 2.5)
