class_name Hud
extends CanvasLayer
## Minimal HUD: a crosshair that becomes a ring over something grabbable (with its name and value), the money,
## two tiny hand markers, short "+value" notes when something is sold, the controls (F1) and the end-of-run card.
## The dragon's state is NOT shown here: its body and voice tell it. The alert bar in the debug panel (F3) exists
## only for development and balancing.

const GOLD := Color(1.0, 0.8, 0.38)
const INK := Color(0.98, 0.94, 0.86)
const SHADOW := Color(0, 0, 0, 0.55)
const LOCALES := ["en", "es", "zh_CN"]

var hands: HandsController
var dragon: Dragon
var player: Player
var layout: LairLayout

var _root: Control
var _canvas: _HudCanvas
var _money: Label
var _hover: Label
var _hint: Label
var _center: Label
var _debug: Label
var _lost: Control
var _lost_title: Label
var _lost_sub: Label
var _toasts: Array[Dictionary] = []
var _hint_time := 14.0
var _shown_money := 0.0
var _debug_on := false
var _fps_acc := 0.0


func setup(p_hands: HandsController, p_dragon: Dragon, p_player: Player, p_layout: LairLayout) -> void:
	hands = p_hands
	dragon = p_dragon
	player = p_player
	layout = p_layout
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_canvas = _HudCanvas.new()
	_canvas.hud = self
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_canvas)
	_money = _label(30, GOLD)
	_money.position = Vector2(64, 28)
	_hover = _label(18, INK)
	_hover.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint = _label(16, INK)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_center = _label(26, INK)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_debug = _label(13, Color(0.85, 0.95, 0.9))
	_debug_on = Run.arg_bool("debug")
	_build_lost_card()
	Run.money_changed.connect(_on_money)
	Run.treasure_sold.connect(_on_sold)
	Run.run_lost.connect(_on_lost)
	Run.run_escaped.connect(_on_escaped)


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_color_override(&"font_shadow_color", SHADOW)
	l.add_theme_constant_override(&"shadow_offset_x", 1)
	l.add_theme_constant_override(&"shadow_offset_y", 2)
	# A dark outline keeps the text readable over the bright gold.
	l.add_theme_color_override(&"font_outline_color", Color(0.08, 0.05, 0.03, 0.85))
	l.add_theme_constant_override(&"outline_size", maxi(4, size / 4))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	return l


func _build_lost_card() -> void:
	_lost = ColorRect.new()
	(_lost as ColorRect).color = Color(0.03, 0.01, 0.0, 0.0)
	_lost.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lost.visible = false
	_root.add_child(_lost)
	_lost_title = Label.new()
	_lost_title.add_theme_font_size_override(&"font_size", 54)
	_lost_title.add_theme_color_override(&"font_color", Color(1.0, 0.72, 0.4))
	_lost_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lost.add_child(_lost_title)
	_lost_sub = Label.new()
	_lost_sub.add_theme_font_size_override(&"font_size", 22)
	_lost_sub.add_theme_color_override(&"font_color", INK)
	_lost_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lost.add_child(_lost_sub)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_hints"):
		_hint_time = 14.0 if _hint_time <= 0.0 else 0.0
	elif event.is_action_pressed(&"toggle_debug"):
		_debug_on = not _debug_on
	elif event.is_action_pressed(&"cycle_language"):
		var i := LOCALES.find(TranslationServer.get_locale())
		TranslationServer.set_locale(LOCALES[(i + 1) % LOCALES.size()])


