extends Node
## Headless gameplay tests. A bot drives the real controls (aims the view, holds the hand buttons through
## HandsController.debug_buttons, walks through Player.debug_move) and measures what the physics does.
##
##   godot --headless --path dragon/game --fixed-fps 60 -- seed=1 test=<name>
## Names: settle, idle, gold, key, hold, heavy, park, wall, tray, extract, pinned, noise, quiet, carry, escape, lose, perf
## (tools/run_tests.sh runs them all). Each test prints "TEST <name> PASS|FAIL key=value ..." and quits with exit code 0 / 1.

var main: Node
var test := ""
var _failed := false
var _notes: Array[String] = []


func _ready() -> void:
	test = Run.args.get("test", "")
	process_physics_priority = -50
	_run.call_deferred()


func _run() -> void:
	while Run.phase != Run.Phase.PLAYING:
		await get_tree().physics_frame
	await _wait(0.2)
	if has_method("_t_" + test):
		await call("_t_" + test)
	else:
		_fail("unknown test")
	if Run.args.get("test", "") == "lose_after" and test == "lose" and not _failed and Run.phase == Run.Phase.LOST:
		return # restarting: the reloaded scene's runner finishes the test
	print("TEST %s %s %s" % [test, "FAIL" if _failed else "PASS", " ".join(_notes)])
	get_tree().quit(1 if _failed else 0)


# --- helpers -------------------------------------------------------------------------------------------------

func _wait(seconds: float) -> void:
	var frames := int(round(seconds * Engine.physics_ticks_per_second))
	for i in frames:
		await get_tree().physics_frame


func _note(k: String, v) -> void:
	_notes.append("%s=%s" % [k, ("%.3f" % v) if v is float else str(v)])


func _check(cond: bool, what: String) -> void:
	if not cond:
		_failed = true
		_notes.append("FAILED(" + what + ")")


func _fail(what: String) -> void:
	_check(false, what)


func _deafen() -> void:
	var d: Dragon = main.dragon
	d.config = d.config.duplicate()
	d.config.alert_gain = 0.0


func _hands() -> HandsController:
	return main.hands


func _player() -> Player:
	return main.player


func _cam() -> PlayerCamera:
	return main.cam


func _place(pos: Vector3, look: Vector3) -> void:
	var p := _player()
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	_cam().look_at_point(look)


func _find(id: String, near := Vector3.ZERO) -> Treasure:
	var best: Treasure = null
	var bd := INF
	for t in get_tree().get_nodes_in_group(&"treasure"):
		var tt := t as Treasure
		if tt.data.id == StringName(id) and not tt.sold:
			var d := tt.global_position.distance_to(near)
			if d < bd:
				bd = d
				best = tt
	return best


func _spawn(id: String, pos: Vector3, basis := Basis.IDENTITY) -> Treasure:
	var t := TreasureFactory.create(load("res://data/treasures/%s.tres" % id))
	t.transform = Transform3D(basis, pos)
	main.layout.add_child(t)
	return t


func _press(side: String, down: bool) -> void:
	_hands().debug_buttons[StringName("grab_" + side)] = down


