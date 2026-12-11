class_name Dragon
extends Node3D
## The sleeping dragon: hears NoiseBus events, keeps an alert level, moves through four states and shows them with
## its body (breathing, tail, head, eyes) and voice (snore, snort, grumble, growl, roar) rather than with UI.
## Reaching AWAKE loses the run (Run.lose()).

signal state_changed(state: State)
signal heard(event: NoiseEvent, perceived: float, alert_delta: float)

enum State { DEEP_SLEEP, RESTLESS, HALF_AWAKE, AWAKE }

@export var config: DragonConfig

var state := State.DEEP_SLEEP
## 0..awake_at. Debug overlay and tests read it.
var alert := 0.0
## Sum of recently perceived noise (fades with config.cluster_time).
var disturbance := 0.0
## Returns how much of a noise at a world position reaches the lair (set by the level: walls and the corridor
## muffle what happens in the dungeon). Defaults to 1.
var room_factor: Callable = func(_p: Vector3) -> float: return 1.0
## Where the dragon's attention is (last noise it noticed, or the player once awake).
var attention := Vector3.ZERO
var player: Node3D

var model: DragonModel
var _calm := 0.0
var _breath_phase := 0.0
var _twitch := 0.0
var _anim := {"breath_amp": 0.035, "tail_amp": 0.03, "tail_speed": 0.4, "lift": 0.0, "eye": 0.0, "turn": 0.0}
var _t := 0.0
var _voice: AudioStreamPlayer3D
var _breath: AudioStreamPlayer3D
var _grumble_cd := 0.0
var _blink_t := 0.0
var _awake_t := 0.0


func _ready() -> void:
	if config == null:
		config = load("res://data/dragon/dragon.tres")
	model = DragonModel.new()
	model.name = "Model"
	add_child(model)
	model.build()
	_breath = AudioStreamPlayer3D.new()
	_breath.bus = &"World"
	_breath.unit_size = 6.0
	_breath.max_distance = 60.0
	_breath.position = Vector3(-2.6, 0.6, 0.2)
	add_child(_breath)
	_voice = AudioStreamPlayer3D.new()
	_voice.bus = &"World"
	_voice.unit_size = 10.0
	_voice.max_distance = 80.0
	_voice.position = Vector3(-2.6, 0.8, 0.2)
	add_child(_voice)
	NoiseBus.noise.connect(_on_noise)
	attention = to_global(Vector3(-6.0, 0.0, 2.0))


func head_position() -> Vector3:
	return model.head_pivot.global_position


# --- hearing -------------------------------------------------------------------------------------------------

func _sensitivity() -> float:
	match state:
		State.DEEP_SLEEP:
			return config.sensitivity_deep
		State.RESTLESS:
			return config.sensitivity_restless
		_:
			return config.sensitivity_half_awake


## Perceived loudness of a noise at this dragon (also used by the debug overlay).
func perceive(e: NoiseEvent) -> float:
	if e.kind == NoiseEvent.Kind.TOUCH:
		return e.loudness * _sensitivity()
	var d := e.position.distance_to(head_position())
	var fall := minf(1.0, config.hearing_distance / maxf(d, 0.01))
	return e.loudness * fall * float(room_factor.call(e.position)) * _sensitivity()


func _on_noise(e: NoiseEvent) -> void:
	if state == State.AWAKE or not Run.is_playing():
		return
	var p := perceive(e)
	if p < config.min_perceived:
		heard.emit(e, p, 0.0)
		return
	var delta := minf(p * config.alert_gain * (1.0 + config.cluster_boost * disturbance), config.max_single_event)
	disturbance += p
	alert = minf(alert + delta, config.awake_at)
	if p >= config.calm_level:
		_calm = 0.0
	heard.emit(e, p, delta)
	if delta >= 2.0:
		_twitch = minf(1.0, _twitch + delta / 15.0)
		if state != State.DEEP_SLEEP or delta >= 8.0:
			attention = e.position
	if delta >= 5.0 and state != State.DEEP_SLEEP and _grumble_cd <= 0.0:
		_say(&"grumble", -6.0, randf_range(0.9, 1.1))
		_grumble_cd = 2.5
	_update_state()


func _update_state() -> void:
	var s := state
	if alert >= config.awake_at:
		s = State.AWAKE
	elif s < State.HALF_AWAKE and alert >= config.half_awake_at:
		s = State.HALF_AWAKE
	elif s < State.RESTLESS and alert >= config.restless_at:
		s = State.RESTLESS
	elif s == State.HALF_AWAKE and alert < config.half_awake_at - config.hysteresis:
		s = State.RESTLESS
	elif s == State.RESTLESS and alert < config.restless_at - config.hysteresis:
		s = State.DEEP_SLEEP
	if s == state:
		return
	var up := s > state
	state = s
	state_changed.emit(state)
	match state:
		State.RESTLESS:
			if up:
				_say(&"snort", -2.0)
		State.HALF_AWAKE:
			_say(&"growl", -1.0)
		State.AWAKE:
			_say(&"roar", 4.0)
			if player:
				attention = player.global_position + Vector3(0, 1.0, 0)
			Run.lose()


func _say(family: StringName, db: float, pitch := 1.0) -> void:
	var s := Sfx.stream(family)
	if s == null:
		return
	_voice.stream = s
	_voice.volume_db = db
	_voice.pitch_scale = pitch
	_voice.play()


