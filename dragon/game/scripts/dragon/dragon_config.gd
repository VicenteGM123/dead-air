class_name DragonConfig
extends Resource
## How the dragon hears (data/dragon/dragon.tres). See docs/DESIGN.md, "Noise and the dragon".
##
## perceived = loudness * min(1, hearing_distance / distance) * room_factor(source) * sensitivity(state)
## Noises under min_perceived are ignored entirely. Each heard noise raises the alert by
##     perceived * alert_gain * (1 + cluster_boost * disturbance)
## where `disturbance` is the sum of what it heard recently (fading with cluster_time): an isolated clink barely
## matters, a cascade of them does. A single noise can raise the alert by at most max_single_event (so even a
## disaster from deep sleep leaves a last warning). After calm_delay seconds without noticeable noise the alert
## falls again. The sensitivity never depends on money or progress: only on how awake the dragon already is.

@export_group("Hearing")
## Within this distance (m) a noise is heard at full loudness; beyond it, loudness falls as 1/distance.
@export var hearing_distance := 2.5
@export var min_perceived := 0.03
@export var alert_gain := 9.0
@export var cluster_time := 1.6
@export var cluster_boost := 1.0
@export var max_single_event := 70.0
@export var sensitivity_deep := 0.8
@export var sensitivity_restless := 1.0
@export var sensitivity_half_awake := 1.3

@export_group("Calming down")
@export var calm_delay := 3.0
## Perceived loudness that counts as "noise" for the calm timer.
@export var calm_level := 0.08
## Alert points lost per second once calm, per state (deep, restless, half awake).
@export var decay_deep := 4.0
@export var decay_restless := 3.0
@export var decay_half_awake := 2.0

@export_group("States")
@export var restless_at := 30.0
@export var half_awake_at := 60.0
@export var awake_at := 100.0
## Going back down a state needs the alert this far below its threshold.
@export var hysteresis := 6.0
