class_name Fx
## Small visual effects built from code: fire, embers, dust motes in a light shaft. Shared materials are cached.

static var _cache := {}


## A fire (flames + embers) of `size` metres (0.25 = torch, 0.6 = brazier) at `pos` under `parent`.
static func fire(parent: Node3D, pos: Vector3, size: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var flames := GPUParticles3D.new()
	flames.amount = int(clampf(size * 60.0, 14, 48))
	flames.lifetime = 0.55 + size * 0.5
	flames.preprocess = 1.0
	flames.local_coords = false
	flames.draw_pass_1 = _flame_quad(size)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.35
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = size * 1.2
	pm.initial_velocity_max = size * 2.2
	pm.gravity = Vector3(0, size * 1.5, 0)
	pm.scale_min = 0.7
	pm.scale_max = 1.2
	pm.scale_curve = _curve_tex([Vector2(0, 0.4), Vector2(0.25, 1.0), Vector2(1, 0.0)])
	pm.color_ramp = _ramp([Color(1.0, 0.85, 0.5, 0.0), Color(1.0, 0.62, 0.22, 0.55), Color(0.95, 0.32, 0.06, 0.4), Color(0.5, 0.08, 0.02, 0.0)], [0.0, 0.15, 0.5, 1.0])
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -60.0
	pm.angular_velocity_max = 60.0
	flames.process_material = pm
	flames.visibility_aabb = AABB(Vector3(-1, -0.5, -1) * size * 3.0, Vector3(2, 3, 2) * size * 3.0)
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flames)
	var embers := GPUParticles3D.new()
	embers.amount = int(clampf(size * 30.0, 6, 24))
	embers.lifetime = 2.2
	embers.preprocess = 2.0
	embers.draw_pass_1 = _ember_quad()
	var em := ParticleProcessMaterial.new()
	em.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	em.emission_sphere_radius = size * 0.4
	em.direction = Vector3.UP
	em.spread = 25.0
	em.initial_velocity_min = size * 1.5
	em.initial_velocity_max = size * 3.5
	em.gravity = Vector3(0, 0.15, 0)
	em.turbulence_enabled = true
	em.turbulence_noise_strength = 1.2
	em.turbulence_noise_scale = 2.0
	em.scale_min = 0.5
	em.scale_max = 1.0
	em.color_ramp = _ramp([Color(1.0, 0.7, 0.3, 1.0), Color(1.0, 0.4, 0.1, 0.8), Color(0.8, 0.2, 0.05, 0.0)], [0.0, 0.6, 1.0])
	embers.process_material = em
	embers.visibility_aabb = AABB(Vector3(-2, -0.5, -2), Vector3(4, 6, 4))
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(embers)
	return root


## Slowly drifting dust in a box (shown where light crosses it).
static func dust(parent: Node3D, box: AABB, amount: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = box.get_center()
	p.amount = amount
	p.lifetime = 12.0
	p.preprocess = 12.0
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.025)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	q.material = m
	p.draw_pass_1 = q
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box.size * 0.5
	pm.direction = Vector3(0.2, -1.0, 0.1)
	pm.spread = 80.0
	pm.initial_velocity_min = 0.02
	pm.initial_velocity_max = 0.08
	pm.gravity = Vector3(0, -0.01, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.2
	pm.turbulence_noise_scale = 6.0
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	pm.color_ramp = _ramp([Color(1, 0.95, 0.85, 0.0), Color(1, 0.95, 0.85, 0.5), Color(1, 0.95, 0.85, 0.0)], [0.0, 0.5, 1.0])
	p.process_material = pm
	p.visibility_aabb = AABB(-box.size * 0.6, box.size * 1.2)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p


## Wisps of smoke (nostrils): drifting puffs along `dir`, emitting while `emitting` is on (the caller pulses it with
## the breath). Local to `parent` so they follow a moving head.
static func smoke(parent: Node3D, pos: Vector3, dir: Vector3, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.amount = 18
	p.lifetime = 2.4
	p.local_coords = false
	p.emitting = false
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	q.material = m
	p.draw_pass_1 = q
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.15
	pm.direction = dir.normalized()
	pm.spread = 14.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.5
	pm.damping_min = 0.2
	pm.damping_max = 0.4
	pm.gravity = Vector3(0, 0.12, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_scale = 3.0
	pm.scale_min = 0.6
	pm.scale_max = 1.0
	pm.scale_curve = _curve_tex([Vector2(0, 0.3), Vector2(1, 1.0)])
	pm.color_ramp = _ramp([Color(0.75, 0.68, 0.6, 0.0), Color(0.75, 0.68, 0.6, 0.18), Color(0.6, 0.56, 0.52, 0.0)], [0.0, 0.2, 1.0])
	p.process_material = pm
	p.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p


## A visible beam (cone mesh with the additive light_shaft shader) from `top` to `bottom`.
static func shaft(parent: Node3D, top: Vector3, bottom: Vector3, r_top: float, r_bottom: float, color: Color, strength: float) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = top.distance_to(bottom)
	cm.radial_segments = 24
	cm.rings = 6
	cm.cap_top = false
	cm.cap_bottom = false
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/light_shaft.gdshader")
	sm.set_shader_parameter(&"color", color)
	sm.set_shader_parameter(&"strength", strength)
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var up := (top - bottom).normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.transform = Transform3D(Basis(x, up, x.cross(up)), (top + bottom) * 0.5)
	parent.add_child(mi)
	return mi


static func _flame_quad(size: float) -> QuadMesh:
	var key := "flame_%.2f" % size
	if _cache.has(key):
		return _cache[key]
	var q := QuadMesh.new()
	q.size = Vector2(size * 0.7, size * 1.1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	m.albedo_color = Color(1.5, 1.25, 1.0)
	q.material = m
	_cache[key] = q
	return q


static func _ember_quad() -> QuadMesh:
	if _cache.has("ember"):
		return _cache["ember"]
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	m.albedo_color = Color(3.0, 2.4, 1.6)
	q.material = m
	_cache["ember"] = q
	return q


static func _soft_dot() -> Texture2D:
	if _cache.has("dot"):
		return _cache["dot"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	_cache["dot"] = t
	return t


static func _ramp(colors: Array, offsets: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _curve_tex(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t
