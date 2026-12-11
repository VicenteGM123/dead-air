class_name GrabSolver
## The physics of the hands. Runs once per physics tick, before the physics step, and only ADDS capped forces to
## the grabbed bodies: Jolt still owns contacts, friction, sleeping and collisions with the world, so a held object
## is never teleported, never made kinematic and never loses its collisions.
##
## Each gripping hand is two soft constraints on the body it holds:
##  * a POINT constraint: the grabbed point of the object (fixed in the object's frame) should move toward the
##    hand's target. The desired point velocity is (target - point) / response_time, clamped to max_speed, plus the
##    target's own velocity (feed-forward, so turning the view does not leave things behind). The impulse that
##    produces that velocity change AT THAT POINT comes from the effective-mass matrix
##        K = (1/m) * I3 - [r]x * I^-1 * [r]x        (r = point - centre of mass, I^-1 in world space)
##    so a grip far from the centre of mass naturally makes the object swing and twist (torque, centre of mass).
##  * a WRIST constraint: the object's orientation should match the hand's target orientation.
##
## The total impulse of each constraint is clamped: the point by the hand's strength (and by max_accel * mass, so a
## coin never shoves like a whole arm), the wrist by wrist_torque. That clamp IS the feel of weight: light things
## follow the hand crisply, heavy ones lag, sag and swing, and some need the second hand. Both hands on the same
## body are solved together (sequential impulses, a few iterations) so they share the load instead of fighting or
## double-pushing. Gravity is included in the predicted velocity so a held object does not sink.
##
## Stability: velocity-level targets (no stiff springs), stiffness < 1 per pass, every impulse clamped, and
## nothing here ever exceeds what the hands could physically push, so a held object pressed into a wall simply
## stops against it.

const G := 9.8


## `hands` is every Hand; only those gripping a body take part.
static func solve(hands: Array, cfg: HandConfig, dt: float) -> void:
	var by_body := {}
	for h in hands:
		if h.is_gripping():
			if not by_body.has(h.body):
				by_body[h.body] = []
			by_body[h.body].append(h)
	for body in by_body:
		_solve_body(body, by_body[body], cfg, dt)


