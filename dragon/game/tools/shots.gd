extends Node
## Renders a set of screenshots from fixed viewpoints and quits (visual checks while developing; needs a GPU or
## a software Vulkan / OpenGL driver, not --headless):
##   godot --path dragon/game -- seed=1 shots=/abs/output/dir [only=name,name]

var main: Node
var _dir := ""


func _ready() -> void:
	_dir = Run.args.get("shots", "1")
	if _dir == "1" or _dir.is_empty():
		_dir = OS.get_user_data_dir().path_join("shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	while Run.phase != Run.Phase.PLAYING:
		await get_tree().process_frame
	(main.dragon as Dragon).config = (main.dragon as Dragon).config.duplicate()
	(main.dragon as Dragon).config.alert_gain = 0.0
	await _frames(70)
	var only: PackedStringArray = Run.args.get("only", "").split(",", false)
	var dr: Dragon = main.dragon
	var views := [
		["dungeon", Vector3(0.6, 0, 4.3), Vector3(0.0, 1.2, -3.0), false],
		["crate", Vector3(-1.2, 0, 3.4), Vector3(-3.0, 0.3, 2.0), false],
		["corridor", Vector3(0.0, 0, -0.8), Vector3(0.0, 1.0, -9.0), false],
		["vault_reveal", Vector3(0.0, 0, -7.6), Vector3(0.0, 1.5, -40.0), false],
		["landing_edge", Vector3(3.0, 0, -12.4), Vector3(-1.0, -2.0, -26.0), false],
		["causeway", Vector3(0.0, -2.4, -19.0), Vector3(0.0, 0.5, -42.0), false],
		["gold_side", Vector3(-5.95, -2.4, -25.5), Vector3(-11.0, -1.5, -33.0), false],
		["ceiling", Vector3(0.0, -2.4, -22.0), Vector3(0.0, 15.0, -30.0), false],
		["dais", Vector3(0.6, -2.4, -32.0), dr.head_position() + Vector3(0, 1.0, 0), false],
		["dragon_head", Vector3(1.0, -2.4, -36.6), dr.head_position(), true],
		["dragon_side", Vector3(-5.5, -2.4, -33.5), dr.to_global(DragonModel.v3(DragonModel.data().chest)), false],
		["entrance_pile", Vector3(-1.5, 0, -8.0), Vector3(-1.5, 0.1, -9.2), true],
		["key", Vector3(1.6, -2.4, -35.2), (main.layout.key as Node3D).global_position, false],
		["gate", Vector3(0.3, 0.0, 5.4), (main.level as Level).gate.lock_position, false],
		# free cameras (not the dwarf's view): the whole hall and the dragon
		["overview", Vector3(0.0, 9.0, -12.0), Vector3(0.0, -1.0, -40.0), "free"],
		["dragon_profile", Vector3(-9.0, 2.5, -38.0), Vector3(1.0, -1.0, -46.0), "free"],
		["dragon_front", Vector3(1.5, 1.0, -31.0), Vector3(0.0, 0.0, -42.0), "free"],
		["key_top", (main.layout.key as Node3D).global_position + Vector3(2.0, 1.6, 2.2), (main.layout.key as Node3D).global_position, "free"],
	]
	for p in main.layout.placements:
		var o: Vector3 = p.position
		var to_face: Vector3 = p.face - o
		to_face.y = 0.0
		views.append(["pile_" + String(p.name), o + to_face.normalized() * 1.25, o + Vector3(0, 0.2, 0), true])
	for v in views:
		if not only.is_empty() and not only.has(v[0]):
			continue
		await _view(v[0], v[1], v[2], v[3])
	if only.is_empty() or only.has("hold"):
		await _hold_shot()
	print("SHOTS written to ", _dir)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _view(shot_name: String, pos: Vector3, look: Vector3, crouch: Variant) -> void:
	var cam: PlayerCamera = main.cam
	if crouch is String:
		var follow := cam.player
		cam.player = null
		cam.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(look, Vector3.UP)
		await _frames(int(Run.args.get("settle", "24")))
		await _save(shot_name)
		cam.player = follow
		return
	var p: Player = main.player
	p.debug_crouch = crouch
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	await _frames(int(Run.args.get("settle", "24")))
	(main.cam as PlayerCamera).look_at_point(look)
	await _frames(8)
	await _save(shot_name)


func _hold_shot() -> void:
	var p: Player = main.player
	p.debug_crouch = false
	var hands: HandsController = main.hands
	var g: Treasure = null
	for t in get_tree().get_nodes_in_group(&"treasure"):
		if (t as Treasure).data.id == &"goblet" and (t as Treasure).global_position.distance_to(Vector3(-1.5, 0, -9.2)) < 1.5:
			g = t
			break
	if g == null:
		return
	p.global_position = g.global_position + Vector3(0.3, 0.0, 0.85)
	p.global_position.y = 0.0
	p.reset_physics_interpolation()
	await _frames(20)
	(main.cam as PlayerCamera).look_at_point(g.global_position + Vector3(0, 0.12, 0))
	await _frames(3)
	hands.debug_buttons[&"grab_right"] = true
	await _frames(30)
	(main.cam as PlayerCamera).pitch += 0.35
	await _frames(60)
	_save("hold")
	hands.debug_buttons[&"grab_left"] = true
	await _frames(5)
	(main.cam as PlayerCamera).yaw += 0.5
	(main.cam as PlayerCamera).pitch -= 0.2
	await _frames(60)
	main.hud.set(&"_debug_on", true)
	await _frames(10)
	_save("hold_reaching_debug")


func _save(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _dir.path_join(shot_name + ".png")
	img.save_png(path)
	print("SHOT ", path)
