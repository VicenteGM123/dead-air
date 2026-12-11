class_name HandConfig
extends Resource
## Tuning of the dwarf's two hands (data/hands/dwarf_hands.tres). Upgrades will change a copy of this at run time
## (strength gloves -> strength, stability -> wrist_torque / response, longer arms -> reach...).
##
## How a grip works (GrabSolver): every physics tick each hand is a soft point constraint between the grabbed
## point of the object and the hand's target, plus a "wrist" that tries to keep the object's orientation. Both are
## solved together with the other hand and applied as capped forces, so heavy objects sag, swing and need two hands.

@export_group("Reach")
## How far from the eyes a hand can grab (m).
@export var reach := 2.0
## Closest / farthest a held thing can be pulled / pushed with the mouse wheel (m from the eyes).
@export var min_hold := 0.35
@export var max_hold := 2.0
## Mouse-wheel step (m).
@export var wheel_step := 0.08
## A hand that is still reaching (button held, nothing grabbed yet) takes what the crosshair rests on for this long
## (s) while the view turns slower than reach_max_turn (rad/s). Sweeping the view across a pile grabs nothing.
@export var reach_dwell := 0.1
@export var reach_max_turn := 1.6
## Reaching for the object the OTHER hand holds (making it a two-handed hold, which then follows the view) needs a
## deliberate aim: the crosshair nearly still on it for this long.
@export var reach_same_dwell := 0.35
@export var reach_same_max_turn := 0.35

@export_group("Strength")
## Maximum force one hand can apply (N). 130 N lifts ~13 kg with one hand.
@export var strength := 130.0
## Maximum acceleration a hand imposes on what it holds (m/s^2, on top of gravity): a coin pushes like a coin,
## not with the full strength of the arm.
@export var max_accel := 30.0
## Maximum torque of one wrist (N*m): what keeps the orientation of what is held.
@export var wrist_torque := 7.0

@export_group("Response")
## Time constant of the position tracking (s). Lower = snappier, higher = floatier.
@export var response_time := 0.09
## Time constant of the orientation tracking (s).
@export var rot_response_time := 0.12
## A one-handed grip that stays at its limit for give_after seconds gives way: the held orientation (and, for an
## object resting on something, the sideways position) follow the object at wrist_yield_rate (1/s).
@export var wrist_yield_rate := 4.0
@export var give_after := 0.2
## One hand on a heavy object (weight over half its strength) that rests on something: sideways response scale.
@export var heavy_side_softness := 0.25
## Top speed of a hand (m/s) and of a wrist (rad/s).
@export var max_speed := 4.5
@export var max_ang_speed := 9.0
## Fraction of the velocity error corrected per solver pass (0..1). Below 1 the grip is softer and never rings.
@export_range(0.1, 1.0) var stiffness := 0.85
@export_range(0.1, 1.0) var rot_stiffness := 0.7
@export_range(1, 8) var solver_iterations := 4

@export_group("Grip")
## The grip slips when what is held is pulled farther than this from the hand (m), with the hand at the limit of
## its strength (too heavy, stuck, pressed into a wall), for break_time seconds. Merely lagging behind a fast turn
## of the view does not make it slip. Farther than 2 * break_distance it slips whatever the strain.
@export var break_distance := 0.5
@export var break_time := 0.35
## Strain (0..1) above which a stretched grip counts as overpowered.
@export var break_strain := 0.9
## The second hand only grabs the object the first one holds if it does so at least this far (m) from the first
## grip; nearer, it keeps reaching. This is what lets you press the other button while looking at what you hold
## (parking the first hand) without both hands ending up on the same spot.
@export var two_hand_min_span := 0.14
## A parked hand (holding still while the other hand works) is dragged along when the view turns farther than
## this from it (degrees).
@export var park_yaw_leash_deg := 70.0
## Rotation mode (hold R): radians per pixel of mouse motion.
@export var rotate_sensitivity := 0.006

@export_group("Carrying")
## Walking speed multiplier at full load (the carried mass equals what both hands can lift).
@export var full_load_speed := 0.45


## Mass (kg) one hand can lift and hold still.
func one_hand_capacity() -> float:
	return strength / 9.8