static func _solve_body(body: RigidBody3D, grips: Array, cfg: HandConfig, dt: float) -> void:
	var st := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if st == null:
		return
	if st.sleeping:
		st.sleeping = false
	var xf: Transform3D = st.transform
	var inv_m: float = st.inverse_mass
	if inv_m <= 0.0:
		return
	var mass := 1.0 / inv_m
	var inv_i: Basis = st.inverse_inertia_tensor
	var inertia: Basis = inv_i.inverse()
	var com: Vector3 = xf.origin + st.center_of_mass
	var cur_basis := xf.basis.orthonormalized()
	# Velocities as they will be after this step's gravity: the grips must also hold the weight.
	var v: Vector3 = st.linear_velocity + st.total_gravity * dt
	var w: Vector3 = st.angular_velocity

	var n := grips.size()
	var pts: Array[Vector3] = []
	var rs: Array[Vector3] = []
	var kinv: Array[Basis] = []
	var v_des: Array[Vector3] = []
	var w_des: Array[Vector3] = []
	var lin_cap: Array[float] = []
	var ang_cap: Array[float] = []
	var lin_acc: Array[Vector3] = []
	var ang_acc: Array[Vector3] = []
	for h in grips:
		var p: Vector3 = xf * h.local_point
		var r := p - com
		pts.append(p)
		rs.append(r)
		kinv.append(_effective_mass_matrix(inv_m, inv_i, r).inverse())
		# Point target velocity. One hand on something heavy that rests on something else (an end of a chest on a
		# rock) is soft sideways, like an arm: it lifts and lowers firmly but lets the grip swing along the arc the
		# object tips on. A real drag (a gap of more than a few cm) still pulls with all its strength.
		var vd: Vector3 = (h.target_pos - p) / cfg.response_time
		if n == 1 and mass * G > 0.5 * cfg.strength * h.strength_mult and st.get_contact_count() > 0:
			vd = Vector3(vd.x * cfg.heavy_side_softness, vd.y, vd.z * cfg.heavy_side_softness)
		if vd.length() > cfg.max_speed:
			vd = vd.normalized() * cfg.max_speed
		vd += h.target_vel.limit_length(cfg.max_speed)
		v_des.append(vd)
		# Wrist target angular velocity (shortest rotation from the current to the target orientation).
		var tb: Basis = h.target_basis
		var q := (tb * cur_basis.inverse()).get_rotation_quaternion()
		if q.w < 0.0:
			q = -q
		var axis := Vector3(q.x, q.y, q.z)
		var s_half := axis.length()
		var wd := Vector3.ZERO
		if s_half > 1e-6:
			var angle := 2.0 * atan2(s_half, q.w)
			wd = axis / s_half * (angle / cfg.rot_response_time)
			if wd.length() > cfg.max_ang_speed:
				wd = wd.normalized() * cfg.max_ang_speed
		wd += h.target_ang_vel.limit_length(cfg.max_ang_speed)
		w_des.append(wd)
		var strength: float = cfg.strength * h.strength_mult
		lin_cap.append(minf(strength, mass * (cfg.max_accel + G)) * dt)
		# A wrist cannot hold an orientation while the arm is already pulling with all its strength: it gives way
		# (so one hand can tip a heavy chest up by an edge instead of the wrist fighting the tilt).
		var give := smoothstep(0.75, 1.0, h.lin_load) if h.lin_sat_time > cfg.give_after else 0.0
		ang_cap.append(cfg.wrist_torque * h.torque_mult * lerpf(1.0, 0.3, give) * dt)
		lin_acc.append(Vector3.ZERO)
		ang_acc.append(Vector3.ZERO)

	var v0 := v
	var w0 := w
	for _it in cfg.solver_iterations:
		for i in n:
			# Point constraint.
			var vp := v + w.cross(rs[i])
			var dl: Vector3 = kinv[i] * (v_des[i] - vp) * cfg.stiffness
			var tot: Vector3 = lin_acc[i] + dl
			if tot.length() > lin_cap[i]:
				tot = tot.normalized() * lin_cap[i]
			dl = tot - lin_acc[i]
			lin_acc[i] = tot
			v += dl * inv_m
			w += inv_i * rs[i].cross(dl)
			# Wrist constraint.
			var dL: Vector3 = inertia * (w_des[i] - w) * cfg.rot_stiffness
			var totL: Vector3 = ang_acc[i] + dL
			if totL.length() > ang_cap[i]:
				totL = totL.normalized() * ang_cap[i]
			dL = totL - ang_acc[i]
			ang_acc[i] = totL
			w += inv_i * dL

	# A hand at the limit of its strength pulls toward where it wants the grip to go. (The exact free-body impulse
	# K^-1 * dv points elsewhere when the grip is far from the centre of mass: capped, it shoved a chest sideways off
	# its support instead of tipping it up.) And a straining LIFT pulls up: the few cm a tipping object's grip
	# swings sideways along its arc must not turn into a sideways shove (dragging, mostly horizontal, is unaffected).
	for i in n:
		if lin_acc[i].length() >= lin_cap[i] * 0.98:
			var dv: Vector3 = v_des[i] - (v0 + w0.cross(rs[i]))
			if dv.length() > 1e-4:
				var up_share := clampf(dv.y / dv.length(), 0.0, 1.0)
				var hk := 1.0 - 0.8 * up_share * up_share
				dv = Vector3(dv.x * hk, dv.y, dv.z * hk)
				lin_acc[i] = dv.normalized() * lin_acc[i].length()

	for i in n:
		var h = grips[i]
		body.apply_force(lin_acc[i] / dt, pts[i] - xf.origin)
		body.apply_torque(ang_acc[i] / dt)
		# How hard this hand is working (0 = relaxed, 1 = at the limit of its strength or of its wrist).
		var lin_load := lin_acc[i].length() / maxf(lin_cap[i], 1e-6)
		var ang_load := ang_acc[i].length() / maxf(ang_cap[i], 1e-6)
		h.lin_load = clampf(lin_load, 0.0, 1.0)
		h.ang_load = clampf(ang_load, 0.0, 1.0)
		h.strain = clampf(maxf(lin_load * 1.05 - 0.05, ang_load * 0.8), 0.0, 1.0)
		h.applied_force = lin_acc[i] / dt


## K = (1/m) * I3 - [r]x * I^-1 * [r]x, built column by column: K * v = v/m - r x (I^-1 * (r x v)).
## (Basis columns are its x, y, z axes; GDScript has no Basis subtraction.)
static func _effective_mass_matrix(inv_m: float, inv_i: Basis, r: Vector3) -> Basis:
	var cols: Array[Vector3] = []
	for e in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		cols.append(e * inv_m - r.cross(inv_i * r.cross(e)))
	return Basis(cols[0], cols[1], cols[2])
