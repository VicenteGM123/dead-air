class_name Level
extends Node3D
## Builds the static world: the dungeon (safe room with the gate, the sale crate and a table), the corridor, and
## the dragon's vault: a colossal dwarven hall drowned in gold. The architecture comes from the Blender kit
## (assets/models/arch.glb, see dragon/blender/build_arch.py) placed here with simple box collisions.
##
## Layout (metres, y up, the dwarf starts in the dungeon facing -Z):
##   dungeon   x [-4, 4]     z [-1, 7]    floor 0, ceiling 3.2, gate on the south wall (z = 7)
##   corridor  x [-1.1, 1.1] z [-6, -1]   floor 0, ceiling 2.6
##   landing   x [-6, 6]     z [-13, -6]  floor 0: a balcony over the vault, stairs down at its front
##   vault     x [-16, 16]   z [-54, -6]  stone floor -3.6 under a sea of coins (about -2.9), ceiling 18
##             causeways (top -2.4) run from the stairs to the crossing C1 (z -24.5) and the dais C2 (z -34.5),
##             with side causeways to the pillars' plinths; the dragon sleeps on a mountain of gold in front of
##             the great door (z -54), flanked by two statues of dwarf kings.

const DUNGEON := Rect2(-4.0, -1.0, 8.0, 8.0) # x, z, w, d
const CORRIDOR := Rect2(-1.1, -6.0, 2.2, 5.0)
const LANDING := Rect2(-6.0, -13.0, 12.0, 7.0)
const VAULT := Rect2(-16.0, -54.0, 32.0, 48.0)
const VAULT_FLOOR := -3.6
const STONE_TOP := -2.4
const CEILING := 18.0
## Height of the roof trusses' tie beams.
const TRUSS_Y := 14.3
const WALL_T := 0.6
const SPAWN := Vector3(0.0, 0.0, 4.6)
const SALE_CENTER := Vector3(-3.0, 0.0, 2.2)
const C1 := Vector3(0.0, STONE_TOP, -24.5)
const C2 := Vector3(0.0, STONE_TOP, -34.5)
const PILLARS := [Vector2(-9, -16), Vector2(9, -16), Vector2(-9, -26), Vector2(9, -26), Vector2(-9, -36), Vector2(9, -36)]
const PLINTH := 8.0
## Where the dragon lies (its model's origin) and how it is turned: curled on the mountain, head toward the dais.
## Where the dragon's model is rooted (it was modelled lying on this very gold: dragon/blender/build_dragon.py,
## ROOT_WORLD; keep them equal).
const DRAGON_POS := Vector3(0.5, -2.85, -46.5)
const DRAGON_YAW := 0.0
## In the browser (Compatibility renderer, WebGL 2) every shadowed omni light draws the scene again: no lamp casts
## shadows there.
static var light_shadows := RenderingServer.get_current_rendering_method() != "gl_compatibility"

var stone: SurfaceMaterial
var coin_heap: SurfaceMaterial
var wood: SurfaceMaterial
var straw: SurfaceMaterial
var sale_zone: SaleZone
var gate: Gate
var gold: GoldSea
## Flickering fire lights (torches, braziers).
var torches: Array[OmniLight3D] = []

var _rng := RandomNumberGenerator.new()
var _wood_mat: Material
var _iron_mat: Material
var _t := 0.0


func build() -> void:
	_rng.seed = 7 # architecture never changes between runs
	stone = load("res://data/materials/stone.tres")
	coin_heap = load("res://data/materials/coin_heap.tres")
	wood = load("res://data/materials/wood.tres")
	straw = load("res://data/materials/straw.tres")
	_wood_mat = MatLib.get_mat("wood")
	_iron_mat = MatLib.get_mat("iron")
	_environment()
	_dungeon()
	_corridor()
	_vault()
	_banners()
	_trusses()
	_gold()
	_clutter_wood()
	_lights()


## How much of a noise made at `p` reaches the dragon: the dungeon is behind a corridor and thick walls.
func room_factor(p: Vector3) -> float:
	if p.z > -1.0:
		return 0.06
	if p.z > -6.0:
		return lerpf(0.12, 0.85, clampf((-1.0 - p.z) / 5.0, 0.0, 1.0))
	return 1.0


func in_lair(p: Vector3) -> bool:
	return p.z < -6.0


## Top of whatever is under (x, z) in the vault: a stone platform or the gold.
func ground_height(x: float, z: float) -> float:
	var pd := gold.platform_distance(x, z)
	if pd.x <= 0.0:
		return pd.y
	return gold.height(x, z)


func _process(delta: float) -> void:
	_t += delta
	for i in torches.size():
		var l := torches[i]
		var f := 0.86 + 0.08 * sin(_t * 7.3 + i * 1.7) + 0.06 * sin(_t * 13.1 + i * 3.1)
		l.light_energy = l.get_meta(&"base") * f


# --- environment ---------------------------------------------------------------------------------------------

func _environment() -> void:
	# A storybook look rather than a realistic one: warm firelight against cool blue shadows (never black), rich
	# colour and a soft bloom on everything that glows. In the browser (Compatibility renderer) there is no SSAO,
	# SSIL or volumetric fog, so the ambient light does more of the work there.
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.52, 0.55, 0.7)
	env.ambient_light_energy = 0.95 if compat else 0.62
	# Metals need something to reflect where no probe reaches: a warm firelit hall all round, used only for
	# reflections (the background stays dark). Warm overhead too: looking down at the gold reflects it, and a blue
	# "sky" there turns the coins grey.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.5, 0.36, 0.22)
	sky_mat.sky_horizon_color = Color(0.78, 0.55, 0.28)
	sky_mat.ground_horizon_color = Color(0.66, 0.45, 0.22)
	sky_mat.ground_bottom_color = Color(0.36, 0.24, 0.12)
	sky_mat.sky_curve = 0.25
	sky_mat.ground_curve = 0.2
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95 if compat else 0.92
	env.tonemap_white = 6.0
	if not compat:
		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 1.2
		env.ssil_enabled = true
		env.ssil_radius = 4.0
		env.ssil_intensity = 1.0
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.01
		env.volumetric_fog_albedo = Color(0.8, 0.75, 0.7)
		env.volumetric_fog_anisotropy = 0.45
		env.volumetric_fog_length = 48.0
		env.volumetric_fog_detail_spread = 1.6
		env.volumetric_fog_ambient_inject = 0.1
	env.glow_enabled = true
	env.glow_intensity = 0.85
	env.glow_strength = 1.0
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.4)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.8)
	env.set_glow_level(4, 0.6)
	env.set_glow_level(5, 0.3)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	env.adjustment_brightness = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# --- dungeon -------------------------------------------------------------------------------------------------

