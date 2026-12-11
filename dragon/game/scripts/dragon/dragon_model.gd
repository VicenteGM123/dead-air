class_name DragonModel
extends Node3D
## The dragon's body: a skinned mesh built in Blender (dragon/blender/build_dragon.py → assets/models/dragon.glb)
## plus its game data (dragon.json, in this node's local space: collider spheres, eyes, nostrils, bait spots).
## Builds the static collision (group "dragon", layer DRAGON), the eyeballs and lids, nostril smoke, and exposes a
## small pose API that Dragon drives every frame: breath, tail, head (lift / turn), eyes, inner fire.
##
## The pose is applied on top of the rest pose bone by bone; the collision stays at the rest pose (the dragon only
## really moves once it is awake, and then the run is over).

const GLB := "res://assets/models/dragon.glb"
const JSON_PATH := "res://assets/models/dragon.json"
const EYE_R := 0.15
const LID_COLOR := Color(0.16, 0.035, 0.03)

static var _data := {}

var skeleton: Skeleton3D
var collider: StaticBody3D
var head_node: Node3D ## between the eyes; follows the head bone (hearing, attention)
var eyes: Array[Node3D] = []
var _lids: Array[Node3D] = [] ## [upper, lower] per eye
var _eye_mat: ShaderMaterial
var _scales: ShaderMaterial
var _smoke: Array[GeometryInstance3D] = []
var _bone := {}
var _rest := {} ## name -> rest Transform3D (local to parent)
var _rest_global := {} ## name -> global rest Basis (skeleton space)
var _fire_light: OmniLight3D


## dragon.json, parsed once (Level reads it too, to press the gold into a nest under the body).
static func data() -> Dictionary:
	if _data.is_empty():
		var txt := FileAccess.get_file_as_string(JSON_PATH)
		var d: Variant = JSON.parse_string(txt)
		assert(d is Dictionary, "dragon.json missing or broken")
		_data = d
	return _data


static func v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func build() -> void:
	var d := data()
	var scene: Node3D = (load(GLB) as PackedScene).instantiate()
	scene.name = "Mesh"
	add_child(scene)
	skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	for i in skeleton.get_bone_count():
		var n := skeleton.get_bone_name(i)
		_bone[n] = i
		_rest[n] = skeleton.get_bone_rest(i)
		_rest_global[n] = skeleton.get_bone_global_rest(i).basis
	_materials(scene)
	_build_collider(d)
	_build_head(d)


func _materials(scene: Node) -> void:
	var noise: Texture2D = load("res://assets/textures/noise_rgba.png")
	_scales = ShaderMaterial.new()
	_scales.shader = load("res://assets/shaders/dragon_scales.gdshader")
	_scales.set_shader_parameter(&"noise_tex", noise)
	var horn := ShaderMaterial.new()
	horn.shader = load("res://assets/shaders/dragon_horn.gdshader")
	var membrane := ShaderMaterial.new()
	membrane.shader = load("res://assets/shaders/dragon_membrane.gdshader")
	membrane.set_shader_parameter(&"noise_tex", noise)
	var by_name := {"dragon_scales": _scales, "dragon_horn": horn, "dragon_membrane": membrane}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var key := m.resource_name if m else ""
			mi.set_surface_override_material(s, by_name.get(key, _scales))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _build_collider(d: Dictionary) -> void:
	collider = StaticBody3D.new()
	collider.name = "DragonBody"
	collider.collision_layer = Layers.DRAGON
	collider.collision_mask = 0
	collider.add_to_group(&"dragon")
	collider.set_meta(&"surface", load("res://data/materials/dragon_hide.tres"))
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	collider.physics_material_override = pm
	add_child(collider)
	for s: Array in d.spheres:
		var sh := SphereShape3D.new()
		sh.radius = s[3]
		var cs := CollisionShape3D.new()
		cs.shape = sh
		cs.position = Vector3(s[0], s[1], s[2])
		collider.add_child(cs)
	# A flat rest on top of the right forepaw, where the key lies. It is part of the dragon: dragging the key across
	# it is touching the dragon; lifting it straight off is not.
	if d.has("key_rest"):
		var bs := BoxShape3D.new()
		bs.size = v3(d.key_rest.size)
		var kcs := CollisionShape3D.new()
		kcs.name = "KeyRest"
		kcs.shape = bs
		kcs.transform = key_rest_local().translated_local(Vector3(0.0, -bs.size.y * 0.5, 0.0))
		collider.add_child(kcs)


func _attach(bone: String) -> BoneAttachment3D:
	var ba := BoneAttachment3D.new()
	ba.name = "At_" + bone
	ba.bone_name = bone
	skeleton.add_child(ba)
	ba.transform = skeleton.get_bone_global_pose(_bone[bone])
	return ba


