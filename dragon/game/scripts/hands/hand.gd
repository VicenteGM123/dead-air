class_name Hand
extends Node3D
## One of the dwarf's hands: its grip state, where it wants the held thing to be (target), and its visual.
## HandsController decides the modes and targets from the input; GrabSolver turns grips into forces.
##
## Modes:
##  FREE      resting at the side of the view.
##  REACHING  its button is held but nothing is grabbed yet: every tick it tries to grab what the view points at.
##  ACTIVE    holding something; its target follows the view (the hand you are using).
##  PARKED    holding something still while the other hand works; its target stays put in the world (it only
##            moves when the dwarf walks, or is dragged along when the view turns far away from it).

enum HandSide { LEFT, RIGHT }
enum Mode { FREE, REACHING, ACTIVE, PARKED }

var side := HandSide.LEFT
var mode := Mode.FREE
var body: RigidBody3D = null
## Grabbed point and surface normal, in the body's local frame.
var local_point := Vector3.ZERO
var local_normal := Vector3.UP
## Where the visual hand sits on the body (body-local), fixed at grab time.
var grip_visual_local := Transform3D.IDENTITY

# ACTIVE anchor: target = camera * pivot_cam + yaw * offset_yaw ; orientation = yaw * orient_yaw.
# Positions follow the full view (yaw + pitch) but orientations follow only the yaw, so looking down at your feet
# does not tip over the goblet you are carrying.
var pivot_cam := Vector3.ZERO
var offset_yaw := Vector3.ZERO
var orient_yaw := Basis.IDENTITY
## Pending change of the hold distance from the mouse wheel (applied smoothly).
var pivot_goal_dist := -1.0

# PARKED anchor: target = player_position + park_offset ; orientation = park_basis (world).
var park_offset := Vector3.ZERO
var park_basis := Basis.IDENTITY

# Targets of this tick (world) and their velocities (feed-forward for the solver).
var target_pos := Vector3.ZERO
var target_basis := Basis.IDENTITY
var target_vel := Vector3.ZERO
var target_ang_vel := Vector3.ZERO
var _prev_pos := Vector3.ZERO
var _prev_basis := Basis.IDENTITY
var _has_prev := false

## Per-hand multipliers (future upgrades: one strong glove...).
var strength_mult := 1.0
var torque_mult := 1.0

# Solver read-outs.
var strain := 0.0
## Load of the point grip alone (0..1): 1 = pulling with all its strength. Read by the solver next tick.
var lin_load := 0.0
## Load of the wrist alone (0..1): 1 = twisting with all its torque.
var ang_load := 0.0
## How long (s) the grip / the wrist has been at its limit without a break.
var lin_sat_time := 0.0
var ang_sat_time := 0.0
var applied_force := Vector3.ZERO
## Seconds the held thing has been too far from the hand (the grip slips after HandConfig.break_time).
var stretch_time := 0.0

var model: HandModel
var _vis_blend := 0.0 # 0 = at rest pose, 1 = on the grip
var _shake_t := 0.0


func setup(p_side: HandSide) -> void:
	side = p_side
	name = "LeftHand" if side == HandSide.LEFT else "RightHand"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model = HandModel.create(side == HandSide.LEFT)
	add_child(model)


func is_gripping() -> bool:
	return body != null and (mode == Mode.ACTIVE or mode == Mode.PARKED) and is_instance_valid(body)


func grip_point_world() -> Vector3:
	return body.global_transform * local_point


func reset_motion() -> void:
	_has_prev = false
	target_vel = Vector3.ZERO
	target_ang_vel = Vector3.ZERO
	lin_load = 0.0
	ang_load = 0.0
	lin_sat_time = 0.0
	ang_sat_time = 0.0


## Stores this tick's target and derives its velocities from the previous one.
func set_target(pos: Vector3, basis_: Basis, dt: float) -> void:
	target_pos = pos
	target_basis = basis_.orthonormalized()
	if _has_prev and dt > 0.0:
		target_vel = (target_pos - _prev_pos) / dt
		var q := (target_basis * _prev_basis.inverse()).get_rotation_quaternion()
		if q.w < 0.0:
			q = -q
		var axis := Vector3(q.x, q.y, q.z)
		var s := axis.length()
		target_ang_vel = axis / s * (2.0 * atan2(s, q.w) / dt) if s > 1e-6 else Vector3.ZERO
	else:
		target_vel = Vector3.ZERO
		target_ang_vel = Vector3.ZERO
	_prev_pos = target_pos
	_prev_basis = target_basis
	_has_prev = true


## Visual update (every rendered frame). `rest` is where the empty hand sits (camera-relative, already in world).
## `shoulder` is where the forearm comes from (world).
func update_visual(delta: float, rest: Transform3D, reach_xf: Transform3D, shoulder: Vector3) -> void:
	_shake_t += delta
	var gripping := is_gripping()
	var goal_blend := 1.0 if gripping else 0.0
	_vis_blend = move_toward(_vis_blend, goal_blend, delta * (12.0 if gripping else 7.0))
	var free_xf := reach_xf if mode == Mode.REACHING else rest
	var xf := free_xf
	if gripping:
		var on_body := body.get_global_transform_interpolated() * grip_visual_local
		# Straining: a small, quick tremble (never a camera shake).
		if strain > 0.6:
			var a := (strain - 0.6) * 0.012
			on_body.origin += Vector3(sin(_shake_t * 61.0), sin(_shake_t * 53.0 + 1.3), sin(_shake_t * 47.0 + 2.1)) * a
		xf = _blend_xf(free_xf, on_body, _ease(_vis_blend))
	elif _vis_blend > 0.0:
		# Just let go: ease back from where the hand was to its rest pose.
		xf = _blend_xf(free_xf, global_transform, _ease(_vis_blend))
	global_transform = xf
	model.aim_arm(shoulder)
	var curl_goal := 1.0 if gripping else (0.15 if mode == Mode.REACHING else 0.35)
	model.curl = move_toward(model.curl, curl_goal, delta * 6.0)


static func _blend_xf(a: Transform3D, b: Transform3D, t: float) -> Transform3D:
	var qa := a.basis.orthonormalized().get_rotation_quaternion()
	var qb := b.basis.orthonormalized().get_rotation_quaternion()
	return Transform3D(Basis(qa.slerp(qb, t)), a.origin.lerp(b.origin, t))


static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)
