class_name HandsController
extends Node3D
## Turns the input into what the two hands do, every physics tick, then lets GrabSolver apply the forces.
##
## Control scheme (prototype, see docs/DESIGN.md "Two hands with one mouse"):
##  * Hold LEFT / RIGHT mouse button: that hand grabs what the crosshair points at (within reach). If nothing is
##    there it keeps reaching while the button is held and grabs what the crosshair settles on (sweeping across a
##    pile grabs nothing; the object the other hand holds needs an even steadier aim).
##  * The hand you pressed LAST is the active one: what it holds follows the view (look up = lift).
##  * Pressing the other button PARKS the first hand: it keeps holding still where the object is, so you can look
##    away and work with the other hand (hold a chest end up, steady a pile, keep a tray level...).
##  * A one-handed grip that cannot win (at the limit of its strength or of its wrist for a moment) gives way: the
##    object turns as it wants and, if it rests on something, the arm follows it sideways. See _update_targets.
##  * Both hands on the same object = a two-handed hold: the object follows the view, carried by both.
##  * Releasing a hand gives the view back to the other one (no jump: it continues from where it is).
##  * Mouse wheel: closer / farther. Hold R + move the mouse: rotate what the active hand holds (the view stops).
## Held objects keep all their collisions except with the dwarf's own capsule (so you cannot stand on what you
## carry); that exception is removed once a released object no longer overlaps the dwarf.

signal grabbed(hand: Hand, body: RigidBody3D)
signal released(hand: Hand, body: RigidBody3D, slipped: bool)

const ACTIONS := [&"grab_left", &"grab_right"]
## Speed (m/s) at which the hold distance moves toward the wheel's goal.
const WHEEL_SPEED := 1.4

var config: HandConfig
var player: CharacterBody3D
var cam: PlayerCamera
var left: Hand
var right: Hand
var hands: Array[Hand] = []

## What the crosshair points at (for the HUD); null if nothing grabbable in reach.
var hover_body: RigidBody3D = null
var hover_point := Vector3.ZERO
var rotating := false
## Test bots set buttons here ({&"grab_left": true...}); when a key is present it overrides the real input.
var debug_buttons := {}

var _btn := [false, false]
var _rot_input := Vector2.ZERO
var _wheel := 0.0
var _exceptions: Array[RigidBody3D] = []
var _carry_factor := 1.0
## Reaching: what each hand's crosshair has been resting on, and for how long.
var _dwell_body: Array[Object] = [null, null]
var _dwell_time := [0.0, 0.0]
var _last_view := Vector2.ZERO
var _view_speed := 0.0


func setup(p_player: CharacterBody3D, p_cam: PlayerCamera, p_config: HandConfig) -> void:
	player = p_player
	cam = p_cam
	config = p_config
	left = Hand.new()
	left.setup(Hand.HandSide.LEFT)
	add_child(left)
	right = Hand.new()
	right.setup(Hand.HandSide.RIGHT)
	add_child(right)
	hands = [left, right]
	process_physics_priority = 10 # after the player has moved this tick
	process_priority = 10 # after the camera has been placed this frame


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseButton and event.pressed:
		# Touchpads send fractional "factor" steps; a plain wheel sends 0 or 1.
		var steps: float = clampf(event.factor, 0.0, 3.0) if event.factor > 0.0 else 1.0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_wheel += config.wheel_step * steps
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_wheel -= config.wheel_step * steps
	elif event is InputEventMouseMotion and rotating:
		_rot_input += event.relative


func _physics_process(dt: float) -> void:
	_drop_invalid()
	_read_buttons()
	_update_rotation()
	_apply_wheel(dt)
	var view := Vector2(cam.yaw, cam.pitch)
	_view_speed = Vector2(wrapf(view.x - _last_view.x, -PI, PI), view.y - _last_view.y).length() / dt
	_last_view = view
	for i in 2:
		if hands[i].mode == Hand.Mode.REACHING:
			_reach(i, dt)
	_update_hover()
	_update_targets(dt)
	GrabSolver.solve(hands, config, dt)
	_check_slips(dt)
	_update_exceptions()
	_update_carry(dt)