## Aims at `point` and presses a hand; returns true if it grabbed `expect` (or anything if null).
func _grab_at(side: String, point: Vector3, expect: Object = null) -> bool:
	_cam().look_at_point(point)
	await get_tree().physics_frame
	_press(side, true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var h: Hand = _hands().left if side == "left" else _hands().right
	return h.is_gripping() and (expect == null or h.body == expect)


## Moves the view smoothly to look at a point over `seconds`.
func _turn_to(point: Vector3, seconds: float) -> void:
	var c := _cam()
	var y0 := c.yaw
	var p0 := c.pitch
	c.look_at_point(point)
	var y1 := y0 + wrapf(c.yaw - y0, -PI, PI)
	var p1 := c.pitch
	var frames := maxi(1, int(seconds * 60.0))
	for i in frames:
		var t := float(i + 1) / frames
		t = t * t * (3.0 - 2.0 * t)
		c.yaw = lerpf(y0, y1, t)
		c.pitch = lerpf(p0, p1, t)
		await get_tree().physics_frame


func _pitch_by(delta: float, seconds: float) -> void:
	var c := _cam()
	var p0 := c.pitch
	var frames := maxi(1, int(seconds * 60.0))
	for i in frames:
		c.pitch = p0 + delta * float(i + 1) / frames
		await get_tree().physics_frame


## Walks to a point on the floor (bot steering), up to `timeout` seconds. Keeps the current pitch. With `turn`
## the bot turns toward where it walks (at most 3 rad/s, like a calm player); without it, it strafes / backs up
## keeping the view where it is.
func _walk_to(target: Vector3, timeout := 20.0, crouch := false, turn := true) -> bool:
	var p := _player()
	p.debug_crouch = crouch
	var t := 0.0
	while t < timeout:
		var to := target - p.global_position
		to.y = 0.0
		if to.length() < 0.25:
			break
		var c := _cam()
		if turn:
			var want := atan2(-to.x, -to.z)
			c.yaw += clampf(wrapf(want - c.yaw, -PI, PI), -3.0 / 60.0, 3.0 / 60.0)
			var off := absf(wrapf(want - c.yaw, -PI, PI))
			p.debug_move = Vector2(0.0, -1.0) if off < 0.6 else Vector2(0.0, -0.2)
		else:
			var local := c.yaw_basis().inverse() * to.normalized()
			p.debug_move = Vector2(local.x, local.z)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	p.debug_move = Vector2.ZERO
	p.debug_crouch = false
	await _wait(0.3)
	return Vector2(target.x - p.global_position.x, target.z - p.global_position.z).length() < 0.4


func _alert() -> float:
	return (main.dragon as Dragon).alert


# --- tests ---------------------------------------------------------------------------------------------------

## Nothing touched for 5 s: the piles stay asleep, nothing falls through the floor, the dragon hears nothing.
func _t_settle() -> void:
	var heard := [0]
	(main.dragon as Dragon).heard.connect(func(_e, p: float, _d: float) -> void:
		if p > 0.0:
			heard[0] += 1)
	await _wait(5.0)
	var awake := 0
	var lost := 0
	var maxv := 0.0
	for t in get_tree().get_nodes_in_group(&"treasure"):
		var b := t as RigidBody3D
		if not b.sleeping:
			awake += 1
		maxv = maxf(maxv, b.linear_velocity.length())
		var gp := b.global_position
		if gp.y < _ground(gp) - 0.5 or absf(gp.x) > 16.0 or gp.z < -54.0 or gp.z > 8.0:
			lost += 1
			_notes.append("\n   lost %s at %s (ground %.2f)" % [(t as Treasure).data.id, gp.snapped(Vector3.ONE * 0.01), _ground(gp)])
	# Pieces that moved far from where the layout put them = a pile that collapsed while settling.
	var moved: Array[String] = []
	for t in main.layout.spawned:
		if is_instance_valid(t) and t.has_meta(&"spawn_pos"):
			var d: float = t.global_position.distance_to(t.get_meta(&"spawn_pos"))
			if d > 0.08:
				moved.append("%s:%.2f@%s" % [t.data.id, d, (t.get_meta(&"spawn_pos") as Vector3).snapped(Vector3.ONE * 0.1)])
	_note("moved_far", ",".join(moved) if not moved.is_empty() else "none")
	_check(moved.size() <= 4, "piles hold their shape")
	_note("treasures", get_tree().get_nodes_in_group(&"treasure").size())
	_note("awake", awake)
	_note("max_speed", maxv)
	_note("noises_heard", heard[0])
	_note("alert", _alert())
	_check(lost == 0, "nothing lost")
	_check(awake <= 3, "piles asleep")
	_check(_alert() == 0.0, "silent start")


## One hand lifts a goblet and holds it still: it must follow without jitter.
func _t_hold() -> void:
	_deafen()
	var g := _find("goblet", Vector3(-0.6, 0.0, -9.0))
	_place(g.global_position + Vector3(0.0, 0.0, 1.0), g.global_position)
	await _wait(0.3)
	var y0 := g.global_position.y
	_check(await _grab_at("left", g.global_position + Vector3(0, 0.15, 0), g), "grabbed goblet")
	await _pitch_by(0.35, 0.6)
	await _wait(0.8)
	var samples: Array[Vector3] = []
	var rots: Array[Basis] = []
	for i in 90:
		await get_tree().physics_frame
		samples.append(g.global_position)
		rots.append(g.global_transform.basis)
	var mean := Vector3.ZERO
	for s in samples:
		mean += s
	mean /= samples.size()
	var dev := 0.0
	for s in samples:
		dev = maxf(dev, s.distance_to(mean))
	var rot_dev := 0.0
	for r in rots:
		rot_dev = maxf(rot_dev, r.get_rotation_quaternion().angle_to(rots[0].get_rotation_quaternion()))
	var h := _hands().left
	_note("lift", mean.y - y0)
	_note("jitter_mm", dev * 1000.0)
	_note("wobble_deg", rad_to_deg(rot_dev))
	_note("target_err_cm", h.grip_point_world().distance_to(h.target_pos) * 100.0)
	_note("strain", h.strain)
	_note("upright_deg", rad_to_deg(g.global_transform.basis.y.angle_to(Vector3.UP)))
	_check(mean.y - y0 > 0.2, "lifted")
	_check(dev < 0.002, "no jitter")
	_check(rot_dev < deg_to_rad(1.0), "no wobble")
	# Turning the view quickly: it follows and stays upright (yaw-only orientation).
	await _turn_to(g.global_position + Vector3(2.0, 0.0, 0.0), 0.5)
	await _wait(0.5)
	_note("upright_after_turn_deg", rad_to_deg(g.global_transform.basis.y.angle_to(Vector3.UP)))
	_check(h.is_gripping(), "still held after turning")


## The chest (18 kg): one hand cannot lift it clear; two hands can.
func _t_heavy() -> void:
	_deafen()
	var chest := _spawn("chest", Vector3(0.0, 0.0, -10.0))
	_place(Vector3(0.0, 0.0, -9.0), chest.global_position)
	await _wait(1.0)
	var top := chest.global_position + Vector3(0.0, 0.42, 0.0)
	_check(await _grab_at("left", top + Vector3(0.0, 0.0, 0.1), chest), "one-hand grab")
	var max_strain := 0.0
	var max_lift := 0.0
	var frames := 0
	for i in 140:
		if i < 50:
			_cam().pitch += 0.01
		await get_tree().physics_frame
		max_strain = maxf(max_strain, _hands().left.strain)
		max_lift = maxf(max_lift, chest.global_position.y)
		if _hands().left.is_gripping():
			frames += 1
	_note("one_hand_lift", max_lift)
	_note("one_hand_strain", max_strain)
	_note("one_hand_held_s", frames / 60.0)
	_press("left", false)
	await _wait(1.5)
	# One hand on the FRONT EDGE of the lid: it can tip the chest up on its back edge (lifting a corner is enough to
	# slide something out from under it).
	var front := chest.global_transform * Vector3(0.0, 0.42, 0.26)
	_place(chest.global_transform * Vector3(0.0, 0.0, 1.0), front)
	await _wait(0.5)
	_check(await _grab_at("left", front, chest), "grab the front edge")
	for i in 60:
		_cam().pitch += 0.008
		await get_tree().physics_frame
	await _wait(0.5)
	var tilt := rad_to_deg(chest.global_transform.basis.y.angle_to(Vector3.UP))
	_note("edge_tilt_deg", tilt)
	_note("edge_strain", _hands().left.strain)
	_check(tilt > 8.0, "one hand tips the chest by an edge")
	_press("left", false)
	await _wait(2.0)
	_place(Vector3(0.0, 0.0, -9.0), chest.global_position)
	await _wait(0.3)
	# Two hands on the two ends of the lid.
	var c := chest.global_position
	var xa := chest.global_transform.basis.x
	_check(await _grab_at("left", c + Vector3(0, 0.36, 0) - xa * 0.2, chest), "left on chest")
	_check(await _grab_at("right", c + Vector3(0, 0.36, 0) + xa * 0.2, chest), "right on chest")
	_cam().look_at_point(c + Vector3(0, 0.36, 0))
	await _pitch_by(0.5, 1.0)
	await _wait(1.5)
	var two_lift := chest.global_position.y
	_note("two_hand_lift", two_lift)
	_note("left_mode", Hand.Mode.keys()[_hands().left.mode])
	_note("right_mode", Hand.Mode.keys()[_hands().right.mode])
	_check(max_lift < 0.15, "one hand cannot lift it clear")
	_check(two_lift > 0.2, "two hands lift it")
	_check(_hands().left.is_gripping() and _hands().right.is_gripping(), "both still holding")


## Parking: the left hand holds a goblet up; the right hand grabs another while the view moves; the left goblet
## stays where it was.
func _t_park() -> void:
	_deafen()
	var a := _spawn("goblet", Vector3(-0.3, 0.0, -10.0))
	var b := _spawn("goblet", Vector3(0.5, 0.0, -10.2))
	_place(Vector3(0.0, 0.0, -9.0), a.global_position)
	await _wait(1.0)
	_check(await _grab_at("left", a.global_position + Vector3(0, 0.15, 0), a), "left grabs A")
	await _pitch_by(0.3, 0.5)
	await _wait(0.5)
	var held_pos := a.global_position
	# Pressing the right button first parks the left hand; the right one reaches while the view turns to B and
	# grabs it as the crosshair passes over it.
	_press("right", true)
	await get_tree().physics_frame
	_note("left_mode", Hand.Mode.keys()[_hands().left.mode])
	_note("right_mode", Hand.Mode.keys()[_hands().right.mode])
	await _turn_to(b.global_position + Vector3(0, 0.12, 0), 0.6)
	await _wait(0.1)
	_check(_hands().right.body == b, "right grabs B while reaching")
	_check(_hands().left.mode == Hand.Mode.PARKED, "left parked")
	await _pitch_by(0.3, 0.5)
	await _wait(0.6)
	var drift := a.global_position.distance_to(held_pos)
	_note("parked_drift_cm", drift * 100.0)
	_note("b_lift", b.global_position.y)
	_check(drift < 0.03, "parked hand holds still")
	_check(b.global_position.y > 0.15, "right lifted B")
	# Release right: the left takes the view back without a jump.
	var before := a.global_position
	_press("right", false)
	await _wait(0.5)
	_note("left_mode_after", Hand.Mode.keys()[_hands().left.mode])
	_note("jump_cm", a.global_position.distance_to(before) * 100.0)
	_check(_hands().left.mode == Hand.Mode.ACTIVE, "left active again")
	_check(a.global_position.distance_to(before) < 0.03, "no jump")


## Pushing a held ingot into a wall: it stops against it, never passes through.
func _t_wall() -> void:
	_deafen()
	var ing := _spawn("ingot", Vector3(-3.0, 0.0225, 4.0))
	_place(Vector3(-2.2, 0.0, 4.0), ing.global_position)
	await _wait(0.6)
	_check(await _grab_at("right", ing.global_position + Vector3(0, 0.02, 0), ing), "grab ingot")
	await _pitch_by(0.5, 0.5)
	_cam().yaw = PI * 0.5 # face the west wall (x = -4)
	for i in 30:
		_hands().debug_wheel(0.08)
		await get_tree().physics_frame
	_player().debug_move = Vector2(0.0, -1.0)
	var min_x := 0.0
	var max_v := 0.0
	for i in 150:
		await get_tree().physics_frame
		min_x = minf(min_x, ing.global_position.x)
		max_v = maxf(max_v, ing.linear_velocity.length())
	_player().debug_move = Vector2.ZERO
	_note("min_x", min_x)
	_note("max_speed", max_v)
	_note("held", _hands().right.is_gripping())
	_check(min_x > -4.0, "never inside the wall")
	_check(max_v < 6.0, "no explosion")


## A tray with coins carried with two hands over 3 m.
func _t_tray() -> void:
	_deafen()
	var tray := _spawn("tray", Vector3(0.0, 0.0, -10.5))
	var coins: Array[Treasure] = []
	for i in 8:
		coins.append(_spawn("coin", Vector3(-0.12 + (i % 4) * 0.08, 0.03, -10.55 + (i / 4) * 0.1)))
	_place(Vector3(0.0, 0.0, -9.75), tray.global_position)
	await _wait(1.5)
	var c := tray.global_position
	_check(await _grab_at("left", c + Vector3(-0.235, 0.04, 0.0), tray), "left on rim")
	_check(await _grab_at("right", c + Vector3(0.235, 0.04, 0.0), tray), "right on rim")
	_cam().look_at_point(c)
	await _pitch_by(0.25, 0.8)
	await _wait(0.5)
	var on0 := _count_on(tray, coins)
	await _walk_to(Vector3(0.0, 0.0, -6.8), 8.0, false, false)
	await _wait(0.5)
	var on1 := _count_on(tray, coins)
	_note("coins_on_tray_start", on0)
	_note("coins_on_tray_after_3m", on1)
	_note("tray_tilt_deg", rad_to_deg(tray.global_transform.basis.y.angle_to(Vector3.UP)))
	_check(on1 >= 6, "most coins stay on a level tray")


func _count_on(tray: Node3D, coins: Array[Treasure]) -> int:
	var n := 0
	for c in coins:
		var l := tray.to_local(c.global_position)
		if absf(l.x) < 0.26 and absf(l.z) < 0.18 and l.y > -0.01 and l.y < 0.1:
			n += 1
	return n


## The success criterion: pull the goblet trapped under the loaded tray, carefully, and count the noise.
func _t_extract() -> void:
	var placement := {}
	for p in main.layout.placements:
		if p.name == &"tray_bridge":
			placement = p
	var origin: Vector3 = placement.position
	var trapped: Treasure = null
	var tray := _find("tray", origin)
	for t in get_tree().get_nodes_in_group(&"treasure"):
		var tt := t as Treasure
		if tt.data.id == &"goblet" and tt.global_position.distance_to(origin) < 0.45 and tt.global_position.y < 0.1:
			trapped = tt
	_check(trapped != null, "found trapped goblet")
	if trapped == null:
		return
	var heard := [0.0, 0]
	(main.dragon as Dragon).heard.connect(func(_e, p: float, d: float) -> void:
		heard[0] += d
		if p > 0.0:
			heard[1] += 1)
	# The base of the goblet sticks out: stand in front of it, crouched.
	var base := trapped.global_transform * Vector3(0.0, 0.01, 0.0)
	var out := (base - origin)
	out.y = 0.0
	out = out.normalized()
	_player().debug_crouch = true
	_place(base + out * 0.75, base)
	await _wait(1.0)
	var tray_y0 := tray.global_position.y
	_check(await _grab_at("right", base, trapped), "grab the goblet base")
	# Pull it straight out: bring it closer with the wheel, slowly.
	for i in 40:
		_hands().debug_wheel(-0.01)
		await _wait(0.05)
	await _wait(0.5)
	var freed := trapped.global_position.distance_to(origin) > 0.4
	_note("goblet_dist_from_pile", trapped.global_position.distance_to(origin))
	_note("tray_moved_cm", absf(tray.global_position.y - tray_y0) * 100.0)
	_note("alert_gained", heard[0])
	_note("noises_heard", heard[1])
	_check(freed, "goblet pulled out")
	_check(_hands().right.is_gripping(), "still holding it")


## The core two-handed move: the chest trap pins a crown under one end of an 18 kg chest. Tip that end up with
## the left hand, park it (press right), turn to the crown, pull it out with the right hand, then lower the chest
## gently and let go. Counts what the dragon heard.
func _t_pinned() -> void:
	var placement := {}
	for p in main.layout.placements:
		if p.name == &"chest_trap":
			placement = p
	var origin: Vector3 = placement.position
	_note("trap_at", origin.snapped(Vector3.ONE * 0.1))
	_note("head_dist", origin.distance_to((main.dragon as Dragon).head_position()))
	var chest := _find("chest", origin)
	var crown := _find("crown", origin)
	_check(chest != null and crown != null and crown.global_position.distance_to(origin) < 0.4, "found the trap")
	if chest == null or crown == null:
		return
	var heard := [0.0, 0]
	(main.dragon as Dragon).heard.connect(func(e: NoiseEvent, p: float, d: float) -> void:
		heard[0] += d
		if p > 0.0:
			heard[1] += 1
		if Run.arg_bool("trace") and d > 0.5:
			print("  NOISE t=%.2f %s %s loud=%.2f heard=%.2f +%.1f" % [Time.get_ticks_msec() / 1000.0, NoiseEvent.kind_name(e.kind), (e.source as Node).name if is_instance_valid(e.source) else "?", e.loudness, p, d]))
	var cx := chest.global_transform
	var crown0 := crown.global_position
	# Stand at the crown's end of the chest (its -x side), crouched: from there the crown shows under the edge
	# once that end is up.
	var front := -cx.basis.x.normalized()
	_player().debug_crouch = true
	_place(origin + front * 0.9, crown0)
	await _wait(1.0)
	var lid := cx * Vector3(-0.2, 0.47, 0.0)
	_check(await _grab_at("left", lid, chest), "left grabs the chest lid over the crown")
	for i in 80:
		if i < 50:
			_cam().pitch += 0.006
		await get_tree().physics_frame
		if Run.arg_bool("trace") and i % 8 == 0:
			var h := _hands().left
			var st := PhysicsServer3D.body_get_direct_state(chest.get_rid())
			var cs := []
			for c in st.get_contact_count():
				cs.append("%s@%s n=%s" % [str(st.get_contact_collider_object(c).name).left(10), chest.to_local(st.get_contact_local_position(c)).snapped(Vector3.ONE * 0.01), st.get_contact_local_normal(c).snapped(Vector3.ONE * 0.1)])
			var com_w: Vector3 = chest.global_position + st.center_of_mass
			var tq := (h.grip_point_world() - com_w).cross(h.applied_force)
			var ctq := Vector3.ZERO
			var cimp := Vector3.ZERO
			for c in st.get_contact_count():
				var imp: Vector3 = st.get_contact_impulse(c) / get_physics_process_delta_time()
				cimp += imp
				ctq += (st.get_contact_local_position(c) - com_w).cross(imp)
			print("  grip_local=%s contacts=%s hand_torque=%s contact_force=%s contact_torque=%s w=%s" % [chest.to_local(h.grip_point_world()).snapped(Vector3.ONE * 0.01), cs.size(), tq.snapped(Vector3.ONE * 0.1), cimp.snapped(Vector3.ONE * 0.1), ctq.snapped(Vector3.ONE * 0.1), chest.angular_velocity.snapped(Vector3.ONE * 0.01)])
			print("  lift i=%d tilt=%.1f strain=%.2f lin=%.2f F=%s |F|=%.0f grip=%s target=%s chest_v=%s" % [i, rad_to_deg(chest.global_transform.basis.y.angle_to(Vector3.UP)), h.strain, h.lin_load, h.applied_force, h.applied_force.length(), h.grip_point_world(), h.target_pos, chest.linear_velocity])
	var tilt := rad_to_deg(chest.global_transform.basis.y.angle_to(Vector3.UP))
	_note("chest_tilt_deg", tilt)
	_note("left_strain", _hands().left.strain)
	if Run.arg_bool("trace"): print("  PHASE park+reach t=%.2f" % (Time.get_ticks_msec() / 1000.0))
	# Park the left hand, reach with the right one toward the crown.
	_press("right", true)
	await get_tree().physics_frame
	_note("left_mode", Hand.Mode.keys()[_hands().left.mode])
	if Run.arg_bool("trace"):
		_trace_parked(chest)
	await _turn_to(crown.global_position + Vector3(0, 0.05, 0) + front * 0.07, 0.8) # its near rim
	await _wait(0.2)
	if Run.arg_bool("trace"):
		var hit := _hands()._ray()
		print("  ray hits ", hit.get("collider"), " at ", hit.get("position"), "  crown at ", crown.global_position, " chest ", chest)
		print("  right mode ", Hand.Mode.keys()[_hands().right.mode], " body ", _hands().right.body, "  left ", Hand.Mode.keys()[_hands().left.mode], " gap ", _hands().left.grip_point_world().distance_to(_hands().left.target_pos), " strain ", _hands().left.strain)
	_check(_hands().right.body == crown, "right hand got the crown")
	_check(_hands().left.is_gripping() and _hands().left.mode == Hand.Mode.PARKED, "chest still held up, parked")
	if _hands().right.body == crown:
		for i in 45:
			_hands().debug_wheel(-0.01)
			await _wait(0.04)
		await _pitch_by(0.12, 0.4)
		await _wait(0.4)
	var out := crown.global_position.distance_to(crown0)
	_note("crown_moved", out)
	_note("chest_tilt_while_parked_deg", rad_to_deg(chest.global_transform.basis.y.angle_to(Vector3.UP)))
	_check(out > 0.3, "crown pulled out")
	if Run.arg_bool("trace"): print("  PHASE put down t=%.2f" % (Time.get_ticks_msec() / 1000.0))
	# Put the crown down gently, then lower the chest with the left hand and let go.
	for i in 200:
		var h := _hands().right
		if Run.arg_bool("trace") and i % 10 == 0:
			print("  crown down i=%d crown_y=%.3f grip_y=%.3f target_y=%.3f vy=%.3f" % [i, crown.global_position.y, h.grip_point_world().y, h.target_pos.y, crown.linear_velocity.y])
		if h.grip_point_world().y - h.target_pos.y > 0.02:
			break
		_cam().pitch -= 0.005
		await get_tree().physics_frame
	await _wait(0.3)
	_press("right", false)
	await _wait(0.5)
	# The left hand takes the view back from where it is: lower the chest slowly until it rests, then let go.
	# (Without the crown under it, that end now goes all the way down to the floor.) It rests once the hand's
	# target is below the grip: the hand no longer carries it.
	var still := 0
	for i in 300:
		_cam().pitch -= 0.002
		await get_tree().physics_frame
		var h := _hands().left
		still = still + 1 if chest.angular_velocity.length() < 0.02 else 0
		if Run.arg_bool("trace") and i % 3 == 0:
			print("  lower i=%d tilt=%.1f grip_y=%.3f target_y=%.3f lin=%.2f ang=%.2f F=%s mode=%s chest_vy=%.3f w=%s" % [i, rad_to_deg(chest.global_transform.basis.y.angle_to(Vector3.UP)), h.grip_point_world().y, h.target_pos.y, h.lin_load, h.ang_load, h.applied_force.snapped(Vector3.ONE * 0.1), Hand.Mode.keys()[h.mode], chest.linear_velocity.y, chest.angular_velocity.snapped(Vector3.ONE * 0.01)])
		if h.grip_point_world().y - h.target_pos.y > 0.03 and still > 10:
			break
	await _wait(0.4)
	if Run.arg_bool("trace"): print("  PHASE let go of chest t=%.2f" % (Time.get_ticks_msec() / 1000.0))
	_press("left", false)
	await _wait(1.5)
	_note("alert_total", heard[0])
	_note("noises_heard", heard[1])
	_note("dragon", Dragon.State.keys()[(main.dragon as Dragon).state])
	_check(heard[0] < 15.0, "done quietly")


func _trace_parked(chest: RigidBody3D) -> void:
	for i in 20:
		await get_tree().physics_frame
		await get_tree().physics_frame
		var h := _hands().left
		print("  parked i=%d tilt=%.1f grip=%s target=%s lin=%.2f ang=%.2f sat=%.2f F=%s mode=%s w=%s" % [i * 2, rad_to_deg(chest.global_transform.basis.y.angle_to(Vector3.UP)), h.grip_point_world().snapped(Vector3.ONE * 0.001), h.target_pos.snapped(Vector3.ONE * 0.001), h.lin_load, h.ang_load, h.lin_sat_time, h.applied_force.snapped(Vector3.ONE * 0.1), Hand.Mode.keys()[h.mode], chest.angular_velocity.snapped(Vector3.ONE * 0.01)])


## Noise calibration: things dropped at known distances from the dragon's head.
func _t_noise() -> void:
	var d: Dragon = main.dragon
	var head := d.head_position()
	var rows := [["coin", 0.3, 3.0], ["coin", 0.03, 3.0], ["goblet", 0.3, 4.0], ["gem_ruby", 0.3, 4.0], ["ingot", 0.3, 5.0],
		["ingot", 1.0, 8.0], ["sword", 0.5, 5.0], ["crown", 0.5, 5.0], ["chest", 0.3, 7.0], ["vase", 1.2, 6.0], ["coin", 0.3, 12.0]]
	var gained := {}
	for r in rows:
		_calm(d)
		# Along the causeway toward the entrance: always over stone.
		var p := head + Vector3(0.0, 0.0, float(r[2]))
		p.y = _ground(p) + float(r[1]) + 0.05
		var sum := [0.0, 0.0]
		var cb := func(_e, per: float, delta: float) -> void:
			sum[0] += per
			sum[1] += delta
		d.heard.connect(cb)
		var t := _spawn(r[0], p, Basis(Vector3.UP, 0.3))
		await _wait(2.0)
		d.heard.disconnect(cb)
		_notes.append("\n   %-8s drop %.2fm at %4.1fm: heard %.2f  alert +%.1f" % [r[0], r[1], r[2], sum[0], sum[1]])
		gained["%s@%s/%s" % r] = sum[1]
		if is_instance_valid(t):
			t.queue_free()
		await _wait(0.2)
	# A cascade: 12 coins dropped within ~1 s at 4 m vs one coin.
	_calm(d)
	var base := head + Vector3(0.0, 0.0, 4.0)
	base.y = _ground(base)
	var tot := [0.0]
	var cb2 := func(_e, _p: float, delta: float) -> void: tot[0] += delta
	d.heard.connect(cb2)
	for i in 12:
		_spawn("coin", base + Vector3(randf_range(-0.2, 0.2), 0.35, randf_range(-0.2, 0.2)))
		await _wait(0.08)
	await _wait(1.5)
	_notes.append("\n   12-coin cascade at 4m: alert +%.1f" % tot[0])
	_note("final_state", Dragon.State.keys()[d.state])
	var coin: float = gained["coin@0.3/3.0"]
	_check(coin < 8.0, "one coin dropped near the head is a small noise")
	_check(gained["coin@0.3/12.0"] < coin, "distance muffles")
	_check(gained["ingot@0.3/5.0"] > coin * 3.0, "heavy is louder than light")
	_check(tot[0] > coin * 6.0, "a cascade is much worse than one coin")


## Back to a sleeping dragon in a live run (a test row may have woken it).
func _calm(d: Dragon) -> void:
	d.alert = 0.0
	d.disturbance = 0.0
	d.state = Dragon.State.DEEP_SLEEP
	Run.set_phase(Run.Phase.PLAYING)


## Walking into the vault: across the landing, down the stairs and along the causeway on stone is quiet; crouching
## closer stays quiet; wading into the gold is not.
func _t_quiet() -> void:
	var d: Dragon = main.dragon
	_place(Vector3(0.0, 0.0, -7.5), Vector3(0.0, 1.0, -12.0))
	await _wait(0.3)
	_check(await _walk_to(Vector3(0.0, 0.0, -12.4), 8.0), "crossed the landing")
	_check(await _walk_to(Vector3(0.0, -2.4, -18.5), 10.0), "down the stairs")
	_check(await _walk_to(Vector3(0.0, -2.4, -24.0), 10.0), "along the causeway")
	_note("player_y_on_causeway", _player().global_position.y)
	_note("alert_walk_stone", d.alert)
	_check(await _walk_to(Vector3(0.0, -2.4, -31.0), 14.0, true), "crouched to the far crossing")
	_note("alert_crouch_closer", d.alert)
	d.alert = 0.0
	d.disturbance = 0.0
	_place(Vector3(-1.2, -2.4, -21.0), Vector3(-5.0, -2.0, -21.0))
	await _wait(0.3)
	await _walk_to(Vector3(-4.2, -2.4, -21.0), 6.0)
	_note("player_on_gold", _player().global_position)
	_note("alert_walk_on_coin_heap", d.alert)
	_check(d.alert > 0.5, "the gold is loud")
	# ...and back up onto the causeway (the step-up).
	_check(await _walk_to(Vector3(0.0, -2.4, -21.0), 6.0), "climbed back onto the causeway")
	_note("player_y_back", _player().global_position.y)
	_check(_player().global_position.y > -2.45, "standing on the stone again")
	_check(d.state != Dragon.State.AWAKE, "walking alone does not wake it at once")


## The dragon's key lies still on its paw after the piles settle, glowing, and touching the dragon's rest is quiet
## while nobody moves it.
func _t_key() -> void:
	var key: Treasure = main.layout.key
	_check(key != null and is_instance_valid(key), "there is a key")
	var rest: Transform3D = (main.dragon as Dragon).model.key_rest()
	await _wait(3.0)
	_note("key_from_rest_cm", key.global_position.distance_to(rest.origin) * 100.0)
	_note("key_height_over_rest_cm", (key.global_position - rest.origin).dot(rest.basis.y) * 100.0)
	_check(key.global_position.distance_to(rest.origin) < 0.25, "still on the paw")
	_check(key.sleeping or key.linear_velocity.length() < 0.05, "lying still")
	_check(key.get_node_or_null(^"Glow") != null, "it glows")
	_note("alert", _alert())
	_check(_alert() < 1.0, "silent")
	# The crate does not buy it.
	key.global_position = _sale_point() + Vector3(0.0, 0.2, 0.0)
	key.sleeping = false
	var money0 := Run.money
	await _wait(3.0)
	_check(Run.money == money0 and not key.sold, "the crate does not take the key")


## The key opens the gate: touching the padlock springs it, the gate swings open and walking out wins the run.
func _t_escape() -> void:
	var gate: Gate = (main.level as Level).gate
	var key: Treasure = main.layout.key
	Run.add_money(77, Vector3.ZERO, "T_COIN")
	_place(Vector3(0.3, 0.0, 5.6), gate.lock_position)
	await _wait(0.5)
	_check(not gate.unlocked, "locked at first")
	# Hand-carried in a real run; here the key is set down right against the padlock.
	key.global_position = gate.lock_position + Vector3(0.0, 0.0, -0.12)
	key.linear_velocity = Vector3.ZERO
	key.sleeping = false
	await _wait(3.5)
	_check(gate.unlocked, "the key sprang the padlock")
	var leaf := gate.get_node(^"GateLeaf") as Node3D
	_note("gate_angle_deg", rad_to_deg(leaf.rotation.y))
	_check(leaf.rotation.y < -1.3, "the gate swung open")
	var escaped := [false]
	Run.run_escaped.connect(func(m: int) -> void: escaped[0] = m == 77)
	_check(await _walk_to(Vector3(0.0, 0.0, 8.8), 10.0), "walked through the gate")
	await _wait(0.5)
	_note("phase", Run.Phase.keys()[Run.phase])
	_check(Run.phase == Run.Phase.ESCAPED and escaped[0], "escaped with the gold")


## The whole loop: take the goblet from the entrance pile, walk it to the dungeon crate and sell it.
func _t_carry() -> void:
	var g := _find("goblet", Vector3(-0.6, 0.0, -9.0))
	_place(g.global_position + Vector3(0.0, 0.0, 0.9), g.global_position)
	await _wait(0.3)
	var money0 := Run.money
	_check(await _grab_at("left", g.global_position + Vector3(0, 0.15, 0), g), "grab")
	await _pitch_by(0.3, 0.5)
	await _wait(0.3)
	if Run.arg_bool("trace"):
		_trace(g)
	for wp in [Vector3(0.0, 0.0, -7.0), Vector3(0.0, 0.0, -3.0), Vector3(-0.5, 0.0, 1.0), Vector3(-1.4, 0.0, 2.2)]:
		var ok := await _walk_to(wp, 15.0)
		_check(ok, "reached %s" % wp)
	_check(_hands().left.is_gripping(), "still holding after the walk")
	# Lift it over the crate's edge, step up to the crate, then let go.
	await _turn_to(_sale_point() + Vector3(0.0, 0.7, 0.0), 0.6)
	await _walk_to(Vector3(-2.0, 0.0, 2.2), 4.0, false, false)
	await _turn_to(_sale_point() + Vector3(0.0, 0.3, 0.0), 0.5)
	await _wait(0.4)
	_note("goblet_at_release", g.global_position)
	_press("left", false)
	await _wait(2.5)
	if is_instance_valid(g):
		_note("goblet_after", g.global_position)
	_note("money", Run.money - money0)
	_note("dragon_alert", _alert())
	_check(Run.money - money0 == 50, "sold the goblet")


func _trace(b: RigidBody3D) -> void:
	var h := _hands().left
	for i in 40:
		await _wait(0.25)
		if not is_instance_valid(b):
			return
		print("  t=%.2f body=%s target=%s gap=%.2f strain=%.2f mode=%s player=%s" % [i * 0.25, b.global_position, h.target_pos,
			b.global_position.distance_to(h.target_pos), h.strain, Hand.Mode.keys()[h.mode], _player().global_position])


func _ground(p: Vector3) -> float:
	return (main.level as Level).ground_height(p.x, p.z)


func _sale_point() -> Vector3:
	return Level.SALE_CENTER + Vector3(0.0, 0.25, 0.0)


## The gold's collision matches GoldSea.height() (what everything is placed on).
## The gold's collision (a height map) matches the height the game places things on, wherever it is not steep.
func _t_gold() -> void:
	var sea: GoldSea = (main.level as Level).gold
	var space: PhysicsDirectSpaceState3D = (main as Node3D).get_world_3d().direct_space_state
	var worst := 0.0
	var worst_at := Vector3.ZERO
	var misses := 0
	# Fixed points (seeded), only where something can lie or walk: on steep cells the placement height is the higher
	# of the two triangulations on purpose, so it may sit well above the collision there.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in 4000:
		var x := rng.randf_range(-15.5, 15.5)
		var z := rng.randf_range(-53.5, -14.0)
		if sea.platform_distance(x, z).x < 0.05 or sea.normal(x, z).y < 0.85:
			continue
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 10.0, z), Vector3(x, -10.0, z), Layers.WORLD)
		q.exclude = []
		var hits: Dictionary = space.intersect_ray(q)
		if hits.is_empty() or hits.collider != sea:
			misses += 1
			continue
		var d: float = sea.height(x, z) - (hits.position as Vector3).y
		if absf(d) > absf(worst):
			worst = d
			worst_at = Vector3(x, sea.height(x, z), z)
	_note("misses", misses)
	_note("worst_height_minus_collision", worst)
	_note("worst_at", worst_at)
	_check(misses == 0, "a ray down hits the gold everywhere")
	_check(absf(worst) < 0.1, "collision and height agree")


