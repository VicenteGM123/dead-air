class_name LairLayout
extends Node3D
## Places the treasures of one run (controlled variation from the run seed). The lair keeps its identity: the
## entrance spill and the dragon's hoard are always there, while the hand-made piles ("templates") are shuffled
## between slots, turned, and vary in what they hold. Every template is a physical puzzle built from ordinary
## treasures (no scripted special cases):
##   tray_bridge  a tray laid across two columns of ingots, goblets and coins on top; a goblet and a gem trapped
##                underneath (the prototype's success criterion: get that goblet out without a sound)
##   pyramid      a 3-2-1 pyramid of gold ingots, a crown beside it
##   chest_trap   a heavy chest resting on a rock and on a crown: lift one end with one hand, pull the crown with
##                the other
##   sword_rack   swords leaning on a rack, fragile vases right next to it
##   vase_ledge   vases standing on a stone ledge
## Everything spawns at (or just above) its resting pose and settles while the run starts behind the fade, with
## noise muted. Piles never spawn intersecting the dragon.

## Candidate pile slots in the lair (x, z). Slot 0 is the closest to the entrance.
const SLOTS := [Vector2(-6.0, -10.6), Vector2(5.7, -10.0), Vector2(1.2, -13.0), Vector2(-5.7, -15.9),
	Vector2(6.0, -14.6), Vector2(-3.4, -18.6)]
const ENTRANCE := Vector3(0.0, 0.0, -6.0)

var level: Level
var dragon: Dragon
var rng := RandomNumberGenerator.new()
var spawned: Array[Treasure] = []
## Which template went where (debug / tests): [{name, position}].
var placements: Array[Dictionary] = []
var _data := {}


func build(p_level: Level, p_dragon: Dragon, run_seed: int) -> void:
	level = p_level
	dragon = p_dragon
	rng.seed = run_seed
	for id in ["coin", "goblet", "ingot", "gem_ruby", "gem_emerald", "gem_sapphire", "crown", "chest", "vase", "sword", "tray"]:
		_data[id] = load("res://data/treasures/%s.tres" % id)
	_entrance_spill(Vector3(-1.5, 0.0, -9.2))
	_hoard_loose()
	var templates := [&"tray_bridge", &"pyramid", &"chest_trap", &"sword_rack", &"vase_ledge"]
	var slots := SLOTS.duplicate()
	_shuffle(slots)
	_shuffle(templates)
	for i in slots.size():
		var s: Vector2 = slots[i]
		var origin := Vector3(s.x, 0.0, s.y) + Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3))
		# Turn each pile so its interesting side roughly faces the way the dwarf comes in.
		var to_entrance := ENTRANCE - origin
		var yaw := atan2(to_entrance.x, to_entrance.z) + rng.randf_range(-0.7, 0.7)
		var frame := Transform3D(Basis(Vector3.UP, yaw), origin)
		var t: StringName = templates[i] if i < templates.size() else &"coin_mound"
		placements.append({"name": t, "position": origin})
		call("_" + String(t), frame)
	level.coin_mound(Vector3(-7.4, 0.0, -22.4), 1.3, 0.28)
	_loose_coins_on_mound(Vector3(-7.4, 0.0, -22.4), 1.3, 0.28, 12)
	level.coin_mound(Vector3(6.9, 0.0, -23.0), 1.1, 0.25)
	_loose_coins_on_mound(Vector3(6.9, 0.0, -23.0), 1.1, 0.25, 10)


## Total value of everything spawned (debug / balance).
func total_value() -> int:
	var v := 0
	for t in spawned:
		if is_instance_valid(t):
			v += t.value()
	return v


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp


func _spawn(id: String, xf: Transform3D) -> Treasure:
	var t := TreasureFactory.create(_data[id])
	t.transform = xf
	t.set_meta(&"spawn_pos", xf.origin) # tests: how far each piece moved while the piles settled
	add_child(t)
	spawned.append(t)
	return t


func _gem_id() -> String:
	return ["gem_ruby", "gem_emerald", "gem_sapphire"][rng.randi() % 3]


## Lying on a side, random spin (gems, crowns tipped over...).
func _random_lying(axis_tilt := PI * 0.5) -> Basis:
	return Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, axis_tilt)


# --- fixed areas ---------------------------------------------------------------------------------------------

## Right past the corridor: an easy first pile (loose coins, goblets) and a tray to carry things on.
func _entrance_spill(c: Vector3) -> void:
	level.coin_mound(c, 0.75, 0.16)
	_loose_coins_on_mound(c, 0.75, 0.16, 14)
	for i in 8:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.8, 1.4)
		_spawn("coin", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), c + Vector3(cos(a) * d, 0.007, sin(a) * d)))
	_spawn("goblet", Transform3D(Basis.IDENTITY, c + Vector3(0.95, 0.0, 0.35)))
	_spawn("goblet", Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis.IDENTITY, c + Vector3(-0.9, 0.068, -0.2)))
	_spawn("tray", Transform3D(Basis(Vector3.UP, 0.4), c + Vector3(1.1, 0.0, -0.75)))


