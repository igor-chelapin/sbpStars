extends CanvasLayer
## Интерфейс и сенсорное управление.

var main
var fx := {"blood": 0.0, "glitch": 0.0, "fade": 0.0, "flash": 0.0, "wobble": 0.0, "vignette": 1.0, "hunger": 0.0}
var mode := "none"
var ui: Control
var post_mat: ShaderMaterial
var buttons: Array = []
var boss_hp := -1.0

var f_title: Font
var f_serif: Font
var f_italic: Font
var f_ui: Font

var _goal := ""
var _goal_t := 0.0
var _thought := ""
var _thought_t := 0.0
var _sub := ""
var _who := ""
var _sub_t := 0.0
var _card_title := ""
var _card_sub := ""
var _card_t := 0.0
var _card_len := 0.0
var _hint := ""
var _hint_t := 0.0
var _slash_t := 0.0
var _slash_n := 0
var _hurt_t := 0.0
var _hurt_from := Vector3.ZERO
var _fade_tween: Tween
var _time := 0.0

var _stick_id := -1
var _stick_from := Vector2.ZERO
var _stick_to := Vector2.ZERO
var _look_id := -1
var _held := {}      # палец -> кнопка
var _credits_y := 0.0


func setup(main_) -> void:
	main = main_
	f_title = load("res://assets/fonts/title.ttf")
	f_serif = load("res://assets/fonts/serif.ttf")
	f_italic = load("res://assets/fonts/italic.ttf")
	f_ui = load("res://assets/fonts/ui.ttf")
	var back = CanvasLayer.new()
	back.layer = 1
	add_child(back)
	var post = ColorRect.new()
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = load("res://shaders/post.gdshader")
	post.material = post_mat
	back.add_child(post)
	layer = 2
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(_draw_ui)
	add_child(ui)


# ---------- команды ----------

func reset() -> void:
	for k in fx:
		fx[k] = 1.0 if k == "vignette" else 0.0
	if _fade_tween:
		_fade_tween.kill()
	_goal = ""
	_thought_t = 0.0
	_sub_t = 0.0
	_card_t = 0.0
	_hint_t = 0.0
	_hurt_t = 0.0
	_slash_t = 0.0
	boss_hp = -1.0
	buttons.clear()
	_release_all()


func set_mode(m: String) -> void:
	mode = m
	buttons.clear()
	_release_all()
	if m == "credits":
		_credits_y = 0.0


func fade_to(value: float, duration: float) -> void:
	if _fade_tween:
		_fade_tween.kill()
	if duration <= 0.0:
		fx.fade = value
		return
	_fade_tween = create_tween()
	_fade_tween.tween_method(func(v): fx.fade = v, fx.fade, value, duration)


func goal(text: String) -> void:
	_goal = text
	_goal_t = 0.0


func thought(text: String, seconds := 3.2) -> void:
	_thought = text
	_thought_t = seconds


func subtitle(who: String, text: String, seconds: float) -> void:
	_who = who
	_sub = text
	_sub_t = seconds


func card(title: String, sub: String, seconds: float) -> void:
	_card_title = title
	_card_sub = sub
	_card_t = seconds
	_card_len = seconds


func hint(text: String, seconds := 5.0) -> void:
	_hint = text
	_hint_t = seconds


func slash(n: int) -> void:
	_slash_t = 0.2
	_slash_n = n


func hurt_from(p: Vector3) -> void:
	_hurt_from = p
	_hurt_t = 0.9


func add_button(id: String, label: String, rect: Rect2, primary := false) -> void:
	buttons.append({"id": id, "label": label, "rect": rect, "primary": primary})


func screen() -> Vector2:
	return ui.get_viewport_rect().size


## Отступы под вырез и скругления экрана.
func margins() -> Vector2:
	var s = screen()
	var win = Vector2(DisplayServer.window_get_size())
	var safe = DisplayServer.get_display_safe_area()
	if win.x <= 0 or safe.size.x <= 0 or not OS.has_feature("mobile"):
		return Vector2(24, 24)
	var k = s.x / win.x
	var left = maxf(0.0, safe.position.x * k)
	var right = maxf(0.0, (win.x - safe.end.x) * k)
	var m = maxf(24.0, maxf(left, right) + 8.0)
	return Vector2(m, m)


# ---------- касания ----------