func _dungeon() -> void:
	var d := DUNGEON
	var c := CORRIDOR
	_static_box(Vector3(0.0, -0.25, 3.0), Vector3(8.4, 0.5, 8.4), stone).name = "DungeonFloor"
	_flagstones(d, 0.7)
	_ceiling_beams(d, 3.2)
	_wall_x(d.position.x, c.position.x, d.position.y, 3.2, -1.0)
	_wall_x(c.end.x, d.end.x, d.position.y, 3.2, -1.0)
	_lintel_x(c.position.x, c.end.x, d.position.y, 2.6, 3.2, -1.0)
	_wall_x(d.position.x, -0.8, d.end.y, 3.2, 1.0)
	_wall_x(0.8, d.end.x, d.end.y, 3.2, 1.0)
	_lintel_x(-0.8, 0.8, d.end.y, 2.2, 3.2, 1.0)
	_wall_z(d.position.y, d.end.y, d.position.x, 3.2, -1.0)
	_wall_z(d.position.y, d.end.y, d.end.x, 3.2, 1.0)
	add_child(Kit.instance("arch", "doorway", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, d.position.y))))
	_gate()
	_sale_crate(SALE_CENTER, Vector3(0.95, 0.55, 1.4))
	_table(Vector3(3.05, 0.0, 2.6), Vector3(0.95, 0.78, 1.7))
	var straw_mound := _mound(Vector3(-2.9, 0.0, 5.7), 0.9, 0.16, straw, TreasureFactory.material_for(straw, Color(0.78, 0.64, 0.35)))
	# Barrels and a crate stacked in the corners by the corridor.
	var bshape := CylinderShape3D.new()
	bshape.radius = 0.36
	bshape.height = 0.95
	var cshape := BoxShape3D.new()
	cshape.size = Vector3(0.8, 0.8, 0.8)
	for sp in [["barrel", Vector3(3.45, 0.0, -0.5), 0.4, bshape], ["barrel", Vector3(2.7, 0.0, -0.45), 1.3, bshape],
			["crate", Vector3(-3.4, 0.0, -0.4), 0.15, cshape]]:
		_decor_solid(sp[0], sp[1], sp[2], sp[3])
	straw_mound.name = "Straw"


func _gate() -> void:
	gate = Gate.new()
	gate.name = "Gate"
	add_child(gate)
	gate.build(DUNGEON.end.y, _iron_mat)
	gate.lock_position = gate.to_global(gate.lock_position)
	# Beyond the gate: a short dark passage (the way out).
	_static_box(Vector3(0.0, -0.25, DUNGEON.end.y + 1.5), Vector3(2.0, 0.5, 3.0), stone)
	_deco_box(Vector3(0.0, -0.25, DUNGEON.end.y + 1.5), Vector3(2.0, 0.5, 3.0), MatLib.get_mat("stone_floor"))
	var dark := MatLib.get_mat("stone_dark")
	for x in [-1.0, 1.0]:
		_deco_box(Vector3(x, 1.4, DUNGEON.end.y + 1.6), Vector3(0.3, 2.8, 2.6), dark)
	_deco_box(Vector3(0.0, 2.6, DUNGEON.end.y + 1.6), Vector3(2.0, 0.3, 2.6), dark)
	_deco_box(Vector3(0.0, 1.2, DUNGEON.end.y + 3.0), Vector3(2.0, 2.6, 0.2), dark)


func _sale_crate(c: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "SaleCrate"
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", wood)
	add_child(body)
	var t := 0.06
	var parts := [
		[Vector3(0, t * 0.5, 0), Vector3(size.x, t, size.z)],
		[Vector3(0, size.y * 0.5, size.z * 0.5 - t * 0.5), Vector3(size.x, size.y, t)],
		[Vector3(0, size.y * 0.5, -size.z * 0.5 + t * 0.5), Vector3(size.x, size.y, t)],
		[Vector3(size.x * 0.5 - t * 0.5, size.y * 0.5, 0), Vector3(t, size.y, size.z)],
		[Vector3(-size.x * 0.5 + t * 0.5, size.y * 0.5, 0), Vector3(t, size.y, size.z)],
	]
	for p in parts:
		_add_box(body, c + p[0], p[1], _wood_mat)
	for zz in [-1.0, 1.0]:
		_add_box(body, c + Vector3(0, size.y - 0.06, zz * (size.z * 0.5 + 0.005)), Vector3(size.x + 0.02, 0.05, 0.03), _iron_mat, false)
		_add_box(body, c + Vector3(0, 0.08, zz * (size.z * 0.5 + 0.005)), Vector3(size.x + 0.02, 0.05, 0.03), _iron_mat, false)
	for xx in [-1.0, 1.0]:
		for zz in [-1.0, 1.0]:
			_add_box(body, c + Vector3(xx * (size.x * 0.5 - 0.02), size.y * 0.5, zz * (size.z * 0.5 - 0.02)), Vector3(0.07, size.y + 0.02, 0.07), _iron_mat, false)
	var plaque := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.11
	pm.bottom_radius = 0.11
	pm.height = 0.02
	pm.radial_segments = 20
	plaque.mesh = pm
	plaque.material_override = MatLib.get_mat("gold_trim")
	plaque.rotation = Vector3(0.0, 0.0, PI * 0.5)
	plaque.position = c + Vector3(size.x * 0.5 + 0.012, size.y * 0.55, 0)
	body.add_child(plaque)
	sale_zone = SaleZone.new()
	sale_zone.name = "SaleZone"
	sale_zone.position = c + Vector3(0, size.y * 0.5 + 0.02, 0)
	add_child(sale_zone)
	sale_zone.setup(Vector3(size.x - 0.14, size.y - 0.02, size.z - 0.14))


func _table(c: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Table"
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", wood)
	add_child(body)
	var top := 0.08
	_add_box(body, c + Vector3(0, size.y - top * 0.5, 0), Vector3(size.x, top, size.z), _wood_mat)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(body, c + Vector3(sx * (size.x * 0.5 - 0.08), (size.y - top) * 0.5, sz * (size.z * 0.5 - 0.1)), Vector3(0.1, size.y - top, 0.1), _wood_mat)


func _ceiling_beams(r: Rect2, h: float) -> void:
	var c := Vector3(r.position.x + r.size.x * 0.5, h + 0.25, r.position.y + r.size.y * 0.5)
	_static_box(c, Vector3(r.size.x + 0.2, 0.5, r.size.y + 0.2), stone)
	_deco_box(Vector3(c.x, h + 0.02, c.z), Vector3(r.size.x, 0.04, r.size.y), MatLib.get_mat("wood_dark"))
	var beam := MatLib.get_mat("wood")
	var n := int(r.size.y / 1.3)
	for i in n:
		var z := r.position.y + (i + 0.5) * r.size.y / n
		_deco_box(Vector3(c.x, h - 0.12, z), Vector3(r.size.x, 0.24, 0.22), beam)
	for x in [r.position.x + 0.15, r.end.x - 0.15]:
		_deco_box(Vector3(x, h - 0.2, c.z), Vector3(0.3, 0.4, r.size.y), beam)


# --- corridor ------------------------------------------------------------------------------------------------

func _corridor() -> void:
	var c := CORRIDOR
	_static_box(Vector3(0.0, -0.25, (c.position.y + c.end.y) * 0.5), Vector3(c.size.x + 0.4, 0.5, c.size.y), stone)
	_flagstones(c, 0.55)
	_wall_z(c.position.y, c.end.y, c.position.x, 2.6, -1.0)
	_wall_z(c.position.y, c.end.y, c.end.x, 2.6, 1.0)
	var top := _static_box(Vector3(0.0, 2.85, (c.position.y + c.end.y) * 0.5), Vector3(c.size.x + 0.4, 0.5, c.size.y), stone)
	top.name = "CorridorCeiling"
	_deco_box(Vector3(0.0, 2.62, (c.position.y + c.end.y) * 0.5), Vector3(c.size.x, 0.04, c.size.y), MatLib.get_mat("stone_dark"))
	var z := c.end.y - 0.9
	while z > c.position.y + 1.4:
		add_child(Kit.instance("arch", "rib", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, z)), false))
		z -= 1.2


