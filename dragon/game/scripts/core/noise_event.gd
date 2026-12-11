class_name NoiseEvent
extends RefCounted
## One noise made somewhere in the world. `loudness` is an amplitude-like value at the source
## (1.0 ~ a gold coin dropped from 1.5 m onto stone); listeners apply their own distance falloff.

enum Kind {
	IMPACT, ## Two things hit each other.
	SCRAPE, ## Something heavy sliding or being dragged.
	BREAK, ## Something fragile shattered.
	FOOTSTEP, ## The dwarf walking.
	TOUCH, ## Something (or someone) bumped into the dragon itself.
}

var kind := Kind.IMPACT
var position := Vector3.ZERO
var loudness := 0.0
## The node that made it (a Treasure, the player...). May be freed later: check is_instance_valid.
var source: Object = null
## Sound family of the source (see AudioBank), for debug read-outs.
var family := &""
var time_ms := 0


static func make(p_kind: Kind, p_pos: Vector3, p_loudness: float, p_source: Object, p_family: StringName) -> NoiseEvent:
	var e := NoiseEvent.new()
	e.kind = p_kind
	e.position = p_pos
	e.loudness = p_loudness
	e.source = p_source
	e.family = p_family
	e.time_ms = Time.get_ticks_msec()
	return e


static func kind_name(k: Kind) -> String:
	return ["impact", "scrape", "break", "step", "touch"][k]