## Nobody touches anything: the settled hoard must stay silent (nothing still sliding or clinking).
func _t_idle() -> void:
	var d: Dragon = main.dragon
	var heard := []
	var cb := func(e: NoiseEvent, per: float, delta: float) -> void:
		if per >= 0.01:
			var src := ""
			if e.source is Node3D:
				var sid := String((e.source as Treasure).data.id) if e.source is Treasure else String((e.source as Node).name)
				src = "%s@%s" % [sid, (e.source as Node3D).global_position.snapped(Vector3.ONE * 0.1)]
			heard.append("%s %.2f +%.1f" % [src, per, delta])
	d.heard.connect(cb)
	await _wait(8.0)
	d.heard.disconnect(cb)
	for h in heard.slice(0, 12):
		_notes.append("\n   heard " + h)
	_note("alert", d.alert)
	_check(d.alert < 1.0, "the hoard lies still")


## Waking the dragon loses the run; a restart reloads with money back to 0.
func _t_lose() -> void:
	Run.add_money(123, Vector3.ZERO, "T_COIN")
	var d: Dragon = main.dragon
	var head := d.head_position()
	var lost := [false]
	Run.run_lost.connect(func(_m: int) -> void: lost[0] = true)
	for i in 6:
		_spawn("ingot", head + Vector3(-1.5, 1.0, 1.5) + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3)))
		await _wait(0.6)
		if lost[0]:
			break
	await _wait(1.0)
	_note("state", Dragon.State.keys()[d.state])
	_check(lost[0] and Run.phase == Run.Phase.LOST, "run lost")
	_check(not Run.is_playing(), "noise stops counting")
	# The scene reloads and frees this runner: the new one checks the fresh run (test "lose_after").
	Run.args["test"] = "lose_after"
	Run.args["run0"] = str(Run.run_index)
	Run.restart()