## A node under the bone's attachment that sits at `local` (dragon space, rest pose) with basis `b`.
func _on_bone(ba: BoneAttachment3D, bone: String, xf: Transform3D) -> Node3D:
	var n := Node3D.new()
	n.transform = skeleton.get_bone_global_rest(_bone[bone]).affine_inverse() * xf
	ba.add_child(n)
	return n


func _build_head(d: Dictionary) -> void:
	var ba := _attach("head")
	head_node = _on_bone(ba, "head", Transform3D(Basis(), v3(d.head)))
	head_node.name = "HeadPoint"
	_eye_mat = ShaderMaterial.new()
	_eye_mat.shader = load("res://assets/shaders/dragon_eye.gdshader")
	var ball := SphereMesh.new()
	ball.radius = EYE_R
	ball.height = EYE_R * 2.0
	ball.radial_segments = 24
	ball.rings = 12
	var lid_meshes := {1.0: _lid_mesh(EYE_R * 1.08), -1.0: _lid_mesh(EYE_R * 1.05)}
	var lid_mat := StandardMaterial3D.new()
	lid_mat.albedo_color = LID_COLOR
	lid_mat.roughness = 0.45
	lid_mat.metallic = 0.2
	lid_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lid_mat.rim_enabled = true
	lid_mat.rim = 0.3
	for k in d.eyes.size():
		var out := v3(d.eye_out[k]).normalized()
		var up := (Vector3.UP - out * out.y).normalized()
		var b := Basis(up.cross(out), up, out)
		var eye := _on_bone(ba, "head", Transform3D(b, v3(d.eyes[k])))
		eye.name = "Eye%d" % k
		var em := MeshInstance3D.new()
		em.mesh = ball
		em.material_override = _eye_mat
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye.add_child(em)
		eyes.append(eye)
		for side in [1.0, -1.0]:
			var lid := Node3D.new()
			eye.add_child(lid)
			var lm := MeshInstance3D.new()
			lm.mesh = lid_meshes[side]
			lm.material_override = lid_mat
			lid.add_child(lm)
			lid.set_meta(&"side", side)
			_lids.append(lid)
	for k in d.nostrils.size():
		var sdir := v3(d.snout_dir)
		var p := _on_bone(ba, "head", Transform3D(Basis(), v3(d.nostrils[k])))
		# the smoke drifts forward and down out of the nostrils, then rises
		var sm := Fx.smoke(p, Vector3.ZERO, skeleton.get_bone_global_rest(_bone["head"]).basis.inverse() * sdir, 0.35)
		_smoke.append(sm)
	# The fire inside lights the gold under the chest when it stirs.
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.45, 0.12)
	_fire_light.light_energy = 0.0
	_fire_light.omni_range = 7.0
	_fire_light.position = v3(d.chest) + Vector3(0, -1.5, 0)
	add_child(_fire_light)
	set_eyes(0.0)


## Spherical cap over the +Z half of a sphere of radius r (an eyelid; rotated about X to open).
static func _lid_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 8
	var segs := 20
	var pts := []
	for i in rings + 1:
		var polar := PI * 0.5 * i / rings # 0 at +Z, pi/2 at the rim
		var row := []
		for j in segs + 1:
			var a := TAU * j / segs
			row.append(Vector3(sin(polar) * cos(a), sin(polar) * sin(a), cos(polar)) * r)
		pts.append(row)
	for i in rings:
		for j in segs:
			var a: Vector3 = pts[i][j]
			var b: Vector3 = pts[i][j + 1]
			var c: Vector3 = pts[i + 1][j]
			var e: Vector3 = pts[i + 1][j + 1]
			for v in [a, c, b, b, c, e]:
				st.set_normal(v.normalized())
				st.add_vertex(v)
	return st.commit()


# --- pose API (Dragon calls these every frame) ---------------------------------------------------------------

func _pose(bone: String, rot: Quaternion, scl := Vector3.ONE) -> void:
	var i: int = _bone[bone]
	var r: Transform3D = _rest[bone]
	skeleton.set_bone_pose_rotation(i, r.basis.get_rotation_quaternion() * rot)
	skeleton.set_bone_pose_scale(i, scl)


## Rotation of `angle` about a skeleton-space axis, expressed in the bone's own frame (rest pose).
func _about(bone: String, axis: Vector3, angle: float) -> Quaternion:
	var local: Vector3 = (_rest_global[bone] as Basis).inverse() * axis
	return Quaternion(local.normalized(), angle)


## Bone direction in skeleton space (rest).
func _dir(bone: String) -> Vector3:
	return (_rest_global[bone] as Basis).y.normalized()


