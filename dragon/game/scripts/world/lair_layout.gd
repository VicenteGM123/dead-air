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

## Candidate pile slots on the vault's stone (the gold sea is no place for a careful pile): the landing, the
## crossing C1, the pillar plinths (narrow ledges: piles there are lined up along the ledge, facing the nave) and
## the dais right in front of the dragon's head. `face` is the point a pile turns its front to.
const SLOTS := [
	{"pos": Vector3(4.1, 0.0, -10.4), "face": Vector3(0.0, 0.0, -6.0), "jitter": 0.3},
	{"pos": Vector3(-1.7, Level.STONE_TOP, -24.0), "face": Vector3(0.0, 0.0, -14.0), "jitter": 0.25},
	{"pos": Vector3(1.8, Level.STONE_TOP, -25.1), "face": Vector3(0.0, 0.0, -14.0), "jitter": 0.25},
	{"pos": Vector3(-6.25, Level.STONE_TOP, -27.0), "face": Vector3(0.0, 0.0, -27.0), "jitter": 0.08, "ledge": true},
	{"pos": Vector3(6.25, Level.STONE_TOP, -27.2), "face": Vector3(0.0, 0.0, -27.2), "jitter": 0.08, "ledge": true},
	{"pos": Vector3(-1.9, Level.STONE_TOP, -34.0), "face": Vector3(0.0, 0.0, -24.0), "jitter": 0.2},
	{"pos": Vector3(6.25, Level.STONE_TOP, -37.0), "face": Vector3(0.0, 0.0, -37.0), "jitter": 0.08, "ledge": true},
	{"pos": Vector3(-6.25, Level.STONE_TOP, -17.0), "face": Vector3(0.0, 0.0, -17.0), "jitter": 0.08, "ledge": true},
]

var level: Level
var dragon: Dragon
var rng := RandomNumberGenerator.new()
var spawned: Array[Treasure] = []
## Which template went where (debug / tests): [{name, position}].
var placements: Array[Dictionary] = []
var _data := {}
## The dragon's key (see _place_key).
var key: Treasure


func build(p_level: Level, p_dragon: Dragon, run_seed: int) -> void:
	level = p_level
	dragon = p_dragon
	rng.seed = run_seed
	for id in ["coin", "goblet", "ingot", "gem_ruby", "gem_emerald", "gem_sapphire", "crown", "chest", "vase", "sword", "tray", "key"]:
		_data[id] = load("res://data/treasures/%s.tres" % id)
	_entrance_spill(Vector3(-1.5, 0.0, -9.2))
	_hoard_loose()
	var templates := [&"tray_bridge", &"pyramid", &"chest_trap", &"sword_rack", &"vase_ledge"]
	var slots := SLOTS.duplicate()
	_shuffle(slots)
	_shuffle(templates)
	for i in slots.size():
		var s: Dictionary = slots[i]
		var j: float = s.jitter
		var origin: Vector3 = s.pos + Vector3(rng.randf_range(-j, j), 0.0, rng.randf_range(-j, j) * (4.0 if s.get("ledge", false) else 1.0))
		# Turn each pile so its interesting side roughly faces the way the dwarf comes.
		var to_face: Vector3 = s.face - origin
		var yaw := atan2(to_face.x, to_face.z) + (rng.randf_range(-0.12, 0.12) if s.get("ledge", false) else rng.randf_range(-0.6, 0.6))
		var frame := Transform3D(Basis(Vector3.UP, yaw), origin)
		var t: StringName = templates[i] if i < templates.size() else &"coin_mound"
		placements.append({"name": t, "position": origin, "face": s.face})
		call("_" + String(t), frame)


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


## The least upright gold normal around `p` (within `r`): a flat spot on a dune crest is not a safe place.
func _steepest(p: Vector3, r: float) -> float:
	var sea := level.gold
	var lo := sea.normal(p.x, p.z).y
	for k in 6:
		var a := TAU * k / 6.0
		lo = minf(lo, sea.normal(p.x + cos(a) * r, p.z + sin(a) * r).y)
	return lo


## Spawns a treasure resting on a surface point (normal `up`): its lowest collision point just touches it, so
## nothing starts buried in the gold (a body that starts under a height field falls through it).
func _spawn_on(id: String, b: Basis, surface: Vector3, up := Vector3.ZERO) -> Treasure:
	if up == Vector3.ZERO:
		up = level.gold.normal(surface.x, surface.z) if level.gold.contains(surface.x, surface.z) else Vector3.UP
	var t := _spawn(id, Transform3D(b, surface))
	t.global_position = surface + up * (-_lowest(t, b.inverse() * up) + 0.004)
	t.set_meta(&"spawn_pos", t.global_position)
	return t


## Lowest extent of a treasure's collision shapes along `dir` (in its own frame).
static func _lowest(t: Treasure, dir := Vector3.UP) -> float:
	var lo := 0.0
	for c in t.get_children():
		var cs := c as CollisionShape3D
		if cs == null or cs.shape == null:
			continue
		var pts := PackedVector3Array()
		var sh := cs.shape
		if sh is ConvexPolygonShape3D:
			pts = (sh as ConvexPolygonShape3D).points
		elif sh is BoxShape3D:
			var e := (sh as BoxShape3D).size * 0.5
			for k in 8:
				pts.append(Vector3(e.x * (1 if k & 1 else -1), e.y * (1 if k & 2 else -1), e.z * (1 if k & 4 else -1)))
		elif sh is CylinderShape3D:
			var cy := sh as CylinderShape3D
			for k in 16:
				var a := TAU * k / 16.0
				for y in [-cy.height * 0.5, cy.height * 0.5]:
					pts.append(Vector3(cos(a) * cy.radius, y, sin(a) * cy.radius))
		elif sh is SphereShape3D:
			pts.append(Vector3(0, -(sh as SphereShape3D).radius, 0))
		elif sh is CapsuleShape3D:
			pts.append(Vector3(0, -(sh as CapsuleShape3D).height * 0.5, 0))
		for q in pts:
			lo = minf(lo, (cs.transform * q).dot(dir.normalized()))
	return lo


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