# --- the vault -----------------------------------------------------------------------------------------------

func _vault() -> void:
	var y0 := VAULT_FLOOR
	# Landing and the wall above it (the corridor comes out through the great portal).
	_piece("landing", Vector3(0.0, 0.0, -6.0), PI)
	_static_box(Vector3(0.0, -1.9, -9.5), Vector3(12.0, 3.8, 7.0), stone).name = "Landing"
	_piece("gate_wall", Vector3(0.0, 0.0, -6.0), PI)
	_static_box(Vector3(-3.55, 9.0, -5.3), Vector3(4.9, 18.0, 1.4), stone)
	_static_box(Vector3(3.55, 9.0, -5.3), Vector3(4.9, 18.0, 1.4), stone)
	_static_box(Vector3(0.0, 10.3, -5.3), Vector3(2.2, 15.4, 1.4), stone)
	for x in [-11.0, 11.0]:
		_piece("wall_plain", Vector3(x, y0, -6.0), PI)
	_static_box(Vector3(0.0, 7.2, -5.2), Vector3(32.0, 21.6, 1.6), stone, Rect2(-6.0, 0.0, 12.0, 18.0))
	# Balustrades around the landing, open where the stairs go down.
	_balustrade_run(Vector3(-6.0, 0.0, -13.0), Vector3(-2.2, 0.0, -13.0))
	_balustrade_run(Vector3(2.2, 0.0, -13.0), Vector3(6.0, 0.0, -13.0))
	_balustrade_run(Vector3(-6.0, 0.0, -6.4), Vector3(-6.0, 0.0, -13.0))
	_balustrade_run(Vector3(6.0, 0.0, -6.4), Vector3(6.0, 0.0, -13.0))
	# Stairs (visual steps, a ramp to walk on) down to the causeway.
	_piece("stairs", Vector3(0.0, 0.0, -13.0), PI)
	_ramp(Vector3(0.0, -0.08, -13.0), Vector3(0.0, STONE_TOP - 0.08, -17.5), 4.0)
	for x in [-2.2, 2.2]:
		_ramp(Vector3(x, 0.75, -12.8), Vector3(x, STONE_TOP + 0.75, -17.6), 0.4, 1.6)
	# Causeways and platforms (tops at STONE_TOP).
	_piece("causeway", Vector3(0.0, STONE_TOP, -19.5), 0.0)
	_piece("causeway", Vector3(0.0, STONE_TOP, -29.5), 0.0)
	_piece("causeway_end", C1, 0.0)
	_piece("causeway_end", C2, 0.0)
	for s in [-1.0, 1.0]:
		_piece("causeway", Vector3(s * 4.25, STONE_TOP, C1.z), PI * 0.5)
		_piece("causeway", Vector3(s * 4.25, STONE_TOP, C2.z), PI * 0.5)
	for r in _platform_rects():
		if r.get("stairs", false):
			continue
		var rr: Rect2 = r.rect
		_static_box(Vector3(rr.get_center().x, r.top - 2.0, rr.get_center().y), Vector3(rr.size.x, 4.0, rr.size.y), stone)
	# Kerbs along the causeways (they stop small things rolling off).
	for seg in [[Vector2(0.0, -19.5), false], [Vector2(0.0, -29.5), false], [Vector2(-4.25, C1.z), true], [Vector2(4.25, C1.z), true],
			[Vector2(-4.25, C2.z), true], [Vector2(4.25, C2.z), true]]:
		var p: Vector2 = seg[0]
		for s in [-1.0, 1.0]:
			var off := Vector3(0.0, 0.0, s * 1.475) if seg[1] else Vector3(s * 1.475, 0.0, 0.0)
			var size := Vector3(4.0, 0.24, 0.25) if seg[1] else Vector3(0.25, 0.24, 4.0)
			_static_box(Vector3(p.x, STONE_TOP + 0.04, p.y) + off, size, stone)
	# Pillars on their plinths.
	for p: Vector2 in PILLARS:
		var base := Vector3(p.x, STONE_TOP, p.y)
		_piece("plinth", base, 0.0, Vector3(PLINTH / 7.0, 1.0, PLINTH / 7.0))
		_piece("pillar", base, 0.0)
		_static_box(base + Vector3(0.0, 10.2, 0.0), Vector3(3.0, 20.4, 3.0), stone)
		_static_box(base + Vector3(0.0, 0.7, 0.0), Vector3(4.2, 1.4, 4.2), stone)
		_piece("arch_side", Vector3(signf(p.x) * 13.25, 10.0, p.y), 0.0)
	# Arcades between the pillars (and from the south wall to the first pair), the great arch before the apse.
	for x in [-9.0, 9.0]:
		_piece("arcade", Vector3(x, 10.0, -21.0), PI * 0.5)
		_piece("arcade", Vector3(x, 10.0, -31.0), PI * 0.5)
		_piece("arcade", Vector3(x, 10.0, -10.25), PI * 0.5, Vector3(1.21, 1.0, 1.0))
	_piece("arcade", Vector3(0.0, 10.0, -36.0), 0.0, Vector3(2.1, 1.25, 1.0))
	# Side walls, far wall, the great door and its guardians.
	for zc in [-11.0, -21.0, -31.0, -41.0, -51.0]:
		var bay: String = "wall_bay" if zc > -45.0 and zc < -15.0 else "wall_plain"
		_piece(bay, Vector3(-16.0, y0, zc), PI * 0.5)
		_piece(bay, Vector3(16.0, y0, zc), -PI * 0.5)
	for x in [-16.8, 16.8]:
		_static_box(Vector3(x, 7.2, -30.0), Vector3(1.6, 21.6, 48.0), stone)
	_piece("wall_plain", Vector3(0.0, y0, -54.0), 0.0)
	for x in [-11.0, 11.0]:
		_piece("wall_bay", Vector3(x, y0, -54.0), 0.0)
	_static_box(Vector3(0.0, 7.2, -54.8), Vector3(32.0, 21.6, 1.6), stone)
	_piece("great_door", Vector3(0.0, y0, -54.0), 0.0)
	_static_box(Vector3(0.0, 4.0, -53.4), Vector3(14.0, 15.0, 2.0), stone)
	for s in [-1.0, 1.0]:
		_piece("statue", Vector3(s * 10.4, y0, -50.2), -s * 0.12)
		_static_box(Vector3(s * 10.4, 4.5, -50.2), Vector3(6.4, 16.0, 5.0), stone)
	# Ceiling.
	for xc in [-12.0, -4.0, 4.0, 12.0]:
		for zc in [-10.0, -18.0, -26.0, -34.0, -42.0, -50.0]:
			_piece("ceiling_tile", Vector3(xc, CEILING, zc), 0.0, Vector3(0.8, 1.0, 0.8), false)
	_static_box(Vector3(0.0, CEILING + 0.5, -30.0), Vector3(32.0, 1.0, 48.0), stone)
	_static_box(Vector3(0.0, VAULT_FLOOR - 0.5, -30.0), Vector3(32.0, 1.0, 48.0), stone)
	# A few fallen blocks in the gold.
	for p in [Vector3(-12.8, -2.6, -18.5), Vector3(13.2, -2.4, -33.0), Vector3(-6.0, -2.9, -44.0)]:
		_piece("rubble", p, _rng.randf() * TAU)


