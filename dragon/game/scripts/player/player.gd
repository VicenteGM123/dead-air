class_name Player
extends CharacterBody3D
## The dwarf: a short capsule that walks, crouches, makes footsteps (noise depends on the floor's material) and
## nudges loose treasures it walks into. The view is PlayerCamera; the hands are HandsController.

const RADIUS := 0.26
const STAND_HEIGHT := 1.25
const CROUCH_HEIGHT := 0.8
const EYE_STAND := 1.12
const EYE_CROUCH := 0.68
## Most force the dwarf's body can push a treasure with by walking into it (N).
const PUSH_FORCE := 140.0
## Highest ledge the dwarf steps onto by walking into it (stone kerbs, the causeways from the gold, stairs).
const STEP_HEIGHT := 0.55

@export var walk_speed := 2.4
@export var crouch_speed := 1.15
@export var acceleration := 14.0
## Source loudness of one footstep on plain stone at walking speed.
@export var footstep_loudness := 0.09

var crouching := false
var eye_height := EYE_STAND
var cam: PlayerCamera
var hands: HandsController
var collision: CollisionShape3D
## Bots: move input override (x = right, y = back, like Input.get_vector) and crouch override.
var debug_move := Vector2.ZERO
var debug_crouch := false
## Floor material under the feet (for the HUD / debug), and the last footstep's loudness.
var floor_material: SurfaceMaterial
var _step_dist := 0.0
var _bob_phase := 0.0
var _capsule: CapsuleShape3D
var _default_floor: SurfaceMaterial
## Height of the last step-up not yet caught up by the view (the camera eases over it instead of jumping).
var step_offset := 0.0


func _ready() -> void:
	collision_layer = Layers.PLAYER
	collision_mask = Layers.WORLD | Layers.TREASURE | Layers.DRAGON
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.25
	safe_margin = 0.01
	_capsule = CapsuleShape3D.new()
	_capsule.radius = RADIUS
	_capsule.height = STAND_HEIGHT
	collision = CollisionShape3D.new()
	collision.shape = _capsule
	collision.position.y = STAND_HEIGHT * 0.5
	add_child(collision)
	_default_floor = load("res://data/materials/stone.tres")


func _physics_process(dt: float) -> void:
	var want_crouch := debug_crouch or (Run.is_playing() and Input.is_action_pressed(&"crouch"))
	if not want_crouch and crouching and not _can_stand():
		want_crouch = true
	_set_crouch(want_crouch)
	eye_height = move_toward(eye_height, EYE_CROUCH if crouching else EYE_STAND, dt * 2.6)

	var iv := debug_move
	if iv == Vector2.ZERO and Run.is_playing() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		iv = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var dir := cam.yaw_basis() * Vector3(iv.x, 0.0, iv.y)
	var speed := (crouch_speed if crouching else walk_speed) * hands.carry_speed_factor()
	var hv := Vector3(velocity.x, 0.0, velocity.z).move_toward(dir * speed, acceleration * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		velocity.y = minf(velocity.y, 0.0)
	else:
		velocity.y -= 9.8 * dt
	var pre_v := velocity
	move_and_slide()
	if dir.length() > 0.1 and is_on_floor() and is_on_wall():
		_try_step(Vector3(pre_v.x, 0.0, pre_v.z) * dt)
	step_offset = move_toward(step_offset, 0.0, dt * 2.2)
	_push_bodies(pre_v, dt)
	_footsteps(dt)


## Walked into a low ledge of the level: if there is room above it and floor on top, step up onto it. Probes a
## body-radius ahead so the feet land on the ledge, not on its edge.
func _try_step(motion: Vector3) -> void:
	if motion.length() < 0.001:
		return
	var fwd := motion.normalized() * maxf(motion.length(), RADIUS + 0.08)
	var xf := global_transform
	if test_move(xf, Vector3.UP * STEP_HEIGHT):
		return
	var raised := xf
	raised.origin += Vector3.UP * STEP_HEIGHT
	if test_move(raised, fwd):
		return
	var probe := raised.origin + fwd
	var q := PhysicsRayQueryParameters3D.create(probe + Vector3.UP * 0.05, probe + Vector3.DOWN * (STEP_HEIGHT + 0.05), Layers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < cos(floor_max_angle) or not (hit.collider is StaticBody3D):
		return
	var rise: float = (hit.position as Vector3).y - xf.origin.y
	if rise < 0.03 or rise > STEP_HEIGHT:
		return
	var dest := Vector3(probe.x, (hit.position as Vector3).y + 0.01, probe.z)
	if not _fits(dest):
		return
	global_position = dest
	step_offset -= rise


## True if the body's capsule fits at `pos` without touching the level or the dragon.
func _fits(pos: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _capsule
	q.transform = Transform3D(Basis.IDENTITY, pos + collision.position + Vector3.UP * 0.02)
	q.collision_mask = Layers.WORLD | Layers.DRAGON
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _set_crouch(on: bool) -> void:
	if on == crouching:
		return
	crouching = on
	var h := CROUCH_HEIGHT if on else STAND_HEIGHT
	_capsule.height = h
	collision.position.y = h * 0.5


func _can_stand() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var probe := CapsuleShape3D.new()
	probe.radius = RADIUS - 0.02
	probe.height = STAND_HEIGHT - CROUCH_HEIGHT
	q.shape = probe
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, CROUCH_HEIGHT + probe.height * 0.5, 0.0))
	q.collision_mask = Layers.WORLD | Layers.DRAGON
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Walking into a loose treasure pushes it (coins get kicked, a chest barely budges): carelessness is noisy.
func _push_bodies(pre_v: Vector3, dt: float) -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var b := c.get_collider() as RigidBody3D
		if b == null or b.freeze or hands.is_holding(b):
			continue
		var n := c.get_normal()
		if n.y > 0.7:
			continue # standing on it
		var push := Vector3(-n.x, 0.0, -n.z)
		if push.length() < 0.01:
			continue
		push = push.normalized()
		var into := pre_v.dot(push)
		if into <= 0.05:
			continue
		var imp := (push * into * minf(b.mass, 6.0) * 0.5).limit_length(PUSH_FORCE * dt)
		b.apply_impulse(imp, c.get_position() - b.global_position)


func _footsteps(dt: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	var on_floor := is_on_floor()
	if on_floor:
		floor_material = _floor_surface()
	if not on_floor or hs < 0.25:
		_step_dist = 0.3 # the first step after standing still comes quickly
		cam.bob = lerpf(cam.bob, 0.0, dt * 8.0)
		return
	var stride := 0.4 if crouching else 0.52
	_step_dist += hs * dt
	_bob_phase += hs * dt / stride * PI
	cam.bob = sin(_bob_phase) * (0.006 if crouching else 0.012) * clampf(hs / walk_speed, 0.0, 1.0)
	if _step_dist < stride:
		return
	_step_dist = 0.0
	var mat := floor_material if floor_material else _default_floor
	var pace := clampf(hs / walk_speed, 0.3, 1.2)
	var loud := footstep_loudness * mat.footstep_loudness * pace * (0.3 if crouching else 1.0)
	NoiseBus.report(NoiseEvent.Kind.FOOTSTEP, global_position, loud, self, mat.sound_family)
	Sfx.footstep(mat.sound_family, global_position, loud)


func _floor_surface() -> SurfaceMaterial:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y > 0.6:
			var o := c.get_collider()
			if o is Treasure:
				return (o as Treasure).data.material
			if o is Node and (o as Node).has_meta(&"surface"):
				return (o as Node).get_meta(&"surface")
	return floor_material if floor_material else _default_floor