# --- time ----------------------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_grumble_cd -= dt
	disturbance *= exp(-dt / config.cluster_time)
	if not Run.is_playing():
		return
	_calm += dt
	if _calm > config.calm_delay and state != State.AWAKE:
		var rate := config.decay_deep
		if state == State.RESTLESS:
			rate = config.decay_restless
		elif state == State.HALF_AWAKE:
			rate = config.decay_half_awake
		alert = maxf(0.0, alert - rate * dt)
		_update_state()


func _process(dt: float) -> void:
	_t += dt
	_twitch = move_toward(_twitch, 0.0, dt * 2.5)
	var goal := {}
	match state:
		State.DEEP_SLEEP:
			goal = {"breath_amp": 0.035, "tail_amp": 0.03, "tail_speed": 0.4, "lift": 0.0, "eye": 0.0, "turn": 0.0}
		State.RESTLESS:
			goal = {"breath_amp": 0.03, "tail_amp": 0.13, "tail_speed": 1.3, "lift": 0.06, "eye": 0.0, "turn": 0.5}
		State.HALF_AWAKE:
			goal = {"breath_amp": 0.026, "tail_amp": 0.2, "tail_speed": 2.0, "lift": 0.3, "eye": 0.45, "turn": 1.0}
		State.AWAKE:
			goal = {"breath_amp": 0.04, "tail_amp": 0.32, "tail_speed": 3.0, "lift": 0.6, "eye": 1.0, "turn": 1.0}
	for k in goal:
		_anim[k] = lerpf(_anim[k], goal[k], 1.0 - exp(-dt * (6.0 if state == State.AWAKE else 1.6)))
	_update_breath_audio(dt)
	_animate(dt)


func _update_breath_audio(dt: float) -> void:
	var want: StringName = &"snore"
	var db := -3.0
	var pitch := 1.0
	match state:
		State.RESTLESS:
			want = &"breath"
			db = -7.0
		State.HALF_AWAKE:
			want = &"breath"
			db = -2.0
			pitch = 1.25
		State.AWAKE:
			want = &""
	if want == &"":
		if _breath.playing:
			_breath.stop()
		_breath_phase += dt / 1.6
		return
	var s := Sfx.stream(want)
	if _breath.stream != s or not _breath.playing:
		_breath.stream = s
		_breath.play()
	_breath.volume_db = lerpf(_breath.volume_db, db, dt * 2.0)
	_breath.pitch_scale = pitch
	# The body breathes in time with what you hear.
	var length := (_breath.stream as AudioStreamWAV).get_length()
	_breath_phase = _breath.get_playback_position() / length if length > 0.0 else _breath_phase + dt / 4.2


func _animate(dt: float) -> void:
	# Breathing: inhale in the first ~45% of the cycle, exhale in the second half.
	var b := sin(_breath_phase * TAU - PI * 0.5) * 0.5 + 0.5
	var amp: float = _anim.breath_amp
	model.body_pivot.scale = Vector3(1.0 + amp * 0.3 * b, 1.0 + amp * b, 1.0 + amp * 0.8 * b)
	for nos in model.nostrils:
		nos.scale = Vector3(0.05, 0.035, 0.04) * (1.0 + 0.25 * b)
	# Tail sway, growing toward the tip.
	var ta: float = _anim.tail_amp
	var ts: float = _anim.tail_speed
	for i in model.tail.size():
		var k := float(i) / (model.tail.size() - 1)
		var w := sin(_t * ts - k * 2.2) * ta * k * k
		model.tail[i].position = model.tail_rest[i] + Vector3(w * 0.6, absf(w) * 0.25, w)
	# Head: lift and turn toward what it heard.
	var local_att := to_local(attention)
	var neck_local := model.neck_pivot.position
	var dir := local_att - neck_local
	var yaw_goal := clampf(atan2(-dir.z, -dir.x), -0.6, 0.6) * float(_anim.turn)
	var jerk := sin(_t * 37.0) * _twitch * 0.04
	model.neck_pivot.rotation.y = lerp_angle(model.neck_pivot.rotation.y, yaw_goal, 1.0 - exp(-dt * 3.0))
	model.neck_pivot.rotation.z = -float(_anim.lift) + jerk
	model.head_pivot.rotation.z = float(_anim.lift) * 0.6
	# Eyelids: open amount; a sleepy flicker when restless.
	var eye: float = _anim.eye
	_blink_t -= dt
	if state == State.RESTLESS and _blink_t <= 0.0:
		_blink_t = randf_range(2.5, 5.0)
	var flick := 0.18 if state == State.RESTLESS and _blink_t > 0.0 and _blink_t < 0.25 else 0.0
	eye = clampf(eye + flick + _twitch * 0.15 * float(state >= State.RESTLESS), 0.0, 1.0)
	for lid in model.eyelids:
		lid.scale = Vector3(1.0, lerpf(1.0, 0.16, eye), 1.0)
		lid.position.y = 0.17 + lerpf(0.0, 0.11, eye)
	for iris in model.irises:
		var to_att := (iris.global_position - attention).normalized()
		iris.rotation.y = lerp_angle(iris.rotation.y, clampf(atan2(to_att.z, to_att.x) - global_rotation.y, -0.5, 0.5) * 0.3, dt * 4.0)