## Platforms the gold stays under (and the layout puts piles on): rect in (x, z) and the top height.
func _platform_rects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({"rect": Rect2(-1.6, -37.5, 3.2, 20.0), "top": STONE_TOP})
	out.append({"rect": Rect2(C1.x - 3.0, C1.z - 3.0, 6.0, 6.0), "top": STONE_TOP})
	out.append({"rect": Rect2(C2.x - 3.0, C2.z - 3.0, 6.0, 6.0), "top": STONE_TOP})
	for zc in [C1.z, C2.z]:
		out.append({"rect": Rect2(-6.25, zc - 1.6, 12.5, 3.2), "top": STONE_TOP})
	for p: Vector2 in PILLARS:
		out.append({"rect": Rect2(p.x - PLINTH * 0.5, p.y - PLINTH * 0.5, PLINTH, PLINTH), "top": STONE_TOP})
	out.append({"rect": Rect2(-6.0, -13.0, 12.0, 7.0), "top": 0.0, "stairs": true})
	out.append({"rect": Rect2(-2.4, -17.6, 4.8, 4.6), "top": STONE_TOP, "stairs": true})
	return out


func _gold() -> void:
	gold = GoldSea.new()
	gold.name = "GoldSea"
	add_child(gold)
	gold.setup(VAULT.position, VAULT.size, _platform_rects())
	var dd := DragonModel.data()
	assert(DragonModel.v3(dd.root).is_equal_approx(DRAGON_POS), "dragon.json root != Level.DRAGON_POS")
	gold.carve_nest(dd.nest, float(dd.sink))
	gold.build_body(coin_heap)
	var coin_rng := RandomNumberGenerator.new()
	coin_rng.seed = 99
	gold.scatter(coin_rng, TreasureFactory.coin_mesh(), MatLib.get_mat("gold_bright"), 9.0)
	_clutter()


## Centuries of plunder half-sunk in the gold (decor, no collision): shields, helmets, urns, candelabra, open
## chests, swords driven into the heap... One MultiMesh per kind. [piece, count, sink min/max (m), tilt (rad),
## scale min/max, where: 0 anywhere, 1 by the walls, 2 on the mountain].
const CLUTTER := [
	["shield", 16, 0.02, 0.2, 0.7, 0.9, 1.25, 0],
	["helmet", 12, 0.02, 0.08, 0.9, 0.9, 1.1, 0],
	["plate", 18, 0.0, 0.03, 0.5, 0.8, 1.2, 0],
	["candelabra", 9, 0.05, 0.25, 0.45, 0.9, 1.3, 1],
	["urn", 10, 0.1, 0.35, 0.35, 0.8, 1.5, 1],
	["coin_stacks", 22, 0.0, 0.02, 0.12, 0.9, 1.2, 0],
	["chest_open", 6, 0.12, 0.28, 0.15, 0.9, 1.2, 1],
	["sword_stuck", 10, 0.0, 0.1, 0.3, 0.9, 1.35, 2],
	["axe", 9, 0.0, 0.03, 0.2, 0.9, 1.2, 0],
	["goblet_tipped", 14, 0.0, 0.02, 0.15, 0.9, 1.3, 0],
	["gem_cluster", 16, 0.0, 0.02, 0.2, 0.9, 1.4, 2],
	["jar_spill", 9, 0.02, 0.06, 0.1, 0.9, 1.3, 0],
	["statuette", 5, 0.04, 0.15, 0.25, 1.0, 1.6, 1],
	["harp", 4, 0.03, 0.08, 1.3, 1.0, 1.4, 1],
]


