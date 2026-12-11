class_name KeyGlow
extends Node3D
## What makes the dragon's key the thing you want: a warm pulsing light, a soft halo that reads from across the hall
## and little glints around it. Purely visual (no collision); it follows the key wherever it is carried.

var _key: Treasure
var _light: OmniLight3D
var _halo: MeshInstance3D
var _halo_mat: StandardMaterial3D
var _beam: MeshInstance3D
var _beam_mat: ShaderMaterial
var _beam_a := 0.6
## Once picked up, the beam is gone for good (you know where the key is now).
var _taken := false
var _t := 0.0


static func attach(key: Treasure) -> KeyGlow:
	var g := KeyGlow.new()
	g.name = "Glow"
	g._key = key
	key.add_child(g)
	g._build()
	return g


func _build() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.76, 0.38)
	_light.light_energy = 1.0
	_light.omni_range = 2.8
	_light.omni_attenuation = 1.4
	_light.light_specular = 1.0
	_light.position = Vector3(0.0, 0.25, 0.1)
	add_child(_light)
	_halo = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	_halo.mesh = q
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo_mat.albedo_texture = Fx._soft_dot()
	_halo_mat.albedo_color = Color(1.0, 0.72, 0.3, 0.5)
	_halo_mat.disable_receive_shadows = true
	_halo.material_override = _halo_mat
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.position = Vector3(0.0, 0.03, 0.15) # on the ruby in the bow
	add_child(_halo)
	Fx.sparkles(self, Vector3(0.0, 0.05, 0.02), 0.28)
	# A faint column of golden light rising from it: seen from below the paw and from across the hall.
	_beam = MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(0.5, 2.6)
	bq.center_offset = Vector3(0.0, 1.3, 0.0)
	_beam.mesh = bq
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = load("res://assets/shaders/key_beam.gdshader")
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.top_level = true # stays upright however the key lies
	add_child(_beam)


func _process(delta: float) -> void:
	_t += delta
	var held := _key != null and _key.held > 0
	var pulse := 0.5 + 0.5 * sin(_t * 2.4)
	_light.light_energy = lerpf(0.7, 1.5, pulse) * (0.6 if held else 1.0)
	# In the hands it is right in front of the eyes: a smaller, fainter halo.
	var size := lerpf(0.8, 1.05, pulse) * (0.35 if held else 1.0)
	_halo.scale = Vector3.ONE * size
	_halo_mat.albedo_color.a = lerpf(0.35, 0.6, pulse) * (0.5 if held else 1.0)
	# The beam marks where the key lies; once taken it fades (you know where it is).
	_beam.global_position = global_position
	_taken = _taken or held
	_beam_a = move_toward(_beam_a, 0.0 if _taken else lerpf(0.5, 0.75, pulse), delta * 2.0)
	_beam_mat.set_shader_parameter(&"strength", _beam_a)
	_beam.visible = _beam_a > 0.001