func _t_lose_after() -> void:
	test = "lose"
	_note("run_index", Run.run_index)
	_note("money_after_restart", Run.money)
	_note("dragon_state", Dragon.State.keys()[(main.dragon as Dragon).state])
	_check(Run.run_index == int(Run.args.get("run0", "0")) + 1 and Run.money == 0, "fresh run")
	_check((main.dragon as Dragon).alert == 0.0, "dragon asleep again")


## Physics cost: knock everything awake and measure the physics frame time.
func _t_perf() -> void:
	_deafen()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var bodies: Array[RigidBody3D] = []
	for t in get_tree().get_nodes_in_group(&"treasure"):
		bodies.append(t as RigidBody3D)
	for b in bodies:
		b.apply_central_impulse(Vector3(rng.randf_range(-1, 1), rng.randf_range(0.5, 2.0), rng.randf_range(-1, 1)) * b.mass)
	var worst := 0.0
	var total := 0.0
	var n := 0
	for i in 180:
		await get_tree().physics_frame
		var ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		worst = maxf(worst, ms)
		total += ms
		n += 1
	var awake := 0
	var alive := 0
	for b in bodies:
		if is_instance_valid(b):
			alive += 1
			if not b.sleeping:
				awake += 1
	_note("bodies", alive)
	_note("physics_ms_avg", total / n)
	_note("physics_ms_worst", worst)
	_note("awake_after_3s", awake)
	_check(total / n < 8.0, "physics under 8 ms per tick")
