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
var _human_id := -1  # палец на «Я ЧЕЛОВЕК»
var _human_pos := Vector2.ZERO
var _human_t := 0.0
var _credits_y := 0.0

# жесты
var gest := {}                 # активный жест: {spot, id, angle, last}
var forced := {}               # жест посреди сцены: {spot, time, left, text}
var _phone := ""
var _phone_from := ""
var _phone_t := 0.0
var _shake_hint := 0.0
var counter := ""              # «Предохранители: 1 из 3»
var noise := -1.0              # громкость шагов, если важна
var map_tex: Texture2D
var _wave := 0.0
var note_text := ""
var mini := {}                 # кодовый замок или «повтори за светом»
var _note_title := ""
var _note_t := 0.0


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
	_phone_t = 0.0
	counter = ""
	noise = -1.0
	gest = {}
	forced = {}
	mini = {}
	_shake_hint = 0.0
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


## Сообщение на телефоне героя.
func phone(from: String, text: String, seconds := 5.0) -> void:
	_phone_from = from
	_phone = text
	_phone_t = seconds
	Hap.phone()
	Snd.sfx("click", 4.0, 1.6)


func show_note(title: String, text: String) -> void:
	_note_title = title
	note_text = text
	_note_t = 0.0


func shake_hint(progress: float) -> void:
	_shake_hint = progress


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
		if p.beast:
			list.append(["human", _human_at(), 52.0, "Я ЧЕЛОВЕК"])
	if main.can_dodge:
		list.append(["dodge", Vector2(s.x - m - 235, s.y - 80), 46.0, "РЫВОК"])
	if main.filters:
		list.append(["filter", Vector2(s.x - m - 95, s.y - 130), 56.0, ["СВЕТ: БЕЛЫЙ", "СВЕТ: СИНИЙ", "СВЕТ: КРАСНЫЙ"][p.filter]])
	if main.can_throw and p.stones > 0:
		list.append(["throw", Vector2(s.x - m - 95, s.y - 130), 56.0, "КИНУТЬ %d" % p.stones])
	if main.torch_allowed:
		list.append(["torch", Vector2(s.x - m - 22, 125), 30.0, "СВЕТ"])
	return list


## Кнопка вырывается из-под пальца, и чем ближе к победе, тем сильнее.
func _human_at() -> Vector2:
	var s = screen()
	var k = main.player.human_p
	var wide = (0.45 + 0.55 * k) * smoothstep(0.0, 0.12, k)
	return Vector2(s.x * 0.5 + sin(_human_t * 1.5) * 125.0 * wide, s.y - 84 - (0.5 - 0.5 * cos(_human_t * 2.3)) * 46.0 * wide)


func _human_tick(delta: float) -> void:
	var p = main.player
	if p == null or not p.beast:
		_human_t = 0.0
		return
	p.holding = _human_id >= 0
	p.grip = p.holding and _human_pos.distance_to(_human_at()) < 66.0
	if p.grip:
		_human_t += delta * (1.0 + p.human_p * 0.6)


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_press(e.index, e.position)
		else:
			_release(e.index)
	elif e is InputEventScreenDrag:
		_drag(e.index, e.position, e.relative)


func _press(id: int, pos: Vector2) -> void:
	if note_text != "":
		if _note_t > 0.7:
			note_text = ""
			Hap.tick()
		return
	if not mini.is_empty():
		_mini_press(pos)
		return
	if not forced.is_empty():
		_gest_start(id, pos, forced.spot)
		return
	if mode == "credits":
		if _credits_y > 60.0:
			main.on_button("menu")
		return
	if mode in ["menu", "dead", "choice", "chapters", "pause", "geo"]:
		for b in buttons:
			if b.rect.has_point(pos):
				Snd.sfx("click", 2.0)
				main.on_button(b.id)
				return
		return
	if mode != "play":
		return
	var f = main.focus_spot
	if not f.is_empty() and pos.distance_to(spot_screen(f)) < 125.0:
		_gest_start(id, pos, f)
		return
	for b in _play_buttons():
		if pos.distance_to(b[1]) <= b[2] + 12.0:
			_held[id] = b[0]
			if b[0] == "human":
				_human_id = id
				_human_pos = pos
				Hap.tap()
				return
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
	if not gest.is_empty() and gest.id == id:
		_gest_drag(pos, relative)
		return
	if mode != "play" or main.player == null:
		return
	if id == _human_id:
		_human_pos = pos
		return
	if id == _stick_id:
		_stick_to = pos
		var v = (pos - _stick_from) / 72.0
		main.player.move = v.limit_length(1.0)
		main.player.want_sprint = v.length() > 1.4
	elif id == _look_id:
		main.player.look(relative)


