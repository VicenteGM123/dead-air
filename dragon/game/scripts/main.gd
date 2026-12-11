extends Node3D
## Builds one run: the level, the dragon, this run's treasure layout, the dwarf (body, view, hands) and the HUD.
## The piles settle for SETTLE_TIME behind a black fade with noise muted, then whatever is at rest is put to sleep
## and the run starts. Losing reloads this scene with a new seed (Run.restart()).
##
## Debug arguments (after "--", or in the page address in the browser): seed=N (fixed layout), debug=1 (F3 panel
## open), at=vault|dragon|key|gate (start there), test=<name> (tools/test_runner.gd), shots=1 (tools/shots.gd renders
## screenshots and quits).

const SETTLE_TIME := 1.6

var level: Level
var dragon: Dragon
var layout: LairLayout
var player: Player
var cam: PlayerCamera
var hands: HandsController
var hud: Hud
var _settle := 0.0
var _fade: ColorRect


func _ready() -> void:
	Run.begin_run()
	NoiseBus.clear()
	var t0 := Time.get_ticks_msec()
	level = Level.new()
	level.name = "Level"
	add_child(level)
	level.build()

	dragon = Dragon.new()
	dragon.name = "Dragon"
	dragon.position = Level.DRAGON_POS
	dragon.rotation.y = Level.DRAGON_YAW
	add_child(dragon)
	dragon.room_factor = level.room_factor

	layout = LairLayout.new()
	layout.name = "Treasures"
	add_child(layout)
	layout.build(level, dragon, Run.run_seed)

	player = Player.new()
	player.name = "Dwarf"
	player.position = Level.SPAWN
	cam = PlayerCamera.new()
	cam.name = "View"
	cam.player = player
	player.cam = cam
	add_child(player)
	add_child(cam)
	cam.current = true
	hands = HandsController.new()
	hands.name = "Hands"
	add_child(hands)
	hands.setup(player, cam, (load("res://data/hands/dwarf_hands.tres") as HandConfig).duplicate())
	player.hands = hands
	dragon.player = player
	hands.grabbed.connect(func(_h: Hand, b: RigidBody3D) -> void: Sfx.at(&"grab", b.global_position, -16.0, randf_range(0.9, 1.1)))
	hands.released.connect(func(_h: Hand, b: RigidBody3D, slipped: bool) -> void:
		if is_instance_valid(b):
			Sfx.at(&"release", b.global_position, -12.0 if slipped else -18.0, 0.8 if slipped else 1.0))

	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(hands, dragon, player, layout)
	_make_fade()
	var gate := _InputGate.new()
	gate.main = self
	add_child(gate)
	if Run.args.has("at"):
		_start_at(String(Run.args["at"]))
	print("DRAGON run %d seed %d: %d treasures worth %d, built in %d ms" % [Run.run_index, Run.run_seed, layout.spawned.size(), layout.total_value(), Time.get_ticks_msec() - t0])
	if Run.args.has("test"):
		var tr_script: GDScript = load("res://tools/test_runner.gd")
		var runner: Node = tr_script.new()
		runner.set(&"main", self)
		add_child(runner)
	if Run.args.has("shots"):
		var sh_script: GDScript = load("res://tools/shots.gd")
		var shots: Node = sh_script.new()
		shots.set(&"main", self)
		add_child(shots)


## Debug (at=<place>): starts the dwarf somewhere else, looking at what matters there.
func _start_at(place: String) -> void:
	var spots := {
		"vault": [Vector3(0.0, -2.4, -19.0), Vector3(0.0, -1.5, -40.0)],
		"dragon": [Vector3(0.8, -2.4, -33.5), dragon.head_position()],
		"key": [Vector3(2.2, -2.4, -35.0), dragon.head_position()],
		"gate": [Vector3(0.0, 0.0, 5.0), Vector3(0.0, 1.0, Level.DUNGEON.end.y)],
	}
	if not spots.has(place):
		return
	player.position = spots[place][0]
	cam.look_at_point(spots[place][1])


func _make_fade() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 20
	add_child(cl)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.015, 0.012, 1.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_fade)


func _physics_process(dt: float) -> void:
	if Run.phase != Run.Phase.SETTLING:
		return
	_settle += dt
	if _settle >= SETTLE_TIME:
		var asleep := 0
		for t in layout.spawned:
			# The hoard has lain here for centuries: whatever is only creeping now is at rest.
			if is_instance_valid(t) and t.linear_velocity.length() < 0.4 and t.angular_velocity.length() < 2.0:
				t.sleeping = true
				asleep += 1
		print("DRAGON settled: %d / %d treasures at rest" % [asleep, layout.spawned.size()])
		Run.set_phase(Run.Phase.PLAYING)
		# In the browser the pointer can only be captured from a click ("Click to play"); asking earlier is refused.
		if not Run.args.has("test") and not Run.args.has("shots") and not OS.has_feature("web"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if Run.phase != Run.Phase.SETTLING and _fade.color.a > 0.0:
		_fade.color.a = move_toward(_fade.color.a, 0.0, delta * 1.4)


## Mouse capture, pause (Esc) and restart; keeps working while the tree is paused.
class _InputGate extends Node:
	var main: Node

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _unhandled_input(event: InputEvent) -> void:
		if Run.is_over():
			var hud: Hud = main.get(&"hud")
			var go: bool = (event is InputEventMouseButton and event.pressed) or event.is_action_pressed(&"ui_accept")
			if go and hud.can_restart():
				Run.restart()
			return
		if event.is_action_pressed(&"pause"):
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().paused = true
		elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if Run.is_playing():
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_tree().paused = false
				get_viewport().set_input_as_handled()
