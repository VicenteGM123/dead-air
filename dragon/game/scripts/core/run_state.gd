extends Node
## One run ("partida"): seed, money, phase and the lose / restart flow (autoload "Run").
##
## Everything here resets when a run is lost: there is no meta-progression yet (design doc, "Pending decisions").
## Debug arguments after "--" on the command line are parsed into `args`
## (e.g. `godot --path dragon/game -- seed=42 debug=1`); in the browser, from the address (`?seed=42&debug=1`).

signal run_started(run_seed: int)
signal money_changed(money: int, delta: int)
signal treasure_sold(value: int, position: Vector3, name_key: String)
signal phase_changed(phase: int)
signal run_lost(money_lost: int)
signal run_escaped(money: int)

enum Phase {
	SETTLING, ## The level was just built: physics settles behind the fade, noise is muted.
	PLAYING,
	LOST, ## The dragon woke up. Waiting for the player to restart.
	ESCAPED, ## The dwarf opened the gate with the dragon's key and got away. Waiting for the player to play again.
}

var args := {}
var phase := Phase.SETTLING
var run_seed := 0
var money := 0
var sold_count := 0
var run_index := 0
## Seconds spent in PLAYING this run.
var play_time := 0.0
## Forced seed from the command line (seed=N): every restart reuses it.
var _fixed_seed := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var raw := Array(OS.get_cmdline_user_args())
	# In the browser the same arguments come from the page address: .../dragon/web/?seed=3&at=vault&debug=1
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search", true)
		if q is String and (q as String).length() > 1:
			for part in (q as String).substr(1).split("&", false):
				raw.append(part.uri_decode())
	for a: String in raw:
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("seed"):
		_fixed_seed = int(args["seed"])


func _physics_process(delta: float) -> void:
	if phase == Phase.PLAYING:
		play_time += delta


## Called by main.gd every time the scene (re)loads.
func begin_run() -> void:
	run_index += 1
	run_seed = _fixed_seed if _fixed_seed >= 0 else randi() % 1000000
	money = 0
	sold_count = 0
	play_time = 0.0
	set_phase(Phase.SETTLING)
	run_started.emit(run_seed)


func set_phase(p: Phase) -> void:
	if phase == p:
		return
	phase = p
	phase_changed.emit(p)


func is_playing() -> bool:
	return phase == Phase.PLAYING


func add_money(value: int, where: Vector3, name_key: String) -> void:
	money += value
	sold_count += 1
	money_changed.emit(money, value)
	treasure_sold.emit(value, where, name_key)


## The dragon woke up: everything gathered this run is lost.
func lose() -> void:
	if phase == Phase.LOST:
		return
	set_phase(Phase.LOST)
	run_lost.emit(money)


## The dwarf walked out through the unlocked gate: the run is won with everything sold so far.
func escape() -> void:
	if phase != Phase.PLAYING:
		return
	set_phase(Phase.ESCAPED)
	run_escaped.emit(money)


## The run is over (lost or escaped): the end card waits for a click to start a new one.
func is_over() -> bool:
	return phase == Phase.LOST or phase == Phase.ESCAPED


func restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func arg_bool(key: String) -> bool:
	return args.has(key) and args[key] != "0"