func _release(id: int) -> void:
	if not gest.is_empty() and gest.id == id:
		gest = {}
		return
	if id == _stick_id:
		_stick_id = -1
		if main.player:
			main.player.move = Vector2.ZERO
			main.player.want_sprint = false
	if id == _look_id:
		_look_id = -1
	if id == _human_id:
		_human_id = -1
	if _held.has(id):
		_action(_held[id], false)
		_held.erase(id)


func _release_all() -> void:
	gest = {}
	_stick_id = -1
	_look_id = -1
	_held.clear()
	_human_id = -1
	if main and main.player:
		main.player.move = Vector2.ZERO
		main.player.want_sprint = false


func _action(name_: String, down: bool) -> void:
	var p = main.player
	if p == null:
		return
	if not down:
		return
	match name_:
		"attack": p.attack()
		"dodge": p.dodge()
		"power": p.power()
		"filter": p.next_filter()
		"throw": p.throw_stone()
		"torch": p.set_flash(not p.flash_on)
		"pause": main.pause()


# ---------- жесты ----------

const HOW := {"hold": "держи палец", "pull": "потяни", "turn": "крути по кругу", "rub": "три пальцем", "tap": "бей пальцем", "tune": "лови волну"}


## Где на экране рисовать значок жеста.
func spot_screen(f: Dictionary) -> Vector2:
	var s = screen()
	if f.get("forced", false) or main.player == null:
		return Vector2(s.x * 0.5, s.y * 0.58)
	var cam: Camera3D = main.player.cam
	var at = f.pos + Vector3(0, f.y, 0)
	if cam.is_position_behind(at):
		return Vector2(s.x * 0.5, s.y * 0.5)
	var q = cam.unproject_position(at)
	return Vector2(clampf(q.x, s.x * 0.32, s.x * 0.68), clampf(q.y, s.y * 0.3, s.y * 0.64))


func _gest_start(id: int, pos: Vector2, f: Dictionary) -> void:
	if not gest.is_empty():
		if f.kind == "tap":
			_gest_add(f, 1.0 / f.need)
		return
	gest = {"spot": f, "id": id, "last": pos, "c": spot_screen(f), "tick": floori(f.p * 10.0)}
	if f.kind == "tap":
		_gest_add(f, 1.0 / f.need)
	Hap.tick()


func _gest_add(f: Dictionary, d: float) -> void:
	f.p = clampf(f.p + d, 0.0, 1.0)
	var t = floori(f.p * 12.0)
	if gest.get("tick", t) != t:
		gest["tick"] = t
		Hap.buzz(12, 0.25 + f.p * 0.6)


func _gest_drag(pos: Vector2, relative: Vector2) -> void:
	var f: Dictionary = gest.spot
	match f.kind:
		"pull":
			_gest_add(f, relative.dot(f.dir.normalized()) / (230.0 * f.need))
		"turn":
			var a = (gest.last - gest.c).angle()
			var b = (pos - gest.c).angle()
			if pos.distance_to(gest.c) > 18.0:
				_gest_add(f, absf(angle_difference(a, b)) / TAU / f.need)
		"rub":
			_gest_add(f, relative.length() / f.need)
		"tune":
			f["v"] = clampf(f.get("v", 0.5) + relative.x / 520.0, 0.0, 1.0)
	gest.last = pos


## Насколько близко поймана волна: 0..1.
static func tuned(f: Dictionary) -> float:
	return clampf(1.0 - absf(f.get("v", 0.5) - f.target) / 0.16, 0.0, 1.0)