func _clutter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var placed: Array[Vector3] = []
	for c: Array in CLUTTER:
		var xfs: Array[Transform3D] = []
		var tries := 0
		while xfs.size() < int(c[1]) and tries < 400:
			tries += 1
			var p := _clutter_spot(rng, int(c[7]))
			if p.x > 1e8:
				continue
			var crowded := false
			for q in placed:
				if Vector2(q.x - p.x, q.z - p.z).length() < 1.1:
					crowded = true
					break
			if crowded:
				continue
			placed.append(p)
			var sc := rng.randf_range(c[5], c[6])
			var n := gold.normal(p.x, p.z)
			var b := GoldSea._basis_on(n, rng.randf() * TAU)
			var t: float = c[4]
			b = b * Basis(Vector3.RIGHT, rng.randf_range(-t, t)) * Basis(Vector3.FORWARD, rng.randf_range(-t, t) * 0.6)
			var y := gold.height(p.x, p.z) - rng.randf_range(c[2], c[3]) * sc
			xfs.append(Transform3D(b.scaled(Vector3(sc, sc, sc)), Vector3(p.x, y, p.z)))
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Kit.mesh("props", c[0])
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Clutter_" + String(c[0])
		mmi.multimesh = mm
		add_child(mmi)


## A random spot on the gold for clutter (x > 1e8 if this try failed): off the stone, off the dragon.
func _clutter_spot(rng: RandomNumberGenerator, where: int) -> Vector3:
	var x := rng.randf_range(VAULT.position.x + 0.8, VAULT.end.x - 0.8)
	var z := rng.randf_range(VAULT.position.y + 0.8, -15.0)
	match where:
		1:
			x = signf(x if absf(x) > 0.1 else 1.0) * rng.randf_range(9.0, 15.0)
			if rng.randf() < 0.3:
				x = rng.randf_range(-14.0, 14.0)
				z = rng.randf_range(-53.0, -48.5)
		2:
			var a := rng.randf() * TAU
			var r := rng.randf_range(5.0, 12.0)
			x = DRAGON_POS.x + cos(a) * r
			z = DRAGON_POS.z + sin(a) * r
	var pd := gold.platform_distance(x, z)
	if pd.x < 0.6 or not gold.contains(x, z):
		return Vector3(1e9, 0, 0)
	var p := Vector3(x, gold.height(x, z), z)
	if DragonModel.local_blocks(p - DRAGON_POS, 0.9):
		return Vector3(1e9, 0, 0)
	return p


## Balustrades are built to dwarf height: the rail at chest height, so the dwarf sees over it.
const BALUSTRADE_H := 0.72


func _balustrade_run(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var length := d.length()
	var n := maxi(1, int(round(length / 2.0)))
	var basis := Basis(Vector3.UP, atan2(d.x, d.z) + PI * 0.5)
	for i in n:
		var t := (i + 0.5) / n
		add_child(Kit.instance("arch", "balustrade", Transform3D(basis * Basis.from_scale(Vector3(length / n / 2.0, BALUSTRADE_H, 1.0)), a + d * t)))
	for p in [a, b]:
		add_child(Kit.instance("arch", "baluster_post", Transform3D(basis * Basis.from_scale(Vector3(1.0, BALUSTRADE_H, 1.0)), p)))
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", stone)
	add_child(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(length + 0.5, 1.1 * BALUSTRADE_H, 0.45)
	cs.shape = bs
	cs.transform = Transform3D(basis, (a + b) * 0.5 + Vector3(0.0, 0.55 * BALUSTRADE_H, 0.0))
	body.add_child(cs)


## A sloped box whose top surface runs from `top` to `bottom` (centre line), `width` wide and `thick` thick.
func _ramp(top: Vector3, bottom: Vector3, width: float, thick := 0.4) -> void:
	var d := bottom - top
	var along := d.normalized()
	var x := Vector3(-along.z, 0.0, along.x).normalized()
	var n := along.cross(x)
	if n.y < 0.0:
		n = -n
		x = -x
	var basis := Basis(x, n, x.cross(n))
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", stone)
	add_child(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(width, thick, d.length() + 0.2)
	cs.shape = bs
	cs.transform = Transform3D(basis, (top + bottom) * 0.5 - n * thick * 0.5)
	body.add_child(cs)


func _piece(piece: String, pos: Vector3, yaw: float, scl := Vector3.ONE, shadow := true) -> MeshInstance3D:
	var mi := Kit.instance("arch", piece, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scl), pos), shadow)
	add_child(mi)
	return mi


# --- dungeon walls and floors (procedural blocks) ------------------------------------------------------------

func _flagstones(r: Rect2, tile: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := int(ceil(r.size.x / tile))
	var nz := int(ceil(r.size.y / tile))
	var tx := r.size.x / nx
	var tz := r.size.y / nz
	for i in nx:
		for j in nz:
			var x0 := r.position.x + i * tx + 0.015
			var z0 := r.position.y + j * tz + 0.015
			var k := _rng.randf_range(0.82, 1.1)
			var col := Color(k, k * _rng.randf_range(0.97, 1.02), k)
			var y := _rng.randf_range(-0.012, 0.0)
			_box_faces(st, Vector3(x0, y - 0.05, z0), Vector3(x0 + tx - 0.03, y, z0 + tz - 0.03), col, true)
	_box_faces(st, Vector3(r.position.x, -0.06, r.position.y), Vector3(r.end.x, -0.035, r.end.y), Color(0.35, 0.33, 0.31), true)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = MatLib.get_mat("stone_floor")
	add_child(m)


## Wall along X at z, from x0 to x1; `side` = which side of z the room is NOT on (+1: wall face looks to -z).
func _wall_x(x0: float, x1: float, z: float, h: float, side: float) -> void:
	if x1 - x0 < 0.01:
		return
	_static_box(Vector3((x0 + x1) * 0.5, h * 0.5, z + side * WALL_T * 0.5), Vector3(x1 - x0, h, WALL_T), stone)
	# mortar behind the blocks (it shows in the joints)
	_deco_box(Vector3((x0 + x1) * 0.5, h * 0.5, z + side * WALL_T * 0.5 + side * 0.01), Vector3(x1 - x0, h, WALL_T), MatLib.get_mat("stone_dark"))
	_blocks(Vector3(x0, 0.0, z), Vector3(1, 0, 0), x1 - x0, h, Vector3(0, 0, -side))


func _wall_z(z0: float, z1: float, x: float, h: float, side: float) -> void:
	_static_box(Vector3(x + side * WALL_T * 0.5, h * 0.5, (z0 + z1) * 0.5), Vector3(WALL_T, h, z1 - z0), stone)
	_deco_box(Vector3(x + side * WALL_T * 0.5 + side * 0.01, h * 0.5, (z0 + z1) * 0.5), Vector3(WALL_T, h, z1 - z0), MatLib.get_mat("stone_dark"))
	_blocks(Vector3(x, 0.0, z0), Vector3(0, 0, 1), z1 - z0, h, Vector3(-side, 0, 0))


func _lintel_x(x0: float, x1: float, z: float, y0: float, y1: float, side: float) -> void:
	_static_box(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, z + side * WALL_T * 0.5), Vector3(x1 - x0, y1 - y0, WALL_T), stone)
	_deco_box(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, z + side * WALL_T * 0.5), Vector3(x1 - x0, y1 - y0, WALL_T), MatLib.get_mat("stone_trim"))