## `b` 0..1 through the breath (1 = full lungs), `amp` relative chest swell. Only the ribcage bone swells; the
## next bone undoes the scale so the neck, legs and wings keep their size.
func set_breath(b: float, amp: float) -> void:
	var s := 1.0 + amp * b
	_pose("spine1", Quaternion.IDENTITY, Vector3(s, 1.0, s))
	_pose("spine2", Quaternion.IDENTITY, Vector3(1.0 / s, 1.0, 1.0 / s))


## Tail sway: a wave running down the tail; `amp` in radians at the tip.
func set_tail(t: float, amp: float, speed: float) -> void:
	var n := 10
	for i in n:
		var k := float(i) / (n - 1)
		var a := sin(t * speed - k * 2.4) * amp * (0.15 + 0.85 * k) / n * 2.2
		var lift := absf(sin(t * speed * 0.5 - k * 1.7)) * amp * 0.25 * k / n * 2.2
		var name := "tail%d" % i
		_pose(name, _about(name, Vector3.UP, a) * _about(name, _dir(name).cross(Vector3.UP), lift))


## Neck and head: `lift` raises the head (radians spread over the neck), `yaw` turns it (radians, + = left),
## `jerk` a small startled shake.
func set_head(lift: float, yaw: float, jerk: float) -> void:
	var bones := ["neck0", "neck1", "neck2", "neck3"]
	var w := [0.18, 0.3, 0.32, 0.2]
	for i in bones.size():
		var nb: String = bones[i]
		var side := _dir(nb).cross(Vector3.UP)
		_pose(nb, _about(nb, Vector3.UP, yaw * w[i]) * _about(nb, side, (lift + jerk) * w[i] * 1.6))
	# The head stays nearly level while the neck rises (it looks ahead rather than at the ceiling).
	var hs := _dir("head").cross(Vector3.UP)
	_pose("head", _about("head", hs, -lift * 0.55 - jerk * 0.5))


## How open the eyes are (0 shut, 1 wide) and where they look (world point, optional).
func set_eyes(open: float, look := Vector3.INF) -> void:
	var o := clampf(open, 0.0, 1.0)
	for lid in _lids:
		var side: float = lid.get_meta(&"side")
		# Shut, both caps reach past the front; open, they roll back above and below a narrow almond.
		var ang := lerpf(1.45, 2.0 if side > 0.0 else 1.78, o)
		lid.rotation = Vector3(-ang * side, 0.0, 0.0)
	_eye_mat.set_shader_parameter(&"open", o)
	_eye_mat.set_shader_parameter(&"pupil", lerpf(0.22, 0.07, o))
	if look != Vector3.INF:
		for e in eyes:
			var mi: MeshInstance3D = e.get_child(0)
			var to := e.global_transform.affine_inverse() * look
			if to.z > 0.05:
				var yaw := clampf(atan2(to.x, to.z), -0.5, 0.5)
				var pitch := clampf(atan2(-to.y, Vector2(to.x, to.z).length()), -0.3, 0.3)
				mi.rotation = Vector3(pitch, yaw, 0.0)


## The fire in its chest: 0 asleep (cold), 1 awake (glowing seams, light on the gold).
func set_fire(glow: float, breath: float) -> void:
	var g := clampf(glow, 0.0, 1.0)
	var pulse := g * (0.65 + 0.35 * breath)
	_scales.set_shader_parameter(&"glow", pulse)
	_fire_light.light_energy = pulse * 3.0


## Smoke from the nostrils (on the exhale).
func set_smoke(on: bool) -> void:
	for s in _smoke:
		s.set(&"emitting", on)


# --- queries -------------------------------------------------------------------------------------------------

func head_position() -> Vector3:
	return head_node.global_position


## True if a world point is inside the body (plus `margin`): spawners keep treasures off the dragon.
func blocks(world_p: Vector3, margin: float) -> bool:
	return local_blocks(to_local(world_p), margin)


## Same in the model's own space (the level uses it before the dragon exists).
static func local_blocks(p: Vector3, margin: float) -> bool:
	for s: Array in data().spheres:
		if p.distance_to(Vector3(s[0], s[1], s[2])) < float(s[3]) + margin:
			return true
	return false


## Spots around the dragon where the layout lays its most tempting pieces (world positions, ground not applied).
## Where the key lies on the paw, in the model's space: origin on the rest's top, +Z along the paw, +Y up.
static func key_rest_local() -> Transform3D:
	var kr: Dictionary = data().key_rest
	var z := v3(kr.forward)
	z.y = 0.0
	z = z.normalized()
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), v3(kr.position))


## The same in the world.
func key_rest() -> Transform3D:
	return global_transform * key_rest_local()


func bait_points() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b: Dictionary in data().bait:
		out.append({"id": b.id, "position": to_global(v3(b.position))})
	return out