func _gest_tick(delta: float) -> void:
	var list = []
	if not forced.is_empty():
		list.append(forced.spot)
	elif mode == "play" and main.world:
		list = main.world.spots
	for f in list:
		var mine = not gest.is_empty() and is_same(gest.spot, f)
		if mine and f.kind == "hold":
			_gest_add(f, delta / f.need)
		elif f.kind == "tune":
			var k = tuned(f)
			if mine and k > 0.72:
				_gest_add(f, delta / f.need)
			elif mine:
				f.p = maxf(0.0, f.p - delta * 0.5)
			if mine and randf() < delta * (3.0 + k * 22.0):
				Hap.buzz(8, 0.15 + k * 0.5)
		elif not mine and f.p > 0.0 and not f.keep:
			f.p = maxf(0.0, f.p - delta * (0.45 if f.kind == "tap" else 1.6))
		if f.step.is_valid() and (f.p > 0.0 or f.get("moved", false)):
			f["moved"] = f.p > 0.0
			f.step.call(f.p)
		if f.p >= 1.0:
			gest = {}
			Hap.tap()
			if f.get("forced", false):
				forced["done"] = true
			else:
				main.finish_spot(f)
			return
	if not forced.is_empty() and not forced.get("done", false):
		forced.left -= delta
		if forced.left <= 0.0:
			forced["done"] = true
			forced["fail"] = true


func _draw_gesture(f: Dictionary, how: String) -> void:
	var c = spot_screen(f)
	var on = not gest.is_empty() and is_same(gest.spot, f)
	var col = Color(1.0, 0.82, 0.42, 1.0 if on else 0.75 + 0.2 * sin(_time * 4.0))
	var r = 58.0
	ui.draw_circle(c, r + 8.0, Color(0, 0, 0, 0.42))
	match f.kind:
		"hold":
			ui.draw_arc(c, r, 0, TAU, 48, Color(1, 1, 1, 0.3), 4.0, true)
			ui.draw_arc(c, r, -PI / 2, -PI / 2 + TAU * f.p, 48, col, 9.0, true)
			ui.draw_circle(c, 20.0 + (5.0 if on else 3.0 * sin(_time * 4.0)), col)
		"tap":
			var beat = fmod(_time * 3.0, 1.0)
			ui.draw_arc(c, r * (0.45 + beat * 0.55), 0, TAU, 40, Color(col.r, col.g, col.b, 1.0 - beat), 5.0, true)
			ui.draw_circle(c, 24.0 - beat * 6.0, col)
			ui.draw_arc(c, r + 8.0, -PI / 2, -PI / 2 + TAU * f.p, 48, Color(1, 0.3, 0.25), 8.0, true)
		"pull":
			var d = f.dir.normalized()
			var a = c - d * 62.0
			var b = c + d * 62.0
			ui.draw_line(a, b, Color(1, 1, 1, 0.3), 8.0, true)
			ui.draw_line(a, a.lerp(b, f.p), col, 8.0, true)
			var n = Vector2(-d.y, d.x)
			ui.draw_colored_polygon(PackedVector2Array([b + d * 20.0, b - n * 14.0, b + n * 14.0]), col)
			var h = a.lerp(b, maxf(f.p, 0.0 if on else 0.25 + 0.25 * sin(_time * 3.0)))
			ui.draw_circle(h, 19.0, col)
		"turn":
			var a2 = _time * 2.2 if not on else (gest.last - c).angle()
			ui.draw_arc(c, r, 0, TAU, 48, Color(1, 1, 1, 0.28), 4.0, true)
			ui.draw_arc(c, r, -PI / 2, -PI / 2 + TAU * f.p, 48, col, 8.0, true)
			ui.draw_circle(c + Vector2(cos(a2), sin(a2)) * r, 15.0, col)
			ui.draw_line(c, c + Vector2(cos(a2), sin(a2)) * r, Color(col.r, col.g, col.b, 0.5), 4.0, true)
		"rub":
			var pts = PackedVector2Array()
			for i in 9:
				pts.append(c + Vector2(-50.0 + i * 12.5, 22.0 if i % 2 == 0 else -22.0))
			ui.draw_polyline(pts, Color(1, 1, 1, 0.3), 5.0, true)
			var k = 0.5 + 0.5 * sin(_time * 3.0)
			if not on:
				ui.draw_circle(c + Vector2(-50.0 + k * 100.0, sin(k * 25.0) * 20.0), 15.0, col)
			ui.draw_arc(c, r + 8.0, -PI / 2, -PI / 2 + TAU * f.p, 48, col, 7.0, true)
		"tune":
			var w = 300.0
			ui.draw_rect(Rect2(c - Vector2(w * 0.5 + 14, 48), Vector2(w + 28, 96)), Color(0.05, 0.03, 0.02, 0.85))
			var k2 = tuned(f)
			var wave = PackedVector2Array()
			for i in 61:
				var x = i / 60.0
				wave.append(c + Vector2((x - 0.5) * w, -14.0 + sin(x * 26.0 + _time * 9.0) * 17.0 * k2 + (randf() - 0.5) * 30.0 * (1.0 - k2)))
			ui.draw_polyline(wave, Color(0.4 + 0.6 * (1.0 - k2), 1.0, 0.55, 0.9), 2.5, true)
			for i in 25:
				var x2 = c.x + (i / 24.0 - 0.5) * w
				ui.draw_line(Vector2(x2, c.y + 20), Vector2(x2, c.y + (38 if i % 6 == 0 else 30)), Color(1, 0.9, 0.7, 0.6), 2.0)
			var nx = c.x + (f.get("v", 0.5) - 0.5) * w
			ui.draw_line(Vector2(nx, c.y + 10), Vector2(nx, c.y + 44), Color(1, 0.2, 0.15), 4.0)
			ui.draw_rect(Rect2(c + Vector2(-w * 0.5, 50), Vector2(w * f.p, 5)), col)
	var ty = c.y + r + 36.0
	_center_at(f_ui, Vector2(c.x, ty), f.label, 20, Color(1.0, 0.88, 0.6))
	if how != "":
		_center_at(f_ui, Vector2(c.x, ty + 22.0), how, 15, Color(1, 1, 1, 0.55))