## Loose treasure on the dragon's hoard: the richest and most dangerous ground.
func _hoard_loose() -> void:
	var hc := Level.HOARD_CENTER
	var placed := 0
	var tries := 0
	while placed < 34 and tries < 400:
		tries += 1
		var a := rng.randf() * TAU
		var d := rng.randf_range(1.2, Level.HOARD_RADIUS - 0.2)
		var p := hc + Vector3(cos(a) * d, 0.0, sin(a) * d)
		p.y = Level.mound_height(Level.HOARD_RADIUS, Level.HOARD_HEIGHT, d)
		if _hits_dragon(p, 0.15):
			continue
		var id := "coin"
		if placed % 11 == 5:
			id = _gem_id()
		var b := _slope_basis(hc, p, d)
		_spawn(id, Transform3D(b, p + b.y * 0.012))
		placed += 1
	# A crown right by the dragon's nose, and a goblet near its forepaw.
	for spec in [["crown", Vector3(-3.45, 0.0, 1.25)], ["goblet", Vector3(-2.7, 0.0, 1.5)], [_gem_id(), Vector3(-3.6, 0.0, -0.9)]]:
		var p: Vector3 = dragon.to_global(spec[1])
		var d := Vector2(p.x - hc.x, p.z - hc.z).length()
		p.y = Level.mound_height(Level.HOARD_RADIUS, Level.HOARD_HEIGHT, d) + 0.01
		if not _hits_dragon(p, 0.08):
			var b := _slope_basis(hc, p, d)
			_spawn(spec[0], Transform3D(b, p + b.y * 0.02))


func _slope_basis(center: Vector3, p: Vector3, d: float) -> Basis:
	var dx := 0.02
	var h0 := Level.mound_height(Level.HOARD_RADIUS, Level.HOARD_HEIGHT, maxf(d - dx, 0.0))
	var h1 := Level.mound_height(Level.HOARD_RADIUS, Level.HOARD_HEIGHT, d + dx)
	var out := Vector3(p.x - center.x, 0.0, p.z - center.z).normalized()
	var n := Vector3(-out.x * (h1 - h0) / (2.0 * dx), 1.0, -out.z * (h1 - h0) / (2.0 * dx)).normalized()
	var x := n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(n)
	return Basis(x, n, z) * Basis(Vector3.UP, rng.randf() * TAU)


func _hits_dragon(world_p: Vector3, margin: float) -> bool:
	var p := dragon.to_local(world_p)
	var body := (p - Vector3(0.2, 0.85, 0.0)) / Vector3(2.1 + margin, 1.05 + margin, 1.45 + margin)
	if body.length() < 1.0:
		return true
	if p.distance_to(Vector3(-2.95, 0.5, 0.17)) < 0.75 + margin:
		return true
	for s in [-1.0, 1.0]:
		if p.distance_to(Vector3(-2.3, 0.2, 0.66 * s)) < 0.45 + margin or p.distance_to(Vector3(1.0, 0.45, 1.0 * s)) < 0.8 + margin:
			return true
	for i in dragon.model.tail_rest.size():
		var r := lerpf(0.42, 0.1, i / float(dragon.model.tail_rest.size() - 1))
		if p.distance_to(dragon.model.tail_rest[i]) < r * 1.3 + margin:
			return true
	return false


func _loose_coins_on_mound(c: Vector3, radius: float, height: float, count: int) -> void:
	for i in count:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * radius * 0.85
		var y := Level.mound_height(radius, height, d)
		_spawn("coin", Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.2)), c + Vector3(cos(a) * d, y + 0.012, sin(a) * d)))


# --- templates (frame: origin on the floor, local +Z faces roughly toward the entrance) ----------------------

func _tray_bridge(f: Transform3D) -> void:
	# Two columns, three layers of two ingots each (along local Z), 0.135 m tall.
	for col in [-0.19, 0.19]:
		for layer in 3:
			for k in [-0.03, 0.03]:
				_spawn("ingot", f * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(col + k, 0.0225 + layer * 0.045, 0.0)))
	var top := 0.136
	_spawn("tray", f * Transform3D(Basis.IDENTITY, Vector3(0.0, top, 0.0)))
	var surface := top + 0.014
	var goblets := 1 + rng.randi() % 2
	for i in goblets:
		_spawn("goblet", f * Transform3D(Basis.IDENTITY, Vector3(-0.12 if i == 0 else 0.12, surface + 0.001, rng.randf_range(-0.03, 0.03))))
	if goblets == 1:
		_spawn("crown" if rng.randf() < 0.35 else "goblet", f * Transform3D(Basis.IDENTITY, Vector3(0.12, surface + 0.001, 0.0)))
	for i in rng.randi_range(4, 9):
		_spawn("coin", f * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf_range(-0.05, 0.05), surface + 0.007 + (i / 3) * 0.013, rng.randf_range(-0.08, 0.08))))
	# Trapped underneath: a goblet on its side (base sticking out toward the dwarf) and a gem behind it.
	_spawn("goblet", f * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.064, 0.25)))
	_spawn(_gem_id(), f * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.0, 0.034, -0.08)))


