extends Node3D
## Art preview (development only): renders every piece of a Blender kit, auto-framed, under the game's lighting.
##   godot --path . res://tools/preview.tscn -- kit=arch out=/abs/dir [only=a,b] [gold=1]
## gold=1 renders a patch of the coin-sea shader instead.

var _args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.45, 0.4)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.2, 0.14, 0.09)
	sky_mat.sky_horizon_color = Color(0.7, 0.45, 0.22)
	sky_mat.ground_horizon_color = Color(0.5, 0.32, 0.16)
	sky_mat.ground_bottom_color = Color(0.2, 0.13, 0.08)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.6, 0.0)
	sun.light_energy = 0.6
	sun.light_color = Color(1.0, 0.85, 0.7)
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.3, -2.4, 0.0)
	fill.light_energy = 0.25
	fill.light_color = Color(0.6, 0.7, 1.0)
	add_child(fill)
	_run.call_deferred()


func _run() -> void:
	var out: String = _args.get("out", "/tmp")
	DirAccess.make_dir_recursive_absolute(out)
	var cam := Camera3D.new()
	cam.fov = 50.0
	add_child(cam)
	cam.current = true
	if _args.has("gold"):
		var pm := PlaneMesh.new()
		pm.size = Vector2(6, 6)
		pm.subdivide_width = 20
		pm.subdivide_depth = 20
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = MatLib.get_mat("gold_coins")
		add_child(mi)
		var l := OmniLight3D.new()
		l.position = Vector3(0.5, 1.2, 0.4)
		l.light_color = Color(1.0, 0.7, 0.4)
		l.light_energy = 2.0
		l.omni_range = 5.0
		add_child(l)
		for v in [[Vector3(0, 0.9, 1.4), Vector3(0, 0, 0), "gold_near"], [Vector3(0, 2.4, 4.0), Vector3(0, 0, -1), "gold_far"]]:
			cam.look_at_from_position(v[0], v[1])
			await _shot(out + "/" + v[2] + ".png")
		get_tree().quit()
		return
	var kit: String = _args.get("kit", "arch")
	var only: PackedStringArray = (_args["only"] as String).split(",") if _args.has("only") else PackedStringArray()
	for piece in Kit.pieces(kit):
		if only.size() > 0 and not only.has(piece):
			continue
		var mi := Kit.instance(kit, piece)
		add_child(mi)
		var aabb := mi.get_aabb()
		var c := aabb.get_center()
		var r := aabb.size.length() * 0.5
		var dir := Vector3(0.55, 0.35, 1.0).normalized()
		cam.near = maxf(0.005, r * 0.01)
		cam.far = r * 20.0
		cam.look_at_from_position(c + dir * r * 2.2, c)
		await _shot("%s/%s_%s.png" % [out, kit, piece])
		mi.queue_free()
	get_tree().quit()


func _shot(path: String) -> void:
	for i in 6:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("PREVIEW ", path)