func _center_at(font: Font, pos: Vector2, text: String, size: int, color: Color) -> void:
	_text(font, pos - Vector2(300, 0), text, size, color, 600.0, HORIZONTAL_ALIGNMENT_CENTER, 6)


# ---------- мини-игры: кодовый замок и «повтори» ----------

func _mini_rects() -> Array:
	var s = screen()
	var out := []
	if mini.kind == "code":
		for i in 12:
			out.append([["1", "2", "3", "4", "5", "6", "7", "8", "9", "СТЕР", "0", "УЙТИ"][i], Rect2(s.x * 0.5 - 156 + (i % 3) * 106, 176 + (i / 3) * 96, 98, 88)])
	else:
		for i in 4:
			out.append([str(i), Rect2(s.x * 0.5 - 330 + i * 168, 240, 156, 190)])
	return out


func _mini_press(pos: Vector2) -> void:
	if mini.has("done"):
		return
	for r in _mini_rects():
		if not r[1].has_point(pos):
			continue
		if mini.kind == "code":
			Hap.tap()
			Snd.sfx("click", 2.0, 1.5)
			match r[0]:
				"УЙТИ": mini["done"] = "no"
				"СТЕР": mini.typed = ""
				_:
					mini.typed += r[0]
					if mini.typed.length() >= mini.code.length():
						if mini.typed == mini.code:
							mini["done"] = "yes"
							Hap.heavy()
						else:
							mini.typed = ""
							mini["bad"] = 1.0
							Snd.sfx("sting_mid", -4.0)
							Hap.pattern([[90, 1.0, 50], [90, 1.0, 0]])
							if mini.has("wrong"):
								mini.wrong.call()
		elif mini.get("show", -1.0) < 0.0:
			var k = int(r[0])
			_simon_flash(k)
			if mini.seq[mini.at] == k:
				mini.at += 1
				if mini.at >= mini.seq.size():
					mini.round += 1
					if mini.round >= mini.rounds:
						mini["done"] = "yes"
						Hap.heavy()
					else:
						_simon_next()
			else:
				mini["bad"] = 1.0
				Snd.sfx("sting_mid", -2.0)
				Hap.pattern([[90, 1.0, 50], [90, 1.0, 0]])
				if mini.has("wrong"):
					mini.wrong.call()
				mini.at = 0
				mini.show = mini.seq.size() * 0.55 + 0.9
		return


