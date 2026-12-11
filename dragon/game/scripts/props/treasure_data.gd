class_name TreasureData
extends Resource
## Definition of one kind of treasure: economy, physics and the placeholder shape. Add a new treasure by adding a
## .tres in data/treasures/ (and, if it needs a new silhouette, a Shape in TreasureFactory). No gameplay system
## special-cases treasure kinds: the challenge each one poses comes from its mass, size, shape and material.

enum Shape { COIN, GOBLET, INGOT, GEM, CROWN, CHEST, VASE, SWORD, TRAY, SHARD, KEY }
enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }

@export var id: StringName = &""
## Translation key of the display name (i18n/strings.csv).
@export var name_key := ""
## Money paid when sold in the dungeon.
@export var value := 1
## False for things the crate does not buy (the key).
@export var sellable := true
## Touching the gate's padlock with it opens the gate (the dragon's key).
@export var opens_gate := false
## Kilograms.
@export var mass := 0.1
@export var shape := Shape.COIN
## Scale of the base shape (TreasureFactory), per axis.
@export var size := Vector3.ONE
@export var material: SurfaceMaterial
## Overrides the material's friction when >= 0.
@export var friction := -1.0
## Overrides the material's bounce when >= 0.
@export var bounce := -1.0
## Fragile treasures shatter when an impact is faster than break_speed (m/s).
@export var fragile := false
@export var break_speed := 2.4
## Overrides the material's sound family when not empty.
@export var impact_sound: StringName = &""
@export var rarity := Rarity.COMMON
## Damping keeps small round things (coins, gems) from rolling forever.
@export var linear_damp := 0.1
@export var angular_damp := 0.3
## Tint multiplied over the material colour (gem colours, old silver...).
@export var tint := Color(1, 1, 1)
## Optional authored model for the final art; when set it replaces the procedural placeholder mesh
## (collision still comes from `shape` unless the scene provides CollisionShape3D children).
@export var model_scene: PackedScene


func get_friction() -> float:
	return friction if friction >= 0.0 else (material.friction if material else 0.6)


func get_bounce() -> float:
	return bounce if bounce >= 0.0 else (material.bounce if material else 0.05)


func get_sound_family() -> StringName:
	if impact_sound != &"":
		return impact_sound
	return material.sound_family if material else &"stone"