func _process(delta: float) -> void:
	var c := cam.global_transform
	for h in hands:
		var s := -1.0 if h.side == Hand.HandSide.LEFT else 1.0
		var bob := sin(Time.get_ticks_msec() * 0.0021 + s) * 0.004
		# At rest the hands are held forward, turned a little inward with the backs up, so the view shows the steel
		# plates of the gauntlets and the forearms come up from the lower corners of the screen.
		var rest := Transform3D(Basis(Vector3.UP, s * 0.3) * Basis(Vector3.FORWARD, s * -0.25) * Basis(Vector3.RIGHT, 0.2),
			Vector3(0.22 * s, -0.235 + bob, -0.37))
		var reach := Transform3D(Basis(Vector3.RIGHT, 1.05) * Basis(Vector3.FORWARD, s * 0.2), Vector3(0.11 * s, -0.1, -0.48))
		h.update_visual(delta, c * rest, c * reach, c * Vector3(0.26 * s, -0.42, 0.08))


# --- queries -------------------------------------------------------------------------------------------------

func is_holding(body: Object) -> bool:
	for h in hands:
		if h.is_gripping() and h.body == body:
			return true
	return false


func active_hands() -> Array[Hand]:
	var out: Array[Hand] = []
	for h in hands:
		if h.is_gripping() and h.mode == Hand.Mode.ACTIVE:
			out.append(h)
	return out


## Walking speed multiplier from what the hands are carrying.
func carry_speed_factor() -> float:
	return _carry_factor


# --- input ---------------------------------------------------------------------------------------------------

func _button(action: StringName) -> bool:
	if debug_buttons.has(action):
		return debug_buttons[action]
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Run.is_playing() and Input.is_action_pressed(action)


func _read_buttons() -> void:
	for i in 2:
		var down := _button(ACTIONS[i])
		if down and not _btn[i]:
			_press(hands[i])
		elif not down and _btn[i]:
			_release(hands[i], false)
		_btn[i] = down


func _press(h: Hand) -> void:
	var other := _other(h)
	if other.is_gripping() and other.mode == Hand.Mode.ACTIVE:
		_park(other)
	h.mode = Hand.Mode.REACHING
	var i := hands.find(h)
	_dwell_body[i] = null
	_dwell_time[i] = 0.0
	# Pointing at something when pressing: grab it at once.
	var hit := _grab_hit(h)
	if not hit.is_empty():
		grab(h, hit.collider, hit.position, hit.normal)


## Button held, nothing grabbed yet: grab what the crosshair settles on.
func _reach(i: int, dt: float) -> void:
	var h := hands[i]
	var hit := _grab_hit(h)
	var b: Object = null if hit.is_empty() else hit.collider
	if b != _dwell_body[i]:
		_dwell_body[i] = b
		_dwell_time[i] = 0.0
	if b == null:
		return
	var same := _other(h).is_gripping() and _other(h).body == b
	if _view_speed < (config.reach_same_max_turn if same else config.reach_max_turn):
		_dwell_time[i] += dt
	else:
		_dwell_time[i] = 0.0
	if _dwell_time[i] >= (config.reach_same_dwell if same else config.reach_dwell):
		grab(h, hit.collider, hit.position, hit.normal)


func _update_rotation() -> void:
	var want := _button(&"rotate_held") and not active_hands().is_empty()
	rotating = want
	cam.look_locked = want
	if want and _rot_input != Vector2.ZERO:
		var s := config.rotate_sensitivity
		var r := Basis(Vector3.UP, _rot_input.x * s) * Basis(Vector3.RIGHT, _rot_input.y * s)
		for h in active_hands():
			h.offset_yaw = r * h.offset_yaw
			h.orient_yaw = r * h.orient_yaw
	_rot_input = Vector2.ZERO


## Debug / bots: rotate the active hold by yaw (around up) and pitch (around the view's right axis), radians.
func debug_rotate(yaw: float, pitch: float) -> void:
	var r := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	for h in active_hands():
		h.offset_yaw = r * h.offset_yaw
		h.orient_yaw = r * h.orient_yaw