func _simon_flash(k: int) -> void:
	mini["lit"] = k
	mini["lit_t"] = 0.3
	Snd.sfx("click", 6.0, [0.6, 0.85, 1.15, 1.5][k])
	# у каждой кнопки своя вибрация: можно играть вслепую
	Hap.buzz([30, 60, 100, 160][k], [0.35, 0.55, 0.8, 1.0][k])


func _simon_next() -> void:
	mini.seq = []
	for i in 3 + mini.round:
		mini.seq.append(randi() % 4)
	mini.at = 0
	mini.show = mini.seq.size() * 0.55 + 0.9


func _mini_tick(delta: float) -> void:
	if mini.is_empty():
		return
	mini["bad"] = maxf(0.0, mini.get("bad", 0.0) - delta)
	mini["lit_t"] = maxf(0.0, mini.get("lit_t", 0.0) - delta)
	if mini.kind == "simon" and mini.show > 0.0:
		var before = int((mini.show - 0.3) / 0.55)
		mini.show -= delta
		var now = int((mini.show - 0.3) / 0.55)
		if before != now and mini.show > 0.0:
			var k = mini.seq.size() - before
			if k >= 0 and k < mini.seq.size():
				_simon_flash(mini.seq[k])
		if mini.show <= 0.0:
			mini.show = -1.0


