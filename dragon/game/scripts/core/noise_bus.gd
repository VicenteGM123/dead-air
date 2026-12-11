extends Node
## Noise bus (autoload "NoiseBus"). Anything that makes noise calls report(); listeners (the dragon) connect to
## `noise`. Reports made during the physics step (from _integrate_forces) are queued and dispatched once per
## physics frame, so listeners never run inside the physics callbacks.
##
## While the run is not PLAYING (the level is settling, or the run is lost) reports are dropped: the initial
## settling of the piles must never count against the player.

signal noise(event: NoiseEvent)

## Below this source loudness a report is ignored outright (micro-vibrations, resting jitter).
const MIN_LOUDNESS := 0.02
## The most recent events, newest last (debug overlay).
const HISTORY_SIZE := 8

var history: Array[NoiseEvent] = []
var _queue: Array[NoiseEvent] = []


func _ready() -> void:
	process_physics_priority = -100 # dispatch before the gameplay nodes of this frame


func report(kind: NoiseEvent.Kind, pos: Vector3, loudness: float, source: Object = null, family := &"") -> void:
	if loudness < MIN_LOUDNESS or not Run.is_playing():
		return
	_queue.append(NoiseEvent.make(kind, pos, loudness, source, family))


func _physics_process(_delta: float) -> void:
	if _queue.is_empty():
		return
	var q := _queue
	_queue = []
	for e in q:
		history.append(e)
		if history.size() > HISTORY_SIZE:
			history.pop_front()
		noise.emit(e)


func clear() -> void:
	_queue.clear()
	history.clear()