func _play_buttons() -> Array:
	var s = screen()
	var m = margins().x
	var p = main.player
	var list = []
	if p == null:
		return list
	list.append(["pause", Vector2(s.x - m - 22, 44), 26.0, "II"])
	if main.combat:
		list.append(["attack", Vector2(s.x - m - 95, s.y - 130), 66.0, "БИТЬ"])
		if p.hunger >= 45.0:
			list.append(["power", Vector2(s.x - m - 220, s.y - 215), 46.0, "ГОЛОД"])
		if p.hunger >= 35.0:
			list.append(["human", Vector2(s.x * 0.5, s.y - 70), 52.0, "Я ЧЕЛОВЕК"])
	if main.can_dodge:
		list.append(["dodge", Vector2(s.x - m - 235, s.y - 80), 46.0, "РЫВОК"])
	if main.world and not main.world.spot_near(p.position).is_empty():
		list.append(["use", Vector2(s.x - m - 80, s.y - 290), 50.0, "ВЗЯТЬ" if "таблет" in main.world.spot_near(p.position).label else "ДЕЙСТВИЕ"])
	if main.torch_allowed:
		list.append(["torch", Vector2(s.x - m - 22, 125), 30.0, "СВЕТ"])
	return list


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_press(e.index, e.position)
		else:
			_release(e.index)
	elif e is InputEventScreenDrag:
		_drag(e.index, e.position, e.relative)


func _press(id: int, pos: Vector2) -> void:
	if mode == "credits":
		if _credits_y > 60.0:
			main.on_button("menu")
		return
	if mode == "menu" or mode == "dead" or mode == "choice" or mode == "chapters" or mode == "pause":
		for b in buttons:
			if b.rect.has_point(pos):
				Snd.sfx("click", 2.0)
				main.on_button(b.id)
				return
		return
	if mode != "play":
		return
	for b in _play_buttons():
		if pos.distance_to(b[1]) <= b[2] + 12.0:
			_held[id] = b[0]
			_action(b[0], true)
			# палец на кнопке справа тоже крутит камеру
			if pos.x > screen().x * 0.5 and b[0] != "pause" and _look_id < 0:
				_look_id = id
			return
	if pos.x < screen().x * 0.42:
		if _stick_id < 0:
			_stick_id = id
			_stick_from = pos
			_stick_to = pos
	elif _look_id < 0:
		_look_id = id


func _drag(id: int, pos: Vector2, relative: Vector2) -> void:
	if mode != "play" or main.player == null:
		return
	if id == _stick_id:
		_stick_to = pos
		var v = (pos - _stick_from) / 72.0
		main.player.move = v.limit_length(1.0)
		main.player.want_sprint = v.length() > 1.4
	elif id == _look_id:
		main.player.look(relative)


func _release(id: int) -> void:
	if id == _stick_id:
		_stick_id = -1
		if main.player:
			main.player.move = Vector2.ZERO
			main.player.want_sprint = false
	if id == _look_id:
		_look_id = -1
	if _held.has(id):
		_action(_held[id], false)
		_held.erase(id)


func _release_all() -> void:
	_stick_id = -1
	_look_id = -1
	_held.clear()
	if main and main.player:
		main.player.move = Vector2.ZERO
		main.player.want_sprint = false
		main.player.want_human = false


func _action(name_: String, down: bool) -> void:
	var p = main.player
	if p == null:
		return
	if name_ == "human":
		p.want_human = down
		return
	if not down:
		return
	match name_:
		"attack": p.attack()
		"dodge": p.dodge()
		"power": p.power()
		"use": main.use()
		"torch": p.set_flash(not p.flash_on)
		"pause": main.pause()


# ---------- рисование ----------

func _process(delta: float) -> void:
	_time += delta
	var d = delta
	_thought_t = maxf(0.0, _thought_t - d)
	_sub_t = maxf(0.0, _sub_t - d)
	_card_t = maxf(0.0, _card_t - d)
	_hint_t = maxf(0.0, _hint_t - d)
	_slash_t = maxf(0.0, _slash_t - d)
	_hurt_t = maxf(0.0, _hurt_t - d)
	_goal_t += d
	_credits_y += d * 38.0
	fx.blood = move_toward(fx.blood, 0.0, d * 0.9)
	fx.flash = move_toward(fx.flash, 0.0, d * 2.5)
	fx.glitch = move_toward(fx.glitch, 0.0, d * 0.8)
	var low = 0.0
	var p = main.player if main else null
	if p and main.bars:
		low = clampf((35.0 - p.health) / 35.0, 0.0, 1.0) * (0.35 + 0.15 * sin(_time * 5.0))
	post_mat.set_shader_parameter("blood", clampf(fx.blood + low, 0.0, 1.0))
	post_mat.set_shader_parameter("flash", fx.flash)
	post_mat.set_shader_parameter("glitch", fx.glitch)
	post_mat.set_shader_parameter("fade", fx.fade)
	post_mat.set_shader_parameter("wobble", fx.wobble)
	post_mat.set_shader_parameter("vignette", fx.vignette)
	var h = fx.hunger
	if p and main.bars:
		h = maxf(h, clampf((p.hunger - 55.0) / 45.0, 0.0, 1.0))
		if p.holding:
			h *= 0.5
	post_mat.set_shader_parameter("hunger", h)
	ui.queue_redraw()