func _draw_mini(s: Vector2) -> void:
	ui.draw_rect(Rect2(Vector2.ZERO, s), Color(0.01, 0.0, 0.01, 0.78))
	var bad: float = mini.get("bad", 0.0)
	_center(f_title, 92, mini.title, 40, Color(0.9, 0.08, 0.09))
	if mini.kind == "code":
		var t = ""
		for i in mini.code.length():
			t += (mini.typed[i] if i < mini.typed.length() else "_") + " "
		_center(f_ui, 152, t, 40, Color(1.0, 0.3, 0.2) if bad > 0.0 else Color(0.5, 1.0, 0.6))
	else:
		_center(f_serif, 150, "Смотри и запоминай" if mini.show > 0.0 else "Повтори: %d из %d" % [mini.at, mini.seq.size()], 26, Color(1.0, 0.4, 0.3) if bad > 0.0 else Color(0.95, 0.92, 0.9))
		_center(f_serif, 480, "У каждого рычага своя вибрация", 18, Color(1, 1, 1, 0.55))
	var cols = [Color(0.9, 0.15, 0.12), Color(0.95, 0.7, 0.15), Color(0.2, 0.8, 0.4), Color(0.25, 0.5, 1.0)]
	for r in _mini_rects():
		if mini.kind == "code":
			ui.draw_rect(r[1], Color(0.1, 0.1, 0.12, 0.95))
			ui.draw_rect(r[1], Color(0.6, 0.6, 0.65, 0.6), false, 2.0)
			ui.draw_string(f_ui, r[1].position + Vector2(0, 55), r[0], HORIZONTAL_ALIGNMENT_CENTER, r[1].size.x, 34 if r[0].length() == 1 else 19, Color(1, 0.96, 0.9))
		else:
			var k = int(r[0])
			var on = mini.get("lit", -1) == k and mini.get("lit_t", 0.0) > 0.0
			ui.draw_rect(r[1], cols[k] * (1.0 if on else 0.22) + Color(0, 0, 0, 1))
			ui.draw_rect(r[1], cols[k], false, 3.0)
			ui.draw_rect(Rect2(r[1].position + Vector2(58, 30 if on else 90), Vector2(40, 70)), Color(0.85, 0.85, 0.88))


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
	_note_t += d
	_phone_t = maxf(0.0, _phone_t - d)
	if not (main and main.get_tree().paused):
		_gest_tick(d)
		_mini_tick(d)
	_credits_y += d * 38.0
	_human_tick(d)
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
		_text(f_serif, Vector2(m + 36, 318), "Она ждёт тебя у подъезда. Версия 0.3", 22, Color(0.9, 0.86, 0.84, 0.85))
		_text(f_ui, Vector2(s.x - m - 330, s.y - 26), "НАДЕНЬ НАУШНИКИ", 20, Color(1, 1, 1, 0.45 + 0.25 * sin(_time * 2.0)))
		_text(f_ui, Vector2(m + 36, 350), "CHELYAP × Claude", 17, Color(1.0, 0.45, 0.42, 0.8))
	elif mode == "chapters":
		_draw_map(s, m)
	elif mode == "geo":
		_draw_geo(s, m)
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
	if _hint_t > 0.0 and mode == "play" and _phone_t <= 0.0:
		var a3 = clampf(_hint_t / 0.6, 0.0, 1.0)
		_center(f_ui, 110 if boss_hp < 0.0 else 124, _hint, 19, Color(1.0, 0.85, 0.5, a3))
	if _phone_t > 0.0 and mode != "menu":
		var k3 = clampf(_phone_t / 0.3, 0.0, 1.0)
		var w3 = 430.0
		var x3 = s.x - m - w3 - 60.0
		var r3 = Rect2(x3, 18 - (1.0 - k3) * 110.0, w3, 84)
		ui.draw_style_box(_phone_box(), r3)
		ui.draw_string(f_ui, r3.position + Vector2(18, 27), _phone_from, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.45, 0.42))
		ui.draw_multiline_string(f_serif, r3.position + Vector2(18, 52), _phone, HORIZONTAL_ALIGNMENT_LEFT, w3 - 36, 20, 2, Color(0.97, 0.96, 0.95))
	if not mini.is_empty():
		_draw_mini(s)
	if note_text != "":
		ui.draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.72))
		var nr = Rect2(s.x * 0.5 - 300, 40, 600, s.y - 80)
		ui.draw_set_transform(s * 0.5, -0.012, Vector2.ONE)
		nr.position -= s * 0.5
		ui.draw_rect(nr, Color(0.79, 0.75, 0.66))
		for i in 9:
			ui.draw_circle(nr.position + Vector2(40 + i * 67 % 520, 60 + i * 97 % int(nr.size.y - 90)), 9.0 + i * 4 % 17, Color(0.6, 0.55, 0.45, 0.25))
		ui.draw_multiline_string(f_title, nr.position + Vector2(20, 66), _note_title, HORIZONTAL_ALIGNMENT_CENTER, 560, 42, 2, Color(0.45, 0.03, 0.03))
		ui.draw_multiline_string(f_serif, nr.position + Vector2(36, 128), note_text, HORIZONTAL_ALIGNMENT_LEFT, 528, 25, -1, Color(0.1, 0.08, 0.07))
		ui.draw_string(f_ui, nr.position + Vector2(20, nr.size.y - 16), "коснись, чтобы убрать", HORIZONTAL_ALIGNMENT_CENTER, 560, 14, Color(0.2, 0.15, 0.12, 0.6))
		ui.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not forced.is_empty() and not forced.get("done", false):
		_center(f_title, s.y * 0.3, forced.text, 52, Color(1.0, 0.12, 0.1), 10)
		_draw_gesture(forced.spot, HOW[forced.spot.kind])
		_bar(Vector2(s.x * 0.5 - 130, s.y * 0.34), 260, 6, forced.left / forced.time, Color(1, 1, 1, 0.8))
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
		var hc = Color(0.85, 0.35, 0.05) if not p.beast else Color(1.0, 0.1 + 0.15 * sin(_time * 7.0), 0.05)
		_bar(Vector2(x, 70), 270, 9, p.hunger / 100.0, hc)
		_text(f_ui, Vector2(x, 98), "ГОЛОД", 14, Color(1, 0.8, 0.7, 0.85))
		if p.beast:
			_text(f_ui, Vector2(x, 138), "УДАР ×10", 24, Color(1.0, 0.25 + 0.3 * absf(sin(_time * 6.0)), 0.15))
		_bar(Vector2(x + 90, 89), 180, 6, p.humanity / 100.0, Color(0.55, 0.75, 1.0))
		_text(f_ui, Vector2(x + 90, 112), "ЧЕЛОВЕЧНОСТЬ", 12, Color(0.75, 0.85, 1.0, 0.8))
	# цель
	if _goal != "" and _phone_t <= 0.0:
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
			if _human_id >= 0 and not p.grip:       # палец соскользнул
				tint = Color(1.0, 0.2, 0.15)
				ui.draw_line(_human_pos, b[1], Color(1.0, 0.3, 0.25, 0.7), 3.0, true)
			ui.draw_arc(b[1], b[2] + 10.0, -PI / 2, -PI / 2 + TAU * p.human_p, 48, tint, 8.0, true)
			_text(f_ui, Vector2(b[1].x - 200, b[1].y - b[2] - 24.0), "НЕ ОТПУСКАЙ" if p.grip else ("ВЕДИ ПАЛЕЦ ЗА КНОПКОЙ" if _human_id >= 0 else "ЗАЖМИ И ДЕРЖИ"), 15, Color(1, 1, 1, 0.8), 400.0, HORIZONTAL_ALIGNMENT_CENTER)
		_circle_button(b[1], b[2], b[3], tint, held or b[0] == "use")
		if b[0] == "power" and p.power_cd > 0.0:
			ui.draw_arc(b[1], b[2] - 5.0, -PI / 2, -PI / 2 + TAU * (p.power_cd / 5.0), 32, Color(0, 0, 0, 0.7), 9.0, true)
	if not main.focus_spot.is_empty() and forced.is_empty():
		_draw_gesture(main.focus_spot, HOW[main.focus_spot.kind])
	if counter != "":
		_center(f_ui, 74.0, counter, 18, Color(1.0, 0.85, 0.5, 0.95))
	if noise >= 0.0:
		var nc = Color(0.4, 1.0, 0.6) if noise < 0.4 else (Color(1.0, 0.8, 0.3) if noise < 0.75 else Color(1.0, 0.2, 0.15))
		_bar(Vector2(s.x * 0.5 - 90, s.y - 34), 180, 8, noise, nc)
		_center(f_ui, s.y - 42, "ШУМ", 13, Color(1, 1, 1, 0.55))
	if _shake_hint > 0.0:
		var j = Vector2(sin(_time * 38.0) * 7.0, 0)
		ui.draw_rect(Rect2(s * 0.5 + j - Vector2(46, 24), Vector2(92, 48)), Color(1.0, 0.82, 0.42, 0.85), false, 4.0)
		_center(f_ui, s.y * 0.5 + 62.0, "ПОТРЯСИ ТЕЛЕФОН", 22, Color(1.0, 0.85, 0.5))
		_center(f_ui, s.y * 0.5 + 86.0, "или стучи по кнопке СВЕТ", 15, Color(1, 1, 1, 0.55))
		_bar(Vector2(s.x * 0.5 - 90, s.y * 0.5 + 100), 180, 7, _shake_hint, Color(1.0, 0.82, 0.42))


