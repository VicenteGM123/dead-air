class_name SurfaceMaterial
extends Resource
## What a thing is made of: how it sounds, how loud it is, how it slides, and (for the placeholder art) how it
## looks. Shared by treasures (TreasureData.material) and by static surfaces (meta "surface" on world bodies).

## Sound family in AudioBank (coin, metal, metal_heavy, gem, wood, ceramic, stone, coins_heap).
@export var sound_family: StringName = &"stone"
## Multiplier of the impact noise this material makes (and, on static surfaces, of what lands on it).
@export var loudness := 1.0
## Multiplier of the noise made while sliding / being dragged.
@export var scrape_loudness := 1.0
## Footstep noise multiplier when the dwarf walks on it (static surfaces only).
@export var footstep_loudness := 1.0
@export_range(0.0, 2.0) var friction := 0.6
@export_range(0.0, 1.0) var bounce := 0.05

@export_group("Placeholder look")
@export var albedo := Color(0.8, 0.8, 0.8)
@export_range(0.0, 1.0) var metallic := 0.0
@export_range(0.0, 1.0) var roughness := 0.7
@export var emission := Color(0, 0, 0)
