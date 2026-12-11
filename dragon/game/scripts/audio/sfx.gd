extends Node
## Sound playback (autoload "Sfx"): a pool of 3D players on a reverberant "World" bus (the cave), and a "UI" bus.
## Gameplay code asks for sounds by family (impact, scrape, footstep...); requests made during a physics step are
## queued and the loudest few are played each frame, so a collapsing pile is a clatter, not a wall of noise.
##
## Buses are created with AudioServer.bus_count (not add_bus) so a future web export keeps its sound.

const POOL_SIZE := 24
const MAX_PER_FRAME := 6

var bank := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _ui: AudioStreamPlayer
var _queue: Array[Dictionary] = []


func _ready() -> void:
	_setup_buses()
	var t0 := Time.get_ticks_usec()
	bank = AudioBank.build()
	print("DRAGON audio bank: %d families in %d ms" % [bank.size(), (Time.get_ticks_usec() - t0) / 1000])
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"World"
		p.unit_size = 3.0
		p.max_distance = 50.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 0.8
		add_child(p)
		_pool.append(p)
	_ui = AudioStreamPlayer.new()
	_ui.bus = &"UI"
	add_child(_ui)


func _setup_buses() -> void:
	if AudioServer.get_bus_index(&"World") != -1:
		return
	var n := AudioServer.bus_count
	AudioServer.bus_count = n + 2
	AudioServer.set_bus_name(n, &"World")
	AudioServer.set_bus_send(n, &"Master")
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.6
	rv.damping = 0.55
	rv.spread = 0.8
	rv.wet = 0.2
	rv.dry = 1.0
	AudioServer.add_bus_effect(n, rv)
	AudioServer.set_bus_name(n + 1, &"UI")
	AudioServer.set_bus_send(n + 1, &"Master")


## A random variant of a family (null if unknown).
func stream(family: StringName) -> AudioStream:
	var list: Array = bank.get(family, [])
	return null if list.is_empty() else list[randi() % list.size()]


func impact(family: StringName, pos: Vector3, loudness: float, mass: float) -> void:
	var pitch := randf_range(0.93, 1.07) * clampf(pow(0.4 / maxf(mass, 0.01), 0.06), 0.85, 1.2)
	_enqueue(family, pos, _db(loudness), pitch, loudness)


func scrape(family: StringName, pos: Vector3, loudness: float, _mass: float) -> void:
	var fam := &"scrape_stone"
	if family in [&"coin", &"metal", &"metal_heavy", &"coins_heap"]:
		fam = &"scrape_metal"
	elif family == &"wood":
		fam = &"scrape_wood"
	_enqueue(fam, pos, _db(loudness * 1.5) - 3.0, randf_range(0.9, 1.1), loudness * 0.5)


func footstep(family: StringName, pos: Vector3, loudness: float) -> void:
	var fam := &"step_stone"
	if family == &"coins_heap" or family == &"coin":
		fam = &"step_coins"
	elif family == &"wood":
		fam = &"step_wood"
	_enqueue(fam, pos, _db(loudness * 5.0) - 9.0, randf_range(0.9, 1.1), loudness)


func shatter(pos: Vector3, loudness: float) -> void:
	_enqueue(&"shatter", pos, _db(loudness * 0.6), randf_range(0.95, 1.05), loudness * 10.0)


func at(family: StringName, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	_enqueue(family, pos, volume_db, pitch, 100.0)


func ui(family: StringName, volume_db := 0.0, pitch := 1.0) -> void:
	var s := stream(family)
	if s == null:
		return
	_ui.stream = s
	_ui.volume_db = volume_db
	_ui.pitch_scale = pitch
	_ui.play()


func _db(loudness: float) -> float:
	return linear_to_db(clampf(loudness, 0.02, 4.0)) + 2.0


func _enqueue(family: StringName, pos: Vector3, db: float, pitch: float, prio: float) -> void:
	if Run.phase == Run.Phase.SETTLING or not bank.has(family):
		return
	_queue.append({"f": family, "p": pos, "db": db, "pitch": pitch, "prio": prio})


func _process(_delta: float) -> void:
	if _queue.is_empty():
		return
	if _queue.size() > MAX_PER_FRAME:
		_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.prio > b.prio)
	for i in mini(MAX_PER_FRAME, _queue.size()):
		var q: Dictionary = _queue[i]
		var p := _pool[_next]
		_next = (_next + 1) % _pool.size()
		p.stream = stream(q.f)
		p.global_position = q.p
		p.volume_db = q.db
		p.pitch_scale = q.pitch
		p.play()
	_queue.clear()