## Карта города с местами и главами.
func _draw_map(s: Vector2, m: float) -> void:
	ui.draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.015, 0.025, 0.94))
	if map_tex == null:
		map_tex = load("res://assets/maps/city.png")
	var box = map_rect(s, m)
	var k = box.size.x / map_tex.get_width()
	var h = map_tex.get_height() * k
	ui.draw_texture_rect_region(map_tex, box, Rect2(0, (h - box.size.y) * 0.5 / k, map_tex.get_width(), box.size.y / k))
	ui.draw_rect(box, Color(0.5, 0.08, 0.1, 0.8), false, 2.0)
	_text(f_title, Vector2(m + 6, 52), "ТАМБОВ", 40, Color(0.86, 0.05, 0.07))
	var b = main.map_bounds
	for id in Geo.places:
		var p = Geo.places[id]
		var q = _map_point(box, h, b, p.lat, p.lon)
		if not box.has_point(q):
			continue
		var here = Geo.has_fix and Geo.here(id)
		var on = id == main.map_place
		ui.draw_circle(q, 7.0 + (3.0 * absf(sin(_time * 3.0)) if on else 0.0), Color(0.3, 1.0, 0.5) if here else (Color(1, 0.8, 0.3) if on else Color(1, 0.16, 0.14)))
		if on:
			ui.draw_string_outline(f_ui, q + Vector2(12, 6), p.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color.BLACK)
			ui.draw_string(f_ui, q + Vector2(12, 6), p.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.9, 0.7))
	if Geo.has_fix:
		var me = _map_point(box, h, b, Geo.lat, Geo.lon)
		if box.has_point(me):
			ui.draw_circle(me, 6.0, Color(0.35, 0.65, 1.0))
			ui.draw_arc(me, 10.0 + 8.0 * fmod(_time, 1.0), 0, TAU, 24, Color(0.35, 0.65, 1.0, 1.0 - fmod(_time, 1.0)), 2.0, true)


