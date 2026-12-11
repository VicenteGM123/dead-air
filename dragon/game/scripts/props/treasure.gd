class_name Treasure
extends RigidBody3D
## A loose treasure: a plain Jolt rigid body plus impact sensing. Built by TreasureFactory from a TreasureData.
##
## Noise sensing (in _integrate_forces, i.e. only while the body is awake):
##  * IMPACT: for each contact, the approach speed along the normal BEFORE the solver resolves it (Jolt reports the
##    pre-solve relative velocity). Resting contacts only ever show gravity's one-step pull (g*dt ~ 0.16 m/s), so
##    that is subtracted and anything under IMPACT_MIN_SPEED is ignored: piles at rest are silent, whatever they
##    weigh. Loudness = materials * sqrt(0.5 * reduced_mass) * speed (an amplitude, ~ sqrt of the energy), so a
##    falling coin is a tink and a falling chest is a crash. Treasure-on-treasure hits are reported once (by the
##    body with the higher instance id).
##  * SCRAPE: things sliding against each other (tangential speed at the contact) accumulate noise that is reported
##    every SCRAPE_PERIOD. Rolling is quiet; dragging a chest is not.
##  * TOUCH: anything bumping into the dragon itself.
##  * BREAK: fragile treasures shatter above data.break_speed.

const IMPACT_MIN_SPEED := 0.3
const TOUCH_MIN_SPEED := 0.12
const SCRAPE_MIN_SPEED := 0.12
const SCRAPE_PERIOD := 0.2
const SCRAPE_K := 0.2
const TOUCH_MULT := 2.5
const BREAK_LOUDNESS := 3.0
## Two impacts of one body closer than this (s) only count if the second is clearly louder (bounce chatter).
const IMPACT_COOLDOWN := 0.07

var data: TreasureData
## How many hands hold it right now.
var held := 0
var sold := false
var _broken := false
var _last_impact_ms := -100000
var _last_impact_loud := 0.0
var _scrape_acc := 0.0
var _scrape_t := 0.0
var _scrape_pos := Vector3.ZERO


func setup(d: TreasureData) -> void:
	data = d
	mass = d.mass
	var pm := PhysicsMaterial.new()
	pm.friction = d.get_friction()
	pm.bounce = d.get_bounce()
	physics_material_override = pm
	linear_damp = d.linear_damp
	angular_damp = d.angular_damp
	contact_monitor = true
	max_contacts_reported = 6
	continuous_cd = true
	can_sleep = true
	collision_layer = Layers.TREASURE
	collision_mask = Layers.TREASURE_MASK
	add_to_group(&"grabbable")
	add_to_group(&"treasure")


func on_grabbed() -> void:
	held += 1


func on_released() -> void:
	held = maxi(0, held - 1)


func value() -> int:
	return data.value if data else 0