func _text(font: Font, pos: Vector2, text: String, size: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, outline := 6) -> void:
	var o = Color(0, 0, 0, color.a * 0.85)
	ui.draw_multiline_string_outline(font, pos, text, align, width, size, -1, outline, o)
	ui.draw_multiline_string(font, pos, text, align, width, size, -1, color)


func _center(font: Font, y: float, text: String, size: int, color: Color, outline := 6) -> void:
	_text(font, Vector2(0, y), text, size, color, screen().x, HORIZONTAL_ALIGNMENT_CENTER, outline)


func _bar(pos: Vector2, w: float, h: float, value: float, color: Color) -> void:
	ui.draw_rect(Rect2(pos - Vector2(2, 2), Vector2(w + 4, h + 4)), Color(0, 0, 0, 0.55))
	ui.draw_rect(Rect2(pos, Vector2(w * clampf(value, 0.0, 1.0), h)), color)
	ui.draw_rect(Rect2(pos, Vector2(w * clampf(value, 0.0, 1.0), h * 0.35)), Color(1, 1, 1, 0.16))


func _circle_button(c: Vector2, r: float, label: String, tint: Color, active: bool) -> void:
	ui.draw_circle(c, r, Color(0.02, 0.0, 0.01, 0.62 if active else 0.38))
	ui.draw_arc(c, r, 0, TAU, 40, Color(tint.r, tint.g, tint.b, 0.95 if active else 0.6), 3.0, true)
	var size = int(clampf(r * 0.34, 13.0, 21.0))
	if label == "II":
		size = 22
	ui.draw_string(f_ui, c + Vector2(-r, size * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, size, Color(1, 0.94, 0.92, 0.92))


func _draw_ui() -> void:
	var s = screen()
	var m = margins().x
	var p = main.player
	if mode == "play" and p != null:
		_draw_play(s, m, p)
	elif mode == "menu":
		_text(f_title, Vector2(m + 30, 150), "ТАМБОВСКИЙ\nГУЛЬ", 84, Color(0.86, 0.05, 0.07), -1.0, HORIZONTAL_ALIGNMENT_LEFT, 12)
		_text(f_serif, Vector2(m + 36, 318), "Она ждёт тебя у подъезда. Демо 0.2", 22, Color(0.9, 0.86, 0.84, 0.85))
		_text(f_ui, Vector2(s.x - m - 330, s.y - 26), "НАДЕНЬ НАУШНИКИ", 20, Color(1, 1, 1, 0.45 + 0.25 * sin(_time * 2.0)))
	elif mode == "chapters":
		ui.draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.6))
		_center(f_title, 110, "ГЛАВЫ", 56, Color(0.86, 0.05, 0.07))
	elif mode == "pause":
		ui.draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.65))
		_center(f_title, 170, "ПАУЗА", 64, Color(0.86, 0.05, 0.07))
	elif mode == "dead":
		ui.draw_rect(Rect2(Vector2.ZERO, s), Color(0.06, 0, 0, 0.75))
		_center(f_title, 210, "ТЫ УМЕР", 110, Color(0.8, 0.02, 0.03), 14)
		_center(f_italic, 270, "Она будет ждать. Она умеет ждать.", 28, Color(0.85, 0.8, 0.8))
	elif mode == "choice":
		_center(f_title, 130, "ТЫ ТАК ГОЛОДЕН", 66, Color(0.9, 0.06, 0.08), 12)
	elif mode == "credits":
		ui.draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.93))
		var y = s.y - _credits_y
		for line in main.CREDITS:
			if y > -40 and y < s.y + 40:
				var big = line.begins_with("#")
				_center(f_title if big else f_serif, y, line.trim_prefix("#"), 42 if big else 23, Color(0.85, 0.06, 0.08) if big else Color(0.9, 0.88, 0.86))
			y += 62 if line.begins_with("#") else 34
		if y < 0:
			_credits_y = 0.0
		_text(f_ui, Vector2(m, s.y - 24), "нажми, чтобы выйти в меню", 16, Color(1, 1, 1, 0.4))
	# кнопки меню
	for b in buttons:
		var r: Rect2 = b.rect
		ui.draw_rect(r, Color(0.35, 0.0, 0.02, 0.85) if b.primary else Color(0.03, 0.02, 0.03, 0.72))
		ui.draw_rect(r, Color(0.85, 0.12, 0.14, 0.9), false, 2.0)
		ui.draw_string(f_ui, r.position + Vector2(0, r.size.y * 0.5 + 9), b.label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 25, Color(1, 0.95, 0.93))
	# мысли и субтитры
	if _thought_t > 0.0 and mode != "menu":
		var a = clampf(_thought_t / 0.5, 0.0, 1.0)
		_text(f_italic, Vector2(s.x * 0.18, s.y * 0.26), _thought, 29, Color(0.93, 0.9, 0.88, a), s.x * 0.64, HORIZONTAL_ALIGNMENT_CENTER)
	if _sub_t > 0.0 and mode != "menu":
		var a2 = clampf(_sub_t / 0.4, 0.0, 1.0)
		var y2 = s.y - (150.0 if mode == "play" else 78.0)
		if _who != "":
			var col = Color(1.0, 0.25, 0.28, a2) if _who == "Лера" else Color(0.7, 0.8, 1.0, a2)
			_center(f_ui, y2 - 38, _who.to_upper(), 18, col)
		_text(f_serif, Vector2(s.x * 0.14, y2), _sub, 30, Color(1, 0.97, 0.95, a2), s.x * 0.72, HORIZONTAL_ALIGNMENT_CENTER)
	if _hint_t > 0.0 and mode == "play":
		var a3 = clampf(_hint_t / 0.6, 0.0, 1.0)
		_center(f_ui, 110 if boss_hp < 0.0 else 124, _hint, 19, Color(1.0, 0.85, 0.5, a3))
	if _card_t > 0.0:
		var age = _card_len - _card_t
		var a4 = clampf(age / 0.6, 0.0, 1.0) * clampf(_card_t / 0.6, 0.0, 1.0)
		_center(f_title, s.y * 0.44, _card_title, 66, Color(0.86, 0.05, 0.07, a4), 10)
		_text(f_serif, Vector2(s.x * 0.16, s.y * 0.44 + 70), _card_sub, 27, Color(0.9, 0.87, 0.85, a4), s.x * 0.68, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_play(s: Vector2, m: float, p) -> void:
	# прицел
	ui.draw_circle(s * 0.5, 2.2, Color(1, 1, 1, 0.5))
	# когти
	if _slash_t > 0.0:
		var k = 1.0 - _slash_t / 0.2
		var flip = -1.0 if _slash_n == 2 else 1.0
		var c = s * 0.5 + Vector2(flip * 200.0 * (0.5 - k), 40.0 * k)
		for i in 3:
			var off = Vector2(flip * (i - 1) * 46.0, (i - 1) * 14.0)
			var a = c + off + Vector2(flip * 120, -150)
			var b = c + off + Vector2(-flip * 40, 20)
			var d = c + off + Vector2(-flip * 150, 120)
			if _slash_n == 3:
				a = c + off + Vector2((i - 1) * 60, -200)
				b = c + off + Vector2((i - 1) * 40, 0)
				d = c + off + Vector2((i - 1) * 10, 180)
			ui.draw_polyline(PackedVector2Array([a, b, d]), Color(1.0, 0.1, 0.1, (1.0 - k) * 0.9), 11.0 * (1.0 - k) + 2.0, true)
			ui.draw_polyline(PackedVector2Array([a, b, d]), Color(1.0, 0.85, 0.85, 1.0 - k), 3.0, true)
	# откуда ударили
	if _hurt_t > 0.0:
		var to = _hurt_from - p.position
		var ang = atan2(to.x, -to.z) + p.yaw - PI / 2.0
		ui.draw_arc(s * 0.5, 150.0, ang - 0.45, ang + 0.45, 20, Color(1.0, 0.08, 0.05, _hurt_t), 14.0, true)
	# полоски
	if main.bars:
		var x = m
		_bar(Vector2(x, 24), 270, 13, p.health / 100.0, Color(0.75, 0.05, 0.07))
		_bar(Vector2(x, 45), 190, 5, p.stamina / 100.0, Color(0.85, 0.85, 0.8, 0.8))
		var hc = Color(0.85, 0.35, 0.05) if p.hunger < 70 else Color(1.0, 0.1 + 0.15 * sin(_time * 7.0), 0.05)
		_bar(Vector2(x, 70), 270, 9, p.hunger / 100.0, hc)
		_text(f_ui, Vector2(x, 98), "ГОЛОД", 14, Color(1, 0.8, 0.7, 0.85))
		_bar(Vector2(x + 90, 89), 180, 6, p.humanity / 100.0, Color(0.55, 0.75, 1.0))
		_text(f_ui, Vector2(x + 90, 112), "ЧЕЛОВЕЧНОСТЬ", 12, Color(0.75, 0.85, 1.0, 0.8))
	# цель
	if _goal != "":
		var flashg = clampf(1.0 - _goal_t / 1.2, 0.0, 1.0)
		var gy = 46.0 if boss_hp < 0.0 else 88.0
		_center(f_ui, gy, _goal, 21, Color(1.0, 0.93 - flashg * 0.5, 0.88 - flashg * 0.7, 0.93))
	if boss_hp >= 0.0:
		var w = s.x * 0.36
		var bx = (s.x - w) * 0.5
		_bar(Vector2(bx, 40), w, 12, boss_hp, Color(0.65, 0.0, 0.12))
		_center(f_title, 32, "ЛЕРА", 28, Color(1.0, 0.3, 0.32))
	# метка цели
	if main.world and main.world.objective != null:
		_marker(s, p, main.world.objective)
	# стик
	if _stick_id >= 0:
		ui.draw_arc(_stick_from, 72.0, 0, TAU, 48, Color(1, 1, 1, 0.28), 3.0, true)
		var knob = _stick_from + (_stick_to - _stick_from).limit_length(100.0)
		var run = p.want_sprint
		ui.draw_circle(knob, 32.0, Color(1.0, 0.25, 0.2, 0.65) if run else Color(1, 1, 1, 0.4))
		if run:
			ui.draw_string(f_ui, knob + Vector2(-40, -44), "БЕГ", HORIZONTAL_ALIGNMENT_CENTER, 80, 16, Color(1, 0.6, 0.5))
	else:
		var home = Vector2(m + 110, s.y - 115)
		ui.draw_arc(home, 72.0, 0, TAU, 48, Color(1, 1, 1, 0.14), 3.0, true)
		ui.draw_circle(home, 30.0, Color(1, 1, 1, 0.12))
	# кнопки
	for b in _play_buttons():
		var held = _held.values().has(b[0])
		var tint = Color(0.95, 0.9, 0.9)
		if b[0] == "attack" or b[0] == "power":
			tint = Color(1.0, 0.2, 0.18)
		elif b[0] == "use":
			tint = Color(1.0, 0.8, 0.3)
		elif b[0] == "human":
			tint = Color(0.55, 0.75, 1.0)
		_circle_button(b[1], b[2], b[3], tint, held or b[0] == "use")
		if b[0] == "power" and p.power_cd > 0.0:
			ui.draw_arc(b[1], b[2] - 5.0, -PI / 2, -PI / 2 + TAU * (p.power_cd / 5.0), 32, Color(0, 0, 0, 0.7), 9.0, true)
	if not main.world.spot_near(p.position).is_empty():
		_center(f_ui, s.y * 0.5 + 70, main.world.spot_near(p.position).label, 22, Color(1.0, 0.85, 0.45))


func _marker(s: Vector2, p, target: Vector3) -> void:
	var cam: Camera3D = p.cam
	var behind = cam.is_position_behind(target)
	var pos = cam.unproject_position(target)
	if behind:
		var local = cam.global_transform.affine_inverse() * target
		pos = Vector2(s.x * (0.98 if local.x > 0 else 0.02), s.y * 0.5)
	pos.x = clampf(pos.x, 60.0, s.x - 60.0)
	pos.y = clampf(pos.y, 130.0, s.y - 240.0)
	var pulse = 1.0 + 0.15 * sin(_time * 4.0)
	var pts = PackedVector2Array([pos + Vector2(0, -11) * pulse, pos + Vector2(9, 0) * pulse, pos + Vector2(0, 11) * pulse, pos + Vector2(-9, 0) * pulse])
	ui.draw_colored_polygon(pts, Color(1.0, 0.75, 0.3, 0.8))
	var d = Vector2(target.x - p.position.x, target.z - p.position.z).length()
	ui.draw_string(f_ui, pos + Vector2(-40, 30), "%d м" % roundi(d), HORIZONTAL_ALIGNMENT_CENTER, 80, 15, Color(1, 0.9, 0.7, 0.85))