func map_rect(s: Vector2, m: float) -> Rect2:
	return Rect2(s.x * 0.52, 16, s.x * 0.48 - m, s.y - 32)


func _map_point(box: Rect2, h: float, b: Dictionary, lat: float, lon: float) -> Vector2:
	return box.position + Vector2((lon - b.lo0) / (b.lo1 - b.lo0) * box.size.x, (b.la1 - lat) / (b.la1 - b.la0) * h - (h - box.size.y) * 0.5)


## Радар: сколько осталось до места.
func _draw_geo(s: Vector2, m: float) -> void:
	ui.draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.015, 0.025, 0.96))
	var place: String = main.geo_place
	_text(f_title, Vector2(m + 6, 70), Geo.title(place).to_upper(), 46, Color(0.86, 0.05, 0.07), s.x * 0.5)
	var line = ""
	var d = Geo.distance(place)
	match Geo.status:
		"denied": line = "Нет доступа к геопозиции. Включи: Настройки → Конфиденциальность → Службы геолокации."
		"none": line = "На этом устройстве нет GPS."
		"wait", "off": line = "Ищу спутники..."
		"ok": line = "Ты на месте." if Geo.here(place) else "Тебе %s, осталось %s." % [Geo.side(place), ("%d м" % roundi(d)) if d < 1000.0 else ("%.1f км" % (d / 1000.0))]
	_text(f_serif, Vector2(m + 8, 150), line, 27, Color(0.95, 0.92, 0.9), s.x * 0.44)
	_text(f_serif, Vector2(m + 8, 262), "Чем ближе, тем чаще пульс. Смотри на дорогу, а не в экран: остановись, потом играй.", 19, Color(0.8, 0.78, 0.76, 0.75), s.x * 0.42)
	var c = Vector2(s.x * 0.76, s.y * 0.5)
	var R = s.y * 0.42
	for i in 4:
		ui.draw_arc(c, R * (i + 1) / 4.0, 0, TAU, 64, Color(0.7, 0.1, 0.12, 0.35), 2.0, true)
	var sweep = _time * 1.6
	for i in 14:
		ui.draw_line(c, c + Vector2(cos(sweep - i * 0.035), sin(sweep - i * 0.035)) * R, Color(1.0, 0.1, 0.1, 0.32 - i * 0.022), 3.0, true)
	ui.draw_circle(c, 6.0, Color(0.35, 0.65, 1.0))
	ui.draw_string(f_ui, c + Vector2(-20, -R - 6), "СЕВЕР", HORIZONTAL_ALIGNMENT_CENTER, 40, 12, Color(1, 1, 1, 0.5))
	if Geo.has_fix and Geo.places.has(place):
		var o = Geo.offset(place)
		var span = maxf(300.0, o.length() * 1.15)
		var q = c + Vector2(o.x, -o.y) / span * R
		var beat = 0.5 + 0.5 * sin(_time * lerpf(3.0, 12.0, clampf(1.0 - d / 1500.0, 0.0, 1.0)))
		ui.draw_circle(q, 9.0 + beat * 7.0, Color(1.0, 0.15, 0.1, 0.4))
		ui.draw_circle(q, 7.0, Color(1.0, 0.25, 0.15))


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


var _box_cache: StyleBoxFlat

func _phone_box() -> StyleBoxFlat:
	if _box_cache == null:
		_box_cache = StyleBoxFlat.new()
		_box_cache.bg_color = Color(0.09, 0.09, 0.11, 0.94)
		_box_cache.set_corner_radius_all(18)
		_box_cache.border_color = Color(1, 1, 1, 0.14)
		_box_cache.set_border_width_all(1)
	return _box_cache