func _process(delta: float) -> void:
	var vs := _root.size
	_hint_time -= delta
	_shown_money = move_toward(_shown_money, Run.money, maxf(1.0, absf(Run.money - _shown_money) * 6.0) * delta)
	_money.text = str(int(round(_shown_money)))
	# Contextual info on what the crosshair points at.
	var hb := hands.hover_body if hands else null
	if hb is Treasure and Run.is_playing() and not hands.is_holding(hb):
		var t := hb as Treasure
		_hover.text = "%s  ·  %d" % [tr(t.data.name_key), t.value()] if t.value() > 0 else tr(t.data.name_key)
		_hover.visible = true
	else:
		_hover.visible = false
	_hover.size = Vector2(500, 30)
	_hover.position = Vector2(vs.x * 0.5 - 250, vs.y * 0.5 + 26)
	# Controls hint.
	_hint.visible = _hint_time > 0.0 and not Run.is_over()
	_hint.modulate.a = clampf(_hint_time / 1.5, 0.0, 1.0)
	_hint.text = tr("HINT_GOAL") + "\n" + tr("HINT_CONTROLS")
	_hint.size = Vector2(minf(vs.x - 80, 1100), 60)
	_hint.position = Vector2(vs.x * 0.5 - _hint.size.x * 0.5, vs.y - 120)
	# Center message: paused / settling.
	_center.size = Vector2(vs.x, 40)
	_center.position = Vector2(0, vs.y * 0.5 - 70)
	if Run.phase == Run.Phase.SETTLING:
		_center.text = ""
	elif Run.is_playing() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Run.args.has("shots"):
		_center.text = tr("CLICK_TO_PLAY")
	elif Run.is_playing() and _near_locked_gate():
		_center.text = tr("GATE_LOCKED")
	else:
		_center.text = ""
	_update_lost(delta, vs)
	# Debug panel.
	_debug.visible = _debug_on
	if _debug_on:
		_fps_acc = lerpf(_fps_acc, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1)
		_debug.text = _debug_text()
		_debug.position = Vector2(vs.x - 420, 20)
	# Toasts.
	for t in _toasts:
		t.t += delta
	_toasts = _toasts.filter(func(t: Dictionary) -> bool: return t.t < 1.6)
	_canvas.queue_redraw()


## Standing at the gate while it is still locked: the HUD says where the key is.
func _near_locked_gate() -> bool:
	var gate := get_tree().get_first_node_in_group(&"gate") as Node3D
	if gate == null or player == null or gate.get(&"unlocked"):
		return false
	var lock_pos: Vector3 = gate.get(&"lock_position")
	return player.global_position.distance_to(Vector3(lock_pos.x, player.global_position.y, lock_pos.z)) < 1.6


func _update_lost(delta: float, vs: Vector2) -> void:
	if not Run.is_over():
		_lost.visible = false
		return
	_lost.visible = true
	var cr := _lost as ColorRect
	cr.color.a = move_toward(cr.color.a, 0.72, delta * 0.5)
	var a := clampf((cr.color.a - 0.25) / 0.4, 0.0, 1.0)
	_lost_title.modulate.a = a
	_lost_sub.modulate.a = a
	_lost_title.size = Vector2(vs.x, 70)
	_lost_title.position = Vector2(0, vs.y * 0.42 - 60)
	_lost_sub.size = Vector2(vs.x, 70)
	_lost_sub.position = Vector2(0, vs.y * 0.42 + 20)


func can_restart() -> bool:
	return Run.is_over() and (_lost as ColorRect).color.a > 0.6


func _on_money(_money_now: int, _delta: int) -> void:
	pass


func _on_sold(value: int, _pos: Vector3, name_key: String) -> void:
	_toasts.append({"text": "+%d  %s" % [value, tr(name_key)], "t": 0.0})


func _on_lost(money_lost: int) -> void:
	(_lost as ColorRect).color = Color(0.03, 0.01, 0.0, 0.0)
	_lost_title.add_theme_color_override(&"font_color", Color(1.0, 0.72, 0.4))
	_lost_title.text = tr("LOST_TITLE")
	_lost_sub.text = tr("LOST_SUB") % money_lost + "\n" + tr("LOST_RETRY")


func _on_escaped(money: int) -> void:
	(_lost as ColorRect).color = Color(0.05, 0.09, 0.2, 0.0)
	_lost_title.add_theme_color_override(&"font_color", GOLD)
	_lost_title.text = tr("WIN_TITLE")
	_lost_sub.text = tr("WIN_SUB") % money + "\n" + tr("WIN_RETRY")