## Staggered stone blocks on the inner face of a wall (visual only).
func _blocks(origin: Vector3, along: Vector3, length: float, height: float, inward: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var row_h := 0.46
	var rows := int(ceil(height / row_h))
	for r in rows:
		var y0 := r * row_h
		var y1 := minf(height, y0 + row_h)
		var x := -(_rng.randf_range(0.0, 0.5) if r % 2 == 1 else 0.0)
		while x < length:
			var w := _rng.randf_range(0.55, 1.0)
			var a := maxf(x, 0.0)
			var b := minf(x + w, length)
			if b - a > 0.05:
				var k := _rng.randf_range(0.8, 1.1)
				var col := Color(k, k, k)
				var depth := _rng.randf_range(0.03, 0.07)
				var p0 := origin + along * (a + 0.012) + Vector3(0, y0 + 0.012, 0)
				var p1 := origin + along * (b - 0.012) + Vector3(0, y1 - 0.012, 0) + inward * depth
				_box_faces(st, _vmin(p0, p1), _vmax(p0, p1), col, false)
			x += w
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = MatLib.get_mat("stone_warm")
	add_child(m)


## A smooth heap (straw, or coins on a platform) with exact trimesh collision. Returns its body.
func _mound(c: Vector3, radius: float, height: float, surface: SurfaceMaterial, mat: Material) -> StaticBody3D:
	var prof := PackedVector2Array()
	var steps := 10
	for i in steps + 1:
		var r := radius * (1.0 - float(i) / steps)
		var u := r / radius
		prof.append(Vector2(r, height * pow(1.0 - u * u, 1.6) - 0.02))
	prof.insert(0, Vector2(radius + 0.05, -0.03))
	var mesh := MeshKit.lathe(prof, 28, true)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", surface)
	body.position = c
	add_child(body)
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	body.add_child(m)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	return body


## Height of a mound's surface at a horizontal distance from its centre (same profile as _mound()).
static func mound_height(radius: float, height: float, dist: float) -> float:
	if dist >= radius:
		return 0.0
	var u := dist / radius
	return height * pow(1.0 - u * u, 1.6) - 0.02


## Decorative (static, MultiMesh) coins lying on a heap.
func _scatter_coins(c: Vector3, radius: float, height: float, count: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = TreasureFactory.coin_mesh()
	mm.instance_count = count
	for i in count:
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * radius * 0.97
		var y := mound_height(radius, height, d)
		var slope := atan(height * 3.2 * d / (radius * radius) * pow(maxf(0.0, 1.0 - d * d / (radius * radius)), 0.6))
		var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, slope * 0.8 + _rng.randf_range(-0.25, 0.25))
		mm.set_instance_transform(i, Transform3D(b, c + Vector3(cos(a) * d, y + 0.004, sin(a) * d)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = MatLib.get_mat("gold_bright")
	add_child(mmi)


## A coin heap on a stone platform (decor + collision + its MultiMesh coins). Used by the layout.
func coin_mound(c: Vector3, radius: float, height: float) -> StaticBody3D:
	var b := _mound(c, radius, height, coin_heap, MatLib.get_mat("gold_coins"))
	_scatter_coins(c, radius, height, int(radius * radius * 90.0))
	return b


# --- lights --------------------------------------------------------------------------------------------------

func _lights() -> void:
	# Dungeon: two warm torches; one in the corridor.
	_torch(Vector3(-3.7, 2.0, 0.6), Vector3(1, 0, 0), 1.5, true)
	_torch(Vector3(3.7, 2.0, 5.2), Vector3(-1, 0, 0), 1.3, true)
	_torch(Vector3(0.83, 1.8, -3.5), Vector3(-1, 0, 0), 0.8, false)
	# A small cartwheel of candles over the middle of the dungeon: the safe room is warm.
	add_child(Kit.instance("props", "wheel_chandelier", Transform3D(Basis.from_scale(Vector3.ONE * 0.42), Vector3(0.0, 3.05, 2.6)), false))
	var hearth := OmniLight3D.new()
	hearth.light_color = Color(1.0, 0.72, 0.45)
	hearth.light_energy = 1.3
	hearth.omni_range = 7.5
	hearth.omni_attenuation = 1.0
	hearth.position = Vector3(0.0, 2.1, 2.6)
	add_child(hearth)
	# Vault: braziers on the landing and the platforms.
	_brazier(Vector3(-5.2, 0.0, -12.3), 3.0, true)
	_brazier(Vector3(5.2, 0.0, -12.3), 3.0, false)
	_brazier(Vector3(-2.55, STONE_TOP, C1.z - 2.55), 2.8, true)
	_brazier(Vector3(2.55, STONE_TOP, C1.z - 2.55), 2.8, false)
	_brazier(Vector3(-2.55, STONE_TOP, C2.z + 2.55), 3.0, true)
	_brazier(Vector3(2.55, STONE_TOP, C2.z + 2.55), 3.0, true)
	# Hanging lanterns over the aisles (only these light the walls; the nave has its chandeliers).
	for p in [Vector2(-12.8, -21.0), Vector2(12.8, -21.0), Vector2(-12.8, -31.0), Vector2(12.8, -31.0)]:
		_lamp(Vector3(p.x, CEILING, p.y), true)
	for p in [Vector2(-4.5, -16.0), Vector2(4.5, -37.0), Vector2(-13.0, -45.0), Vector2(13.0, -45.0)]:
		_lamp(Vector3(p.x, CEILING, p.y), false)
	# Two cartwheel chandeliers of candles hang from the roof beams over the nave.
	for z in [-21.0, -31.0]:
		_chandelier(Vector3(0.0, 9.6, z), TRUSS_Y - 0.3)
	# The gold itself glows: broad, soft, shadowless warm fills just above it.
	for p in [Vector2(-5.0, -20.0), Vector2(5.0, -20.0), Vector2(-5.5, -31.0), Vector2(5.5, -31.0), Vector2(-12.0, -26.0),
			Vector2(12.0, -26.0), Vector2(-12.0, -42.0), Vector2(12.0, -42.0), Vector2(0.0, -49.0)]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.78, 0.5)
		l.light_energy = 0.9
		l.light_indirect_energy = 0.0
		l.light_volumetric_fog_energy = 0.15
		l.omni_range = 12.0
		l.omni_attenuation = 1.2
		l.light_specular = 0.35
		l.position = Vector3(p.x, gold.height(p.x, p.y) + 3.2, p.y)
		add_child(l)
	# A cold shaft of light from a crack in the ceiling, falling on the sleeping dragon and its key.
	var top := Vector3(-3.0, CEILING - 0.3, -40.0)
	# Aimed between the head and the key on its paw: both lie in the light.
	var target := DRAGON_POS + (DragonModel.v3(DragonModel.data().head) + DragonModel.key_rest_local().origin) * 0.5 + Vector3(0.0, -0.6, 0.0)
	var shaft := SpotLight3D.new()
	shaft.light_color = Color(0.86, 0.9, 1.0)
	shaft.light_energy = 6.0
	shaft.light_volumetric_fog_energy = 1.3
	shaft.spot_range = 30.0
	shaft.spot_angle = 11.0
	shaft.spot_attenuation = 0.6
	# Its shadow (the dragon's on the gold) only where the renderer handles it well: the Compatibility renderer
	# (browser) streaks a spot shadow across the coins.
	shaft.shadow_enabled = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	shaft.shadow_bias = 0.12
	shaft.shadow_normal_bias = 2.5
	add_child(shaft)
	shaft.look_at_from_position(top, target, Vector3.FORWARD)
	Fx.shaft(self, top, top + (target - top) * 1.05, 0.5, 3.0, Color(0.78, 0.84, 1.0), 0.035)
	Fx.dust(self, AABB(Vector3(-6.0, -1.0, -46.0), Vector3(8.0, 17.0, 8.0)), 260)
	# Reflections inside the vault come from a probe of the hall itself (gold reflects firelit stone and gold).
	var probe := ReflectionProbe.new()
	probe.position = Vector3(0.0, 4.0, -28.0)
	probe.size = Vector3(32.0, 22.0, 48.0)
	probe.origin_offset = Vector3(0.0, -3.0, 6.0)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.3, 0.22, 0.15)
	probe.ambient_color_energy = 0.5
	add_child(probe)


func _brazier(p: Vector3, energy: float, shadow: bool) -> void:
	add_child(Kit.instance("arch", "brazier", Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), p)))
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", load("res://data/materials/iron.tres"))
	body.position = p
	add_child(body)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.5
	cyl.height = 1.3
	cs.shape = cyl
	cs.position.y = 0.65
	body.add_child(cs)
	Fx.fire(self, p + Vector3(0.0, 1.32, 0.0), 0.55)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.44)
	l.light_energy = energy
	l.light_volumetric_fog_energy = 1.5
	l.omni_range = 11.0
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow and light_shadows
	l.shadow_blur = 1.5
	l.position = p + Vector3(0.0, 1.9, 0.0)
	l.set_meta(&"base", energy)
	add_child(l)
	torches.append(l)


