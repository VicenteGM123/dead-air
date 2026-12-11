class_name MatLib
## The game's materials, by name. The Blender kits (dragon/blender/) only name their material slots; Kit replaces
## every slot with MatLib.get(<name>) when a model is loaded, so the look lives here and in assets/shaders/.

static var _cache := {}
static var _noise: Texture2D


static func noise() -> Texture2D:
	if _noise == null:
		_noise = load("res://assets/textures/noise_rgba.png")
	return _noise


static func get_mat(mat_name: String) -> Material:
	if _cache.has(mat_name):
		return _cache[mat_name]
	var m := _make(mat_name)
	m.resource_name = mat_name
	_cache[mat_name] = m
	return m


static func _make(n: String) -> Material:
	match n:
		"stone":
			return _stone(Color(0.6, 0.55, 0.48), Color(0.68, 0.62, 0.53), 1.0, 0.3)
		"stone_trim":
			return _stone(Color(0.8, 0.75, 0.66), Color(0.86, 0.8, 0.7), 0.0, 0.18)
		"stone_dark":
			return _stone(Color(0.33, 0.31, 0.3), Color(0.38, 0.35, 0.33), 0.6, 0.3)
		"stone_floor":
			return _stone(Color(0.62, 0.57, 0.5), Color(0.7, 0.64, 0.55), 0.0, 0.3)
		"stone_warm":
			return _stone(Color(0.7, 0.62, 0.52), Color(0.77, 0.68, 0.57), 0.0, 0.28)
		"gold_trim", "gold":
			return _metal(Color(1.0, 0.78, 0.34), 0.28, 0.06)
		"gold_bright":
			return _metal(Color(1.0, 0.82, 0.4), 0.2, 0.1)
		"silver":
			return _metal(Color(0.86, 0.87, 0.9), 0.25, 0.0)
		"bronze":
			return _metal(Color(0.66, 0.43, 0.24), 0.42, 0.0)
		"iron":
			return _metal(Color(0.3, 0.3, 0.32), 0.55, 0.0)
		"steel":
			return _metal(Color(0.72, 0.74, 0.78), 0.28, 0.0)
		"coal":
			var sm := ShaderMaterial.new()
			sm.shader = load("res://assets/shaders/coal.gdshader")
			sm.set_shader_parameter(&"noise_tex", noise())
			return sm
		"lamp_glow":
			var g := StandardMaterial3D.new()
			g.albedo_color = Color(1.0, 0.8, 0.5)
			g.emission_enabled = true
			g.emission = Color(1.0, 0.66, 0.32)
			g.emission_energy_multiplier = 4.0
			return g
		"gold_coins":
			var gc := ShaderMaterial.new()
			gc.shader = load("res://assets/shaders/gold_coins.gdshader")
			gc.set_shader_parameter(&"noise_tex", noise())
			return gc
		"wood":
			return _wood(Color(0.56, 0.38, 0.25))
		"wood_dark":
			return _wood(Color(0.38, 0.25, 0.16))
		"leather":
			return _plain(Color(0.24, 0.14, 0.085), 0.72, true)
		"cloth_red":
			return _cloth(Color(0.62, 0.1, 0.08))
		"cloth_blue":
			return _cloth(Color(0.1, 0.22, 0.58))
		"paint_blue":
			return _stone(Color(0.1, 0.2, 0.5), Color(0.13, 0.25, 0.56), 0.0, 0.12)
		"ceiling_sky":
			var cs := ShaderMaterial.new()
			cs.shader = load("res://assets/shaders/ceiling_sky.gdshader")
			cs.set_shader_parameter(&"noise_tex", noise())
			return cs
		"candle":
			var cw := _plain(Color(0.95, 0.88, 0.72), 0.6, false)
			cw.emission_enabled = true
			cw.emission = Color(1.0, 0.7, 0.4) * 0.15
			return cw
		"black":
			return _plain(Color(0.02, 0.018, 0.016), 1.0, false)
		"ceramic":
			return _plain(Color(0.78, 0.6, 0.45), 0.45, true)
		"ruby":
			return _gem(Color(0.95, 0.08, 0.14))
		"emerald":
			return _gem(Color(0.08, 0.8, 0.35))
		"sapphire":
			return _gem(Color(0.12, 0.3, 1.0))
		"gem":
			return _gem(Color(0.9, 0.95, 1.0))
		"glaze_blue":
			var gz := _plain(Color(0.07, 0.17, 0.48), 0.18, true)
			gz.clearcoat_enabled = true
			gz.clearcoat = 0.8
			gz.clearcoat_roughness = 0.1
			return gz
		"pearl":
			return _plain(Color(0.92, 0.9, 0.85), 0.3, false)
	push_warning("MatLib: unknown material '%s'" % n)
	return _plain(Color(1, 0, 1), 0.5, false)


static func _stone(base: Color, alt: Color, veins: float, crack := 0.55) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/stone.gdshader")
	m.set_shader_parameter(&"noise_tex", noise())
	m.set_shader_parameter(&"nrm_tex", load("res://assets/textures/noise_nrm.png"))
	m.set_shader_parameter(&"base_color", base)
	m.set_shader_parameter(&"alt_color", alt)
	m.set_shader_parameter(&"vein_amount", veins)
	m.set_shader_parameter(&"crack_amount", crack)
	return m


static func _metal(c: Color, rough: float, glow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = 1.0
	m.metallic_specular = 0.6
	m.roughness = rough
	m.roughness_texture = noise()
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3(6, 6, 6)
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c * glow
	return m


## Oak: warm, with grain and plank seams (assets/textures/wood.png, projected in the piece's own space).
static func _wood(c: Color) -> StandardMaterial3D:
	var m := _plain(c, 0.72, true)
	m.albedo_texture = load("res://assets/textures/wood.png")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3(0.7, 0.7, 0.7)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Cloth: matte, lit from behind a little (thin banners glow where the light comes through).
static func _cloth(c: Color) -> StandardMaterial3D:
	var m := _plain(c, 0.92, false)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = c * 0.6
	return m


static func _plain(c: Color, rough: float, vc: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.vertex_color_use_as_albedo = vc
	return m


static func _gem(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, 0.82)
	m.metallic = 0.2
	m.roughness = 0.05
	m.metallic_specular = 1.0
	m.emission_enabled = true
	m.emission = c * 0.35
	m.rim_enabled = true
	m.rim = 0.6
	m.rim_tint = 0.8
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.02
	return m