func _pyramid(f: Transform3D) -> void:
	var rows := [[-0.08, 0.0, 0.08], [-0.04, 0.04], [0.0]]
	for r in rows.size():
		for z in rows[r]:
			_spawn("ingot", f * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0225 + r * 0.045 + 0.0005 * r, z)))
	_spawn("crown", f * Transform3D(Basis.IDENTITY, Vector3(0.38, 0.0, 0.1)))
	for i in rng.randi_range(3, 7):
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.25, 0.6)
		_spawn("coin", f * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(cos(a) * d, 0.007, sin(a) * d)))


func _chest_trap(f: Transform3D) -> void:
	# A rock under one end, a crown under the other: the chest pins the crown.
	_static_rock(f * Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.21, 0.06, 0.0)), Vector3(0.2, 0.12, 0.3))
	_spawn("crown", f * Transform3D(Basis.IDENTITY, Vector3(-0.19, 0.0, 0.0)))
	_spawn("chest", f * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.128, 0.0)))
	_spawn(_gem_id(), f * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-0.05, 0.034, 0.24)))
	if rng.randf() < 0.6:
		_spawn("goblet", f * Transform3D(Basis.IDENTITY, Vector3(0.45, 0.0, 0.3)))


func _sword_rack(f: Transform3D) -> void:
	# A display rack: two posts with two tiers of U-shaped cradles; the swords lie across them, blade flat. Lifting
	# one out cleanly means raising it straight up and over the pegs without knocking the one below (or the vases).
	var wood_mat := TreasureFactory.material_for(level.wood)
	var rack := StaticBody3D.new()
	rack.collision_layer = Layers.WORLD
	rack.set_meta(&"surface", level.wood)
	rack.transform = f
	add_child(rack)
	var tiers := [0.34, 0.62]
	# Posts under the blade (x = -0.32) and under the grip (x = +0.2).
	for x in [-0.32, 0.2]:
		_rack_box(rack, Vector3(x, 0.36, -0.1), Vector3(0.05, 0.72, 0.05), wood_mat)
		_rack_box(rack, Vector3(x, 0.025, -0.02), Vector3(0.09, 0.05, 0.36), wood_mat)
		for y in tiers:
			_rack_box(rack, Vector3(x, y - 0.015, 0.0), Vector3(0.05, 0.03, 0.17), wood_mat)
			for z in [-0.06, 0.06]:
				_rack_box(rack, Vector3(x, y + 0.02, z), Vector3(0.05, 0.04, 0.025), wood_mat)
	# Sword frame: blade flat (local y up), hilt toward +x, guard at x = 0.12 so the grip lies on the right post and
	# the centre of mass (0.13 m from the guard toward the tip) falls between the posts.
	var b := Basis(Vector3(0, 0, -1), Vector3.UP, Vector3.RIGHT)
	for y in tiers:
		_spawn("sword", f * Transform3D(b, Vector3(0.12, y + 0.0175, 0.0)))
	if rng.randf() < 0.5:
		_spawn("sword", f * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)) * b, Vector3(0.1, 0.017, 0.4)))
	for x in [-0.72, 0.7]:
		_spawn("vase", f * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(x, 0.0, 0.1)))


func _vase_ledge(f: Transform3D) -> void:
	_static_rock(f * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.14, 0.0)), Vector3(1.3, 0.28, 0.42))
	for x in [-0.42, 0.0, 0.42]:
		if x == 0.0 and rng.randf() < 0.4:
			_spawn("crown", f * Transform3D(Basis.IDENTITY, Vector3(x, 0.281, 0.0)))
		else:
			_spawn("vase", f * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(x, 0.281, 0.0)))
	_spawn("goblet", f * Transform3D(Basis.IDENTITY, Vector3(rng.randf_range(-0.4, 0.4), 0.0, 0.42)))


func _coin_mound(f: Transform3D) -> void:
	var r := rng.randf_range(0.8, 1.1)
	var h := rng.randf_range(0.18, 0.26)
	level.coin_mound(f.origin, r, h)
	_loose_coins_on_mound(f.origin, r, h, 14)
	if rng.randf() < 0.7:
		var b := _random_lying()
		_spawn(_gem_id(), Transform3D(b, f.origin + Vector3(0.0, h + 0.04, 0.0)))


func _static_rock(xf: Transform3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.set_meta(&"surface", level.stone)
	body.transform = xf
	add_child(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.46, 0.42)
	mat.roughness = 0.95
	m.material_override = mat
	body.add_child(m)


func _rack_box(body: StaticBody3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	body.add_child(cs)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = pos
	body.add_child(m)