func _apply_wheel(dt: float) -> void:
	var act := active_hands()
	if _wheel != 0.0:
		for h in act:
			h.pivot_goal_dist = clampf(h.pivot_goal_dist + _wheel, config.min_hold, config.max_hold)
		_wheel = 0.0
	for h in act:
		var d := h.pivot_cam.length()
		if d > 0.001 and absf(d - h.pivot_goal_dist) > 0.0005:
			h.pivot_cam = h.pivot_cam / d * move_toward(d, h.pivot_goal_dist, WHEEL_SPEED * dt)


## Debug / bots: change the hold distance as the mouse wheel does (m, positive = farther).
func debug_wheel(amount: float) -> void:
	_wheel += amount


# --- grabbing ------------------------------------------------------------------------------------------------

func _ray() -> Dictionary:
	var c := cam.physics_eye_transform()
	var q := PhysicsRayQueryParameters3D.create(c.origin, c.origin - c.basis.z * config.reach, Layers.GRAB_RAY_MASK, [player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)


static func is_grabbable(o: Object) -> bool:
	return o is RigidBody3D and not (o as RigidBody3D).freeze and (o as Node).is_in_group(&"grabbable")


## What hand `h` could grab under the crosshair right now (empty if nothing).
func _grab_hit(h: Hand) -> Dictionary:
	var hit := _ray()
	if hit.is_empty() or not is_grabbable(hit.collider):
		return {}
	var other := _other(h)
	if other.is_gripping() and other.body == hit.collider \
			and other.grip_point_world().distance_to(hit.position) < config.two_hand_min_span:
		return {}
	return hit


## Grabs `body` at the world point `point` (surface normal `normal`). Public for test bots.
func grab(h: Hand, body: RigidBody3D, point: Vector3, normal: Vector3) -> void:
	if h.is_gripping():
		_release(h, false)
	var bx := body.global_transform
	h.body = body
	h.local_point = bx.affine_inverse() * point
	h.local_normal = (bx.basis.inverse() * normal).normalized()
	h.grip_visual_local = bx.affine_inverse() * _grip_visual_xf(point, normal)
	h.mode = Hand.Mode.ACTIVE
	h.stretch_time = 0.0
	h.reset_motion()
	var other := _other(h)
	if other.is_gripping() and other.body == body:
		other.mode = Hand.Mode.ACTIVE
		_regroup(body)
	else:
		_anchor_single(h, point, bx.basis.orthonormalized())
	_add_exception(body)
	body.sleeping = false
	if body.has_method(&"on_grabbed"):
		body.on_grabbed()
	grabbed.emit(h, body)


func _release(h: Hand, slipped: bool) -> void:
	var b := h.body
	var was := h.is_gripping()
	h.body = null
	h.mode = Hand.Mode.FREE
	h.strain = 0.0
	h.applied_force = Vector3.ZERO
	h.stretch_time = 0.0
	if not was:
		return
	if is_instance_valid(b) and b.has_method(&"on_released"):
		b.on_released()
	released.emit(h, b, slipped)
	var other := _other(h)
	if other.is_gripping():
		if other.mode == Hand.Mode.PARKED or other.body == b:
			# The remaining hand takes the view back (or goes from two hands to one) from where it is.
			other.mode = Hand.Mode.ACTIVE
			var grip := other.grip_point_world()
			_anchor_single(other, grip + (other.target_pos - grip).limit_length(0.04), other.target_basis)


## Debug / bots and gameplay (e.g. a treasure that shatters): let go of whatever this hand holds.
func release(h: Hand) -> void:
	_release(h, false)


func _park(h: Hand) -> void:
	h.mode = Hand.Mode.PARKED
	# Hold it where it IS (plus a little of the pull it had): a hand straining toward a target it cannot reach
	# (lifting the end of a chest) must not keep that far target, or it would slip a moment later.
	var grip := h.grip_point_world()
	var pos := grip + (h.target_pos - grip).limit_length(0.04)
	h.park_offset = pos - player.global_position
	h.park_basis = h.target_basis


func _anchor_single(h: Hand, world_pos: Vector3, world_basis: Basis) -> void:
	var c := cam.physics_eye_transform()
	h.pivot_cam = c.affine_inverse() * world_pos
	h.pivot_goal_dist = clampf(h.pivot_cam.length(), config.min_hold, config.max_hold)
	h.offset_yaw = Vector3.ZERO
	h.orient_yaw = cam.yaw_basis().inverse() * world_basis
	h.target_pos = world_pos
	h.target_basis = world_basis


## Two hands on one body: they move as a rigid pair around their midpoint.
func _regroup(body: RigidBody3D) -> void:
	var group: Array[Hand] = []
	var mid := Vector3.ZERO
	for h in hands:
		if h.is_gripping() and h.body == body:
			group.append(h)
			mid += h.grip_point_world()
	mid /= group.size()
	var c := cam.physics_eye_transform()
	var yi := cam.yaw_basis().inverse()
	var ob := body.global_transform.basis.orthonormalized()
	for h in group:
		var p := h.grip_point_world()
		h.pivot_cam = c.affine_inverse() * mid
		h.pivot_goal_dist = clampf(h.pivot_cam.length(), config.min_hold, config.max_hold)
		h.offset_yaw = yi * (p - mid)
		h.orient_yaw = yi * ob
		h.target_pos = p
		h.target_basis = ob
		h.reset_motion()


func _grip_visual_xf(point: Vector3, normal: Vector3) -> Transform3D:
	var c := cam.physics_eye_transform()
	var up := normal.normalized()
	var fwd := -c.basis.z
	var fingers := fwd - up * fwd.dot(up)
	if fingers.length() < 0.25:
		fingers = c.basis.y - up * c.basis.y.dot(up)
	fingers = fingers.normalized()
	var z := -fingers
	var x := up.cross(z).normalized()
	z = x.cross(up)
	return Transform3D(Basis(x, up, z), point + up * 0.02)


# --- targets, slips, exceptions ------------------------------------------------------------------------------

func _update_targets(dt: float) -> void:
	var c := cam.physics_eye_transform()
	var yb := cam.yaw_basis()
	var feet := player.global_position
	for h in hands:
		if not h.is_gripping():
			continue
		var alone := not (_other(h).is_gripping() and _other(h).body == h.body)
		h.lin_sat_time = h.lin_sat_time + dt if h.lin_load > 0.95 else 0.0
		h.ang_sat_time = h.ang_sat_time + dt if h.ang_load > 0.95 else 0.0
		var yield_k := 0.0
		var follow := Vector3.ZERO
		if alone:
			var k := 1.0 - exp(-config.wrist_yield_rate * dt)
			# A one-handed grip that has been at the limit of its strength, or a wrist at the limit of its torque,
			# for a moment lets the object turn as it wants (the wrist gives way) and keeps that orientation: no snap
			# back once the load is gone. A sword held by the tip droops; a tipped chest can be lowered without the
			# wrist fighting it. (Brief peaks, like a quick flick of the view, do not count.)
			if h.lin_sat_time > config.give_after or h.ang_sat_time > config.give_after:
				yield_k = k
			# The arm also follows a RESTING object sideways when it cannot win: gripped high on a chest that pivots
			# on its bottom edge, the grip swings mostly sideways as it tips, and a hand that kept its sideways
			# position would shove the chest or hold it up instead of letting it tip or settle. It keeps pulling
			# vertically (so too heavy still slips), and dragging still drags: a heavy object saturates the hand
			# at a gap of a centimetre or two. A held object swinging in the air never drifts.
			if h.lin_sat_time > config.give_after and (h.body as RigidBody3D).get_contact_count() > 0:
				var gap := h.target_pos - h.grip_point_world()
				follow = Vector3(gap.x, 0.0, gap.z) * k
		var actual := h.body.global_transform.basis.orthonormalized()
		if h.mode == Hand.Mode.ACTIVE:
			if yield_k > 0.0:
				h.orient_yaw = h.orient_yaw.slerp(yb.inverse() * actual, yield_k).orthonormalized()
			if follow != Vector3.ZERO:
				h.pivot_cam = c.affine_inverse() * (c * h.pivot_cam - follow)
				h.pivot_goal_dist = clampf(h.pivot_cam.length(), config.min_hold, config.max_hold)
			h.set_target(c * h.pivot_cam + yb * h.offset_yaw, yb * h.orient_yaw, dt)
		else:
			_leash(h, yb)
			if yield_k > 0.0:
				h.park_basis = h.park_basis.slerp(actual, yield_k).orthonormalized()
			h.park_offset -= follow
			h.set_target(feet + h.park_offset, h.park_basis, dt)


## A parked hand stays put while you look around, but an arm only reaches so far: when the view turns more than
## park_yaw_leash_deg away from it, it is dragged around with you.
func _leash(h: Hand, yb: Basis) -> void:
	var horiz := Vector3(h.park_offset.x, 0.0, h.park_offset.z)
	if horiz.length() < 0.05:
		return
	var fwd := -yb.z
	var ang := fwd.signed_angle_to(horiz.normalized(), Vector3.UP)
	var lim := deg_to_rad(config.park_yaw_leash_deg)
	if absf(ang) > lim:
		var rot := Basis(Vector3.UP, -(absf(ang) - lim) * signf(ang))
		h.park_offset = rot * h.park_offset
		h.park_basis = rot * h.park_basis


func _check_slips(dt: float) -> void:
	var eye := cam.physics_eye_transform().origin
	for h in hands:
		if not h.is_gripping():
			continue
		var p := h.grip_point_world()
		var gap := p.distance_to(h.target_pos)
		var overpowered := gap > config.break_distance and h.strain >= config.break_strain
		if overpowered or gap > config.break_distance * 2.0 or p.distance_to(eye) > config.reach * 1.5:
			h.stretch_time += dt
		else:
			h.stretch_time = maxf(0.0, h.stretch_time - dt * 2.0)
		if h.stretch_time > config.break_time:
			_release(h, true)


func _update_hover() -> void:
	hover_body = null
	var hit := _ray()
	if not hit.is_empty() and is_grabbable(hit.collider):
		hover_body = hit.collider
		hover_point = hit.position


func _add_exception(b: RigidBody3D) -> void:
	if not _exceptions.has(b):
		b.add_collision_exception_with(player)
		player.add_collision_exception_with(b)
		_exceptions.append(b)


## Removes the dwarf/object collision exception of released objects once they no longer overlap the dwarf.
func _update_exceptions() -> void:
	if _exceptions.is_empty():
		return
	var shape_node: CollisionShape3D = player.get(&"collision")
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape_node.shape
	q.transform = shape_node.global_transform
	q.collision_mask = Layers.TREASURE
	q.margin = 0.02
	var overlapping := {}
	for r in get_world_3d().direct_space_state.intersect_shape(q, 32):
		overlapping[r.collider] = true
	for b in _exceptions.duplicate():
		if not is_instance_valid(b):
			_exceptions.erase(b)
		elif not is_holding(b) and not overlapping.has(b):
			b.remove_collision_exception_with(player)
			player.remove_collision_exception_with(b)
			_exceptions.erase(b)


func _update_carry(dt: float) -> void:
	# The load is what the hands actually push (lifting AND dragging), in kilograms of weight.
	var load_kg := 0.0
	for h in hands:
		if h.is_gripping():
			load_kg += h.applied_force.length() / 9.8
	var t := clampf(load_kg / (2.0 * config.one_hand_capacity()), 0.0, 1.0)
	var goal := lerpf(1.0, config.full_load_speed, t)
	_carry_factor = move_toward(_carry_factor, goal, dt * 1.5)


func _drop_invalid() -> void:
	for h in hands:
		if h.body != null and not is_instance_valid(h.body):
			h.body = null
			h.mode = Hand.Mode.FREE
			h.strain = 0.0
		elif h.body != null and h.body.is_queued_for_deletion():
			_release(h, false)


func _other(h: Hand) -> Hand:
	return right if h == left else left