func _lamp(top: Vector3, lit: bool) -> void:
	add_child(Kit.instance("arch", "lamp", Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), top), false))
	if not lit:
		return
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.42)
	l.light_energy = 1.6
	l.light_volumetric_fog_energy = 0.8
	l.omni_range = 15.0
	l.omni_attenuation = 1.1
	l.position = top + Vector3(0.0, -6.85, 0.0)
	add_child(l)


## A cartwheel chandelier: `top` is its hanging ring, `hang_y` the beam its chain hangs from.
func _chandelier(top: Vector3, hang_y: float) -> void:
	add_child(Kit.instance("props", "wheel_chandelier", Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), top), false))
	var chain := Kit.instance("props", "chain_long", Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, hang_y - top.y, 1.0)), Vector3(top.x, hang_y, top.z)), false)
	add_child(chain)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.76, 0.46)
	l.light_energy = 2.2
	l.light_volumetric_fog_energy = 0.6
	l.omni_range = 16.0
	l.omni_attenuation = 0.9
	l.position = top + Vector3(0.0, -1.4, 0.0)
	add_child(l)


## Oak roof trusses across the nave: on the pillars, and between them on the arcade walls.
func _trusses() -> void:
	for z in [-16.0, -21.0, -26.0, -31.0]:
		var on_pillars := is_equal_approx(fmod(absf(z), 10.0), 6.0)
		var sx := 1.0 if on_pillars else 16.4 / 15.0
		add_child(Kit.instance("props", "truss", Transform3D(Basis.IDENTITY.scaled(Vector3(sx, 1.0, 1.0)), Vector3(0.0, TRUSS_Y, z)), false))


