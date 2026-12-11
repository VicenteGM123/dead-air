class_name SaleZone
extends Area3D
## PROVISIONAL shop counter: treasures left resting inside the dungeon's sale crate are sold for their value.
## (The final shop and its justification are still undecided; see docs/DESIGN.md.) A treasure must be let go and
## lie still for SETTLE_TIME seconds, so dropping things in is part of the physical delivery, not a menu.

const SETTLE_TIME := 0.8
const STILL_SPEED := 0.12

var _timers := {}


func setup(size: Vector3) -> void:
	collision_layer = Layers.ZONES
	collision_mask = Layers.TREASURE
	monitoring = true
	monitorable = false
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	add_child(cs)


func _physics_process(dt: float) -> void:
	var inside := {}
	for b in get_overlapping_bodies():
		var t := b as Treasure
		if t == null or t.sold or t.held > 0 or not t.data.sellable:
			continue
		inside[t] = true
		if t.linear_velocity.length() < STILL_SPEED or t.sleeping:
			_timers[t] = _timers.get(t, 0.0) + dt
		else:
			_timers[t] = 0.0
		if _timers[t] >= SETTLE_TIME:
			_sell(t)
	for t in _timers.keys():
		if not inside.has(t):
			_timers.erase(t)


func _sell(t: Treasure) -> void:
	_timers.erase(t)
	var v := t.value()
	Run.add_money(v, t.global_position, t.data.name_key)
	Sfx.at(&"sell", t.global_position, -4.0 if v > 0 else -14.0, 1.0 + clampf(v / 2000.0, 0.0, 0.3))
	t.sell()