func _debug_text() -> String:
	var s := "DEBUG (F3)   seed %d   run %d\n" % [Run.run_seed, Run.run_index]
	if dragon:
		s += "dragon: %s   alert %.1f   disturbance %.2f\n" % [Dragon.State.keys()[dragon.state], dragon.alert, dragon.disturbance]
	var awake := 0
	var total := 0
	for t in get_tree().get_nodes_in_group(&"treasure"):
		total += 1
		if not (t as RigidBody3D).sleeping:
			awake += 1
	s += "bodies awake %d / %d   physics %.2f ms   fps %d\n" % [awake, total, _fps_acc, Engine.get_frames_per_second()]
	if layout:
		s += "treasure left: %d gold\n" % layout.total_value()
	for h in hands.hands:
		var nm: String = "L" if h.side == Hand.HandSide.LEFT else "R"
		s += "%s %s strain %.2f force %.0f N\n" % [nm, Hand.Mode.keys()[h.mode], h.strain, h.applied_force.length()]
	if player and player.floor_material:
		s += "floor: %s   speed x%.2f\n" % [player.floor_material.sound_family, hands.carry_speed_factor()]
	s += "noise (kind, source loudness -> heard, +alert):\n"
	var hist := NoiseBus.history
	for i in range(hist.size() - 1, maxi(-1, hist.size() - 7), -1):
		var e: NoiseEvent = hist[i]
		var p := dragon.perceive(e) if dragon else 0.0
		s += "  %-6s %-11s %.2f -> %.2f\n" % [NoiseEvent.kind_name(e.kind), e.family, e.loudness, p]
	return s


## Draws the crosshair, hand markers, money coin, toasts and the debug alert bar.
class _HudCanvas extends Control:
	var hud: Hud

	func _draw() -> void:
		if hud == null or hud.hands == null:
			return
		var vs := size
		var c := vs * 0.5
		var hover := hud.hands.hover_body != null and Run.is_playing()
		if not Run.is_over():
			if hover:
				draw_arc(c, 10.0, 0.0, TAU, 28, Color(1, 1, 1, 0.85), 2.0, true)
			else:
				draw_circle(c, 2.5, Color(1, 1, 1, 0.75))
			if hud.hands.rotating:
				draw_arc(c, 18.0, 0.3, PI - 0.3, 16, Color(1, 0.85, 0.5, 0.8), 2.0, true)
				draw_arc(c, 18.0, PI + 0.3, TAU - 0.3, 16, Color(1, 0.85, 0.5, 0.8), 2.0, true)
			# Hand markers: hollow = free, filled = holding, ring = parked (holding still), warm = straining.
			for h in hud.hands.hands:
				var s := -1.0 if h.side == Hand.HandSide.LEFT else 1.0
				var p := Vector2(c.x + s * 46.0, c.y + 30.0)
				var col := Color(1, 1, 1, 0.55)
				if h.is_gripping():
					col = Color(1, 1, 1, 0.9).lerp(Color(1.0, 0.45, 0.25, 0.95), h.strain)
					if h.mode == Hand.Mode.PARKED:
						draw_arc(p, 6.0, 0.0, TAU, 16, col, 2.0, true)
						draw_circle(p, 2.5, col)
					else:
						draw_circle(p, 5.0, col)
				elif h.mode == Hand.Mode.REACHING:
					draw_arc(p, 5.0, 0.0, TAU, 16, Color(1, 1, 1, 0.9), 1.5, true)
				else:
					draw_arc(p, 4.0, 0.0, TAU, 12, col, 1.0, true)
		# Money coin.
		draw_circle(Vector2(44, 46), 13.0, Hud.GOLD)
		draw_arc(Vector2(44, 46), 9.0, 0.0, TAU, 20, Hud.GOLD.darkened(0.35), 2.0, true)
		# Sold notes rising from the money.
		for t in hud._toasts:
			var a := clampf(1.6 - t.t, 0.0, 1.0)
			draw_string(get_theme_default_font(), Vector2(64, 96 + t.t * -18.0 + hud._toasts.find(t) * 24.0), t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(Hud.GOLD, a))
		# Debug alert bar.
		if hud._debug_on and hud.dragon:
			var cfg := hud.dragon.config
			var r := Rect2(vs.x - 420, 6, 380, 10)
			draw_rect(r, Color(0, 0, 0, 0.5))
			var f := hud.dragon.alert / cfg.awake_at
			var col := Color(0.4, 0.8, 0.5).lerp(Color(1.0, 0.3, 0.2), f)
			draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y)), col)
			for th in [cfg.restless_at, cfg.half_awake_at]:
				var x: float = r.position.x + r.size.x * th / cfg.awake_at
				draw_line(Vector2(x, r.position.y - 2), Vector2(x, r.end.y + 2), Color(1, 1, 1, 0.7), 1.0)