## Loose treasure on the gold around the dragon's mountain: the richest and most dangerous ground (every step on
## the coins is loud, and the dragon is right there).
func _hoard_loose() -> void:
	var sea := level.gold
	var placed := 0
	var tries := 0
	var spots: Array[Vector3] = []
	while placed < 60 and tries < 1500:
		tries += 1
		var p := Vector3(rng.randf_range(-11.0, 11.0), 0.0, rng.randf_range(-42.0, -17.0))
		# away from the stone: the gold dips toward every wall and things would slide into the dip
		if sea.platform_distance(p.x, p.z).x < 1.2:
			continue
		p.y = sea.height(p.x, p.z)
		var id := "coin"
		if placed % 9 == 4:
			id = _gem_id()
		elif placed % 13 == 7:
			id = "goblet"
		# only where it lies fairly flat (on a steep dune it would slide and clink for ever; a goblet rolls)
		# (and not up the dragon's mountain: it is steep, and anything that slides down it ends up in its claws)
		var on_mountain := Vector2((p.x - sea.mountain_center.x) * 0.92, p.z - sea.mountain_center.y).length() < sea.mountain_radius * 0.85
		if on_mountain or _steepest(p, 0.6) < (0.975 if id == "goblet" else 0.93) or _hits_dragon(p, 0.25):
			continue
		var crowded := false
		for q in spots:
			if q.distance_to(p) < 0.3:
				crowded = true
				break
		if crowded:
			continue
		spots.append(p)
		var b := _ground_basis(p)
		if id.begins_with("gem"):
			b = b * Basis(Vector3.RIGHT, PI * 0.5) # lying on its side, not on its point
		var t := _spawn_on(id, b, p)
		t.sleeping = true # lying in the coins for centuries
		placed += 1
	# Right under its nose: a crown, a goblet by a forepaw, a gem (spots from dragon.json, moved to the flattest
	# free ground nearby so they lie still).
	for spec in dragon.model.bait_points():
		var p := _flat_spot(spec.position, 2.5)
		if p.x > 1e8:
			continue
		var on_stone := sea.platform_distance(p.x, p.z).x <= 0.0
		var b := Basis(Vector3.UP, rng.randf() * TAU) if on_stone else _ground_basis(p)
		var id: String = spec.id if spec.id != "gem" else _gem_id()
		if id.begins_with("gem"):
			b = b * Basis(Vector3.RIGHT, PI * 0.5)
		var t := _spawn_on(id, b, p, Vector3.UP if on_stone else Vector3.ZERO)
		if not on_stone:
			t.sleeping = true
	_place_key()


## The key to the gate, across the dragon's right forepaw: it glows and glints, so it is the first thing the eye
## finds in the hall, and taking it means reaching right over the dragon.
func _place_key() -> void:
	var rest := dragon.model.key_rest()
	var b := rest.basis * Basis(Vector3.UP, PI * 0.5 + rng.randf_range(-0.25, 0.25))
	key = _spawn_on("key", b, rest.origin, rest.basis.y)
	key.sleeping = true
	KeyGlow.attach(key)


## The flattest free spot on the ground within `radius` of `near` (x > 1e8 if none).
func _flat_spot(near: Vector3, radius: float) -> Vector3:
	var sea := level.gold
	var best := Vector3(1e9, 0, 0)
	var best_n := -1.0
	for i in 40:
		var a := TAU * i / 40.0 * 3.7
		var r := radius * sqrt(i / 40.0)
		var p := near + Vector3(cos(a) * r, 0.0, sin(a) * r)
		p.y = level.ground_height(p.x, p.z) + 0.01
		if _hits_dragon(p, 0.3) or _hits_dragon(p + Vector3.UP * 0.15, 0.3):
			continue
		var on_stone := sea.platform_distance(p.x, p.z).x <= 0.0
		var ny := 1.0 if on_stone else sea.normal(p.x, p.z).y
		if ny < 0.93:
			continue
		var pdx := sea.platform_distance(p.x, p.z).x
		if (on_stone and pdx > -0.3) or (not on_stone and pdx < 1.2):
			continue # not right on the edge, nor in the dip at the foot of the stone
		if ny > best_n + 0.02:
			best_n = ny
			best = p
	return best


## Lying on the gold: aligned with its surface, random spin.
func _ground_basis(p: Vector3) -> Basis:
	var n := level.gold.normal(p.x, p.z)
	var x := n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(x, n, x.cross(n)) * Basis(Vector3.UP, rng.randf() * TAU)


func _hits_dragon(world_p: Vector3, margin: float) -> bool:
	return dragon.model.blocks(world_p, margin)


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
	var wood_mat := MatLib.get_mat("wood")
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
	m.material_override = MatLib.get_mat("stone_trim")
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
