class_name Layers
## Collision layer bits. They mirror [layer_names] in project.godot.

const WORLD := 1 ## Static architecture and decorative heaps.
const PLAYER := 2 ## The dwarf's capsule.
const TREASURE := 4 ## Every loose rigid body the hands can grab (treasures, tools, shards).
const DRAGON := 8 ## The dragon's body (static colliders; touching it is very loud).
const ZONES := 16 ## Areas (sale crate, room volumes). They collide with nothing.

## What a loose treasure collides with.
const TREASURE_MASK := WORLD | PLAYER | TREASURE | DRAGON
## What the hands' ray can stop on (walls block the reach; only treasures are grabbable).
const GRAB_RAY_MASK := WORLD | TREASURE | DRAGON
