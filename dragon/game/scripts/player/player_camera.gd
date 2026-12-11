class_name PlayerCamera
extends Camera3D
## First-person view. Mouse look (yaw / pitch) is applied immediately; the position follows the dwarf's
## physics-interpolated position every rendered frame, so the view is smooth at any refresh rate while the
## simulation runs at a fixed 60 Hz. Physics code (the hands) uses physics_eye_transform(), the same view at the
## current physics tick.

const PITCH_LIMIT := 1.48

@export var sensitivity := 0.0022
var yaw := 0.0
var pitch := 0.0
## While true the mouse does not turn the view (rotation mode of the hands).
var look_locked := false
var player: CharacterBody3D
## Small vertical bob from walking (set by the player), metres.
var bob := 0.0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fov = 78.0
	near = 0.03
	far = 120.0
	process_priority = -10


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not look_locked:
		yaw -= event.relative.x * sensitivity
		pitch = clampf(pitch - event.relative.y * sensitivity, -PITCH_LIMIT, PITCH_LIMIT)


func yaw_basis() -> Basis:
	return Basis(Vector3.UP, yaw)


func view_basis() -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)


func physics_eye_transform() -> Transform3D:
	return Transform3D(view_basis(), player.global_position + Vector3(0.0, player.get(&"eye_height"), 0.0))


## Bots: aim the view at a world point.
func look_at_point(p: Vector3) -> void:
	var eye := physics_eye_transform().origin
	var d := (p - eye).normalized()
	yaw = atan2(-d.x, -d.z)
	pitch = clampf(asin(clampf(d.y, -1.0, 1.0)), -PITCH_LIMIT, PITCH_LIMIT)


func _process(_delta: float) -> void:
	if player == null:
		return
	var base := player.get_global_transform_interpolated().origin
	var eye := float(player.get(&"eye_height")) + bob + float(player.get(&"step_offset"))
	global_transform = Transform3D(view_basis(), base + Vector3(0.0, eye, 0.0))