## The things dwarves leave lying about: barrels, crates, an ore cart full of gold, a ladder. Solid where the dwarf
## can reach them, set where no pile is ever placed.
func _clutter_wood() -> void:
	var barrel := CylinderShape3D.new()
	barrel.radius = 0.36
	barrel.height = 0.95
	var crate := BoxShape3D.new()
	crate.size = Vector3(0.8, 0.8, 0.8)
	var spots := [
		["barrel", Vector3(-5.35, 0.0, -6.75), 0.3, barrel], ["barrel", Vector3(-4.6, 0.0, -6.7), 1.1, barrel],
		["crate", Vector3(-5.2, 0.0, -7.6), 0.2, crate], ["crate", Vector3(5.2, 0.0, -6.8), -0.15, crate],
		["crate", Vector3(5.15, 0.8, -6.8), 0.35, crate], ["barrel", Vector3(4.4, 0.0, -6.75), 0.6, barrel],
		["barrel", Vector3(-12.2, STONE_TOP, -12.8), 0.4, barrel], ["barrel", Vector3(-11.5, STONE_TOP, -12.6), 2.0, barrel],
		["crate", Vector3(-12.3, STONE_TOP, -13.7), 0.5, crate], ["crate", Vector3(12.2, STONE_TOP, -22.8), 0.1, crate],
		["barrel", Vector3(11.4, STONE_TOP, -22.7), 0.9, barrel], ["barrel", Vector3(-12.2, STONE_TOP, -39.2), 1.7, barrel],
		["crate", Vector3(12.2, STONE_TOP, -39.2), 0.8, crate],
	]
	for sp in spots:
		_decor_solid(sp[0], sp[1], sp[2], sp[3])
	# An ore cart sunk in the gold between the pillars, and a ladder left against a pillar.
	var cp := Vector3(-12.4, 0.0, -31.2)
	cp.y = gold.height(cp.x, cp.z) - 0.25
	var n := gold.normal(cp.x, cp.z)
	var bx := n.cross(Vector3.FORWARD).normalized()
	add_child(Kit.instance("props", "mine_cart", Transform3D(Basis(bx, n, bx.cross(n)) * Basis(Vector3.UP, 0.5), cp)))
	add_child(Kit.instance("props", "ladder", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(6.6, STONE_TOP, -24.9))))


## A barrel or crate from the props kit standing at `pos`, with its collision (wood).
func _decor_solid(piece: String, pos: Vector3, yaw: float, shape: Shape3D) -> void:
	add_child(Kit.instance("props", piece, Transform3D(Basis(Vector3.UP, yaw), pos)))
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", wood)
	body.position = pos + Vector3(0.0, 0.475 if shape is CylinderShape3D else 0.4, 0.0)
	body.rotation.y = yaw
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


## Banners down the nave-facing sides of the pillars, blue and red in turn.
func _banners() -> void:
	var k := 0
	for p: Vector2 in PILLARS:
		var side := -signf(p.x) # toward the nave
		var piece := "banner_blue" if (k / 2) % 2 == 0 else "banner_red"
		var pos := Vector3(p.x + side * 1.56, 9.6, p.y)
		add_child(Kit.instance("props", piece, Transform3D(Basis(Vector3.UP, side * PI * 0.5), pos), false))
		k += 1


func _torch(p: Vector3, out: Vector3, energy: float, shadow: bool) -> void:
	var holder := Node3D.new()
	holder.position = p
	add_child(holder)
	var bracket := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.05
	bm.bottom_radius = 0.03
	bm.height = 0.36
	bm.radial_segments = 8
	bracket.mesh = bm
	bracket.material_override = _wood_mat
	bracket.rotation = Vector3(out.z * -0.5, 0.0, out.x * 0.5)
	bracket.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # it sits right next to its own light
	holder.add_child(bracket)
	Fx.fire(holder, out * 0.1 + Vector3(0, 0.2, 0), 0.18)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.32)
	l.light_energy = energy
	l.omni_range = 7.0
	l.omni_attenuation = 1.3
	l.shadow_enabled = shadow and light_shadows
	l.shadow_blur = 1.5
	l.position = out * 0.25 + Vector3(0, 0.25, 0)
	l.set_meta(&"base", energy)
	holder.add_child(l)
	torches.append(l)


# --- helpers -------------------------------------------------------------------------------------------------

## A static box. With `hole` (x, y of the wall's face, world units), the part of the box inside that rectangle and
## above its bottom is left open: the box is split around it (the wall pieces beside and under the landing).
func _static_box(center: Vector3, size: Vector3, surface: SurfaceMaterial, hole := Rect2()) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", surface)
	body.position = center
	add_child(body)
	if hole.size == Vector2.ZERO:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = size
		cs.shape = b
		body.add_child(cs)
		return body
	var x0 := center.x - size.x * 0.5
	var x1 := center.x + size.x * 0.5
	var y0 := center.y - size.y * 0.5
	var y1 := center.y + size.y * 0.5
	for seg in [[x0, hole.position.x, y1], [hole.end.x, x1, y1], [hole.position.x, hole.end.x, hole.position.y]]:
		var a: float = seg[0]
		var bx: float = seg[1]
		var top: float = seg[2]
		if bx - a < 0.01 or top - y0 < 0.01:
			continue
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(bx - a, top - y0, size.z)
		cs.shape = bs
		cs.position = Vector3((a + bx) * 0.5 - center.x, (top + y0) * 0.5 - center.y, 0.0)
		body.add_child(cs)
	return body


func _add_box(body: StaticBody3D, center: Vector3, size: Vector3, mat: Material, collide := true) -> void:
	if collide:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = size
		cs.shape = b
		cs.position = center
		body.add_child(cs)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = center
	body.add_child(m)


func _deco_box(center: Vector3, size: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = center
	add_child(m)


static func _vmin(a: Vector3, b: Vector3) -> Vector3:
	return Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))


static func _vmax(a: Vector3, b: Vector3) -> Vector3:
	return Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))


## Axis-aligned box faces (clockwise front faces). `top_only` skips the bottom face.
static func _box_faces(st: SurfaceTool, a: Vector3, b: Vector3, col: Color, top_only: bool) -> void:
	var faces := [
		[Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z), Vector3.UP],
		[Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z), Vector3.BACK],
		[Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z), Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3.FORWARD],
		[Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3.RIGHT],
		[Vector3(a.x, a.y, a.z), Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), Vector3(a.x, b.y, a.z), Vector3.LEFT],
	]
	if not top_only:
		faces.append([Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z), Vector3.DOWN])
	for f in faces:
		var n: Vector3 = f[4]
		var q := [f[0], f[1], f[2], f[3]]
		var cr: Vector3 = (q[1] - q[0]).cross(q[2] - q[0])
		if cr.dot(n) > 0.0:
			q.reverse()
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(q[idx])