func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	var n := st.get_contact_count()
	if n == 0:
		_scrape_acc = 0.0
		_scrape_t = 0.0
		return
	var gdt := st.total_gravity.length() * st.step
	var my_id := get_instance_id()
	var best_loud := 0.0
	var best_speed := 0.0
	var best_pos := Vector3.ZERO
	var best_kind := NoiseEvent.Kind.IMPACT
	var slide := 0.0
	var slide_k := 1.0
	for i in n:
		var other := st.get_contact_collider_object(i)
		var nrm := st.get_contact_local_normal(i)
		var rel := st.get_contact_local_velocity_at_position(i) - st.get_contact_collider_velocity_at_position(i)
		var vn := rel.dot(nrm)
		var approach := -vn - gdt * 1.25
		var other_t := other as Treasure
		var on_dragon := other is Node and (other as Node).is_in_group(&"dragon")
		var tangential := (rel - nrm * vn).length()
		if tangential > SCRAPE_MIN_SPEED and absf(vn) < 0.5:
			if other_t == null or other_t.get_instance_id() < my_id:
				var k := _surface_loudness(other, true)
				if tangential * k > slide * slide_k:
					slide = tangential
					slide_k = k
		var min_speed := TOUCH_MIN_SPEED if on_dragon else IMPACT_MIN_SPEED
		if approach < min_speed:
			continue
		if other_t != null and other_t.get_instance_id() > my_id:
			continue # the other body reports this one
		var m_red := mass
		if other_t != null and not other_t.freeze:
			m_red = mass * other_t.mass / (mass + other_t.mass)
		var loud := data.material.loudness * _surface_loudness(other, false) * sqrt(0.5 * m_red) * approach
		if on_dragon:
			loud *= TOUCH_MULT
		if loud > best_loud:
			best_loud = loud
			best_speed = approach
			best_pos = st.get_contact_local_position(i)
			best_kind = NoiseEvent.Kind.TOUCH if on_dragon else NoiseEvent.Kind.IMPACT
	if best_loud > 0.0:
		var now := Time.get_ticks_msec()
		if now - _last_impact_ms > IMPACT_COOLDOWN * 1000.0 or best_loud > _last_impact_loud * 1.5:
			_last_impact_ms = now
			_last_impact_loud = best_loud
			if data.fragile and best_speed > data.break_speed and not _broken and held == 0:
				_broken = true
				var loud_break := BREAK_LOUDNESS * data.material.loudness * sqrt(mass)
				NoiseBus.report(NoiseEvent.Kind.BREAK, best_pos, loud_break, self, data.get_sound_family())
				Sfx.shatter(best_pos, loud_break)
				_shatter.call_deferred(st.linear_velocity)
			else:
				NoiseBus.report(best_kind, best_pos, best_loud, self, data.get_sound_family())
				Sfx.impact(data.get_sound_family(), best_pos, best_loud, mass)
	# Sliding / dragging.
	if slide > 0.0:
		_scrape_acc += SCRAPE_K * data.material.scrape_loudness * slide_k * sqrt(mass) * slide * st.step
		_scrape_pos = global_position
	_scrape_t += st.step
	if _scrape_t >= SCRAPE_PERIOD:
		if _scrape_acc > 0.0:
			var loud_s := _scrape_acc / _scrape_t
			NoiseBus.report(NoiseEvent.Kind.SCRAPE, _scrape_pos, loud_s, self, data.get_sound_family())
			Sfx.scrape(data.get_sound_family(), _scrape_pos, loud_s, mass)
		_scrape_acc = 0.0
		_scrape_t = 0.0


## How loud the other side of a contact makes things (stone floors ring, the coin heap jingles, the dragon is soft
## but feels it).
func _surface_loudness(other: Object, scrape: bool) -> float:
	var sm: SurfaceMaterial = null
	if other is Treasure:
		sm = (other as Treasure).data.material
	elif other is Node and (other as Node).has_meta(&"surface"):
		sm = (other as Node).get_meta(&"surface")
	if sm == null:
		return 1.0
	return sm.scrape_loudness if scrape else sm.loudness


func _shatter(vel: Vector3) -> void:
	if not is_inside_tree():
		return
	var shard_data: TreasureData = load("res://data/treasures/shard.tres")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var parent := get_parent()
	var count := 5
	for i in count:
		var s := TreasureFactory.create(shard_data)
		var off := Vector3(rng.randf_range(-0.06, 0.06), rng.randf_range(0.02, 0.2), rng.randf_range(-0.06, 0.06))
		s.position = global_position + global_transform.basis * off
		s.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		parent.add_child(s)
		s.linear_velocity = vel * 0.4 + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.3, 1.2), rng.randf_range(-0.8, 0.8))
	queue_free()


## Sold in the dungeon: shrink away and disappear.
func sell() -> void:
	sold = true
	freeze = true
	collision_layer = 0
	collision_mask = 0
	# Physics bodies must not be scaled: shrink the visuals instead.
	var tw := create_tween().set_parallel(true)
	for c in get_children():
		if c is MeshInstance3D:
			tw.tween_property(c, "scale", (c as Node3D).scale * 0.05, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(queue_free)
