extends "res://src/mall.gd"
## Глава 5. «Манекены»: галерея, где нельзя отворачиваться.

const Mannequin = preload("res://src/mannequin.gd")

var dolls: Array = []
var blackout := false
var found := 0
var centre                     # манекен с твоим лицом
var _dark_t := 14.0
var step := 0
var lift: Array = []
const PARTS := [
	["1", "Снять толстовку", "rub", "ТОЛСТОВКА", 2200.0],
	["2", "Развязать шнурки", "turn", "КРОССОВКИ", 2.5],
	["3", "Вынуть телефон", "pull", "ТЕЛЕФОН", 1.4],
	["4", "Разжать пальцы", "tap", "КЛЮЧИ", 9.0],
]


func build() -> void:
	step_sound = "step_tile"
	C = 3.0
	H = 4.6
	MAP = [
		"############################",
		"#......V......VV......V....#",
		"#..1...g..k...VV...k..g..2.#",
		"#......V......VV......V....#",
		"#......g......VV......g....#",
		"#VVV.VVVVVgg.VVVVg.ggVVVV.V#",
		"V..........................V",
		"V..........................V",
		"V....XX..............XX....V",
		"#....XX......CC......XX....#",
		"V....XX......CC......XX....V",
		"V....XX..............XX....V",
		"V....XX..............XX....V",
		"#..........................#",
		"V..........................V",
		"#V.VVVVgg.VVV#L##VV.ggVVV.V#",
		"#.....V......#L#......V....#",
		"#.....g..k...###...k..g....#",
		"#..3..V......VV.......V..4.#",
		"#.....g......VV.......g....#",
		"#.....V......VV.......V....#",
		"############################",
	]
	# по фото: светлый полированный пол, кремовые ярусы, атриум под стеклянной крышей
	tex.floor = "porc"
	tex.floor_uv = 1.2
	tex.floor_tint = Color(0.68, 0.62, 0.54)
	tex.wall = "paintw"
	tex.ceil = "oceil"
	tex.ceil_tint = Color(0.85, 0.78, 0.68)
	tex.wall_tint = Color(1.15, 1.0, 0.78)
	atrium = Rect2i(4, 7, 20, 7)
	lamp_color = Color(1.0, 0.86, 0.68)
	lamp_dead = 0.3
	build_mall(0.011, 1.5)
	lift_tower(at(5.5, 8.6), H * 3.0 + 0.6, 0.1)
	lift_tower(at(5.5, 11.4), H * 3.0 + 0.6, H * 2.0)
	escalator(at(21.0, 12.3), at(21.0, 7.6) + Vector3(0, H, 0))
	escalator(at(22.0, 7.7) + Vector3(0, H, 0), at(22.0, 12.3) + Vector3(0, H * 2.0, 0))
	for s in [["МОДА", 6.4, 5.0], ["ОБУВЬ", 24, 5.0], ["СВЯЗЬ", 3, 15.0], ["ПОДАРКИ", 24, 15.0]]:
		hang_sign(s[0], at(s[1], s[2] + (1.1 if s[2] < 9 else -1.1)) - Vector3(0, 0.1, 0))
	# подиум
	rod(at(13.5, 9.5), at(13.5, 9.5) + Vector3(0, 0.35, 0), 2.6, 2.6, pbr("terrazzo2", Color(0.9, 0.9, 0.9), 0.4), 24)
	add_wall(at(13.5, 9.5).x - 1.9, at(13.5, 9.5).z - 1.9, at(13.5, 9.5).x + 1.9, at(13.5, 9.5).z + 1.9, false)
	commit()
	put_labels()
	for q in [[8, 10], [19, 10]]:
		fade(omni(at(q[0], q[1]) + Vector3(0, H * 1.9, 0), Color(1.0, 0.88, 0.7), 9.0, 20.0))
	omni(at(13.5, 9.5) + Vector3(0, 4.0, 0), Color(1.0, 0.85, 0.65), 4.0, 9.0, true)
	var steel = pbr("metal", Color(0.6, 0.62, 0.65), 0.35, 0.8)
	for k in [-0.75, 0.75]:
		var b = BoxMesh.new()
		b.size = Vector3(1.5, 2.8, 0.08)
		lift.append(mesh(b, at(14, 15) + Vector3(k, 1.4, -C * 0.5 + 0.1), steel))
	label3d("ЛИФТ", at(14, 15) + Vector3(0, 3.3, -C * 0.5 + 0.02), PI, 0.4, Color(0.4, 1.0, 0.6), "ui").shaded = false
	start_pos = at(13.5, 13.5)
	start_yaw = 0.0
	build_astar()
	_dolls()


var lift_wall: Rect2

func _dolls() -> void:
	lift_wall = add_wall(at(14, 15).x - 1.5, at(14, 15).z - C * 0.5, at(14, 15).x + 1.5, at(14, 15).z - C * 0.5 + 0.2)
	centre = Mannequin.new()
	add_child(centre)
	centre.init(self, main, at(13.5, 9.5) + Vector3(0, 0.35, 0), PI, "hero", true)
	centre.play("Idle", 0.0)
	centre.anim.speed_scale = 0.0
	# спящие фигуры в витринах и проходах
	var spots_ = [[2, 2, 0.0], [5, 3, 1.0], [3.4, 1.4, 2.0], [9, 2, 0.3], [11, 3.4, 3.0], [17, 2, 0.5], [19, 3.3, 2.5], [23.5, 1.6, 1.0], [25.6, 3.4, 4.0],
		[2, 17, 0.0], [4, 19, 1.0], [8, 18, 2.0], [11, 17, 0.2], [17, 18, 1.2], [20, 19, 3.2], [23.4, 19.4, 0.8], [25.5, 17.2, 2.2], [8, 7.4, 0.0], [19, 12.6, 3.0], [3, 10, 1.5], [24, 10, 4.5]]
	for s in spots_:
		var m = Mannequin.new()
		add_child(m)
		m.init(self, main, at(s[0], s[1]), s[2], ["hunter", "hero", "lera"][randi() % 3] if randf() < 0.75 else "hunter")
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = 36.0      # дальние фигуры в темноте не видны
		dolls.append(m)


func begin(_retry: bool) -> void:
	main.bars = false
	main.player.walk_speed = 3.1
	Snd.ambience("amb_belly", -12.0)
	Snd.music("lera", 3.0)
	main.play_mode()
	main.hud.fade_to(0.0, 1.6)
	if main.checkpoint == 0:
		main.line("a_rio", "Потерялся молодой человек. Он ждёт себя у центрального входа.")
		main.goal("Подойди к манекену в центре")
		objective = at(13.5, 9.5) + Vector3(0, 1.6, 0)
		bot_goal = at(13.5, 11.4)
		add_spot("look", at(13.5, 11.2), 2.6, "Заглянуть в лицо", _first, "hold", {"need": 1.5, "y": 1.7})
	else:
		# в точке сохранения зашито, какие вещи уже найдены
		for i in PARTS.size():
			if (main.checkpoint - 1) & (1 << i):
				_have[i] = true
		_hunt()


func _first() -> void:
	var g = main.gen
	remove_spot("look")
	objective = null
	main.cutscene()
	main.player.cam_free = true
	main.cam_move(at(13.5, 9.5) + Vector3(0, 1.75, 1.3), at(13.5, 9.5) + Vector3(0, 1.75, 0), 1.6)
	await main.wait(2.0)
	if g != main.gen: return
	main.thought("Пластик. Но ресницы настоящие.")
	await main.wait(2.0)
	if g != main.gen: return
	power(false)
	blackout = true
	Snd.sfx("metal_heavy", 2.0, 0.6)
	Hap.heavy()
	for m in dolls:
		m.face(at(13.5, 11.2))
		m.pose()
	dolls[17].position = at(13.5, 12.6)
	dolls[18].position = at(12.4, 12.4)
	await main.wait(1.3)
	if g != main.gen: return
	power(true)
	blackout = false
	Snd.sfx("sting_high", 2.0)
	Hap.scare()
	await main.cam_move(at(13.5, 9.5) + Vector3(0, 1.7, 1.5), at(13.5, 12.6) + Vector3(0, 1.5, 0), 0.5)
	if g != main.gen: return
	await main.say("h_mann", "Они стояли не так.", 0.5)
	if g != main.gen: return
	main.resume_player(at(13.5, 11.4), at(13.5, 14))
	_hunt()


func _remember() -> void:
	var mask = 0
	for i in _have:
		mask |= 1 << i
	main.save_point(1 + mask)


func _hunt() -> void:
	_remember()
	step = 1
	Snd.music("tension", 2.0)
	main.line("h_noturn", "Главное, не моргать.")
	main.hud.hint("Они идут, когда ты не смотришь. Держи их в кадре.", 7.0)
	for i in PARTS.size():
		if _have.has(i):
			continue
		var d = PARTS[i]
		var p = mark(d[0])
		var h = Mannequin.new()
		add_child(h)
		h.init(self, main, p, 0.0)
		fade(omni(p + Vector3(0, 3.0, 0.6), Color(1.0, 0.75, 0.5), 2.0, 5.0))
		add_spot("part%d" % i, p + Vector3(0, 0, 0.9), 2.0, d[1], _part.bind(i), d[2], {"need": d[4], "dir": Vector2(0, -1), "y": 1.2})
	_wake(2 + _have.size())
	_list()


func fade(l: Light3D) -> void:
	l.distance_fade_enabled = true
	l.distance_fade_begin = 30.0


func _wake(n: int) -> void:
	var idle = dolls.filter(func(m): return not m.active)
	idle.sort_custom(func(a, b): return a.position.distance_to(main.player.position) < b.position.distance_to(main.player.position))
	for i in mini(n, idle.size()):
		idle[i].active = true


var _have := {}

func _list() -> void:
	var left = []
	bot_goal = null
	for i in PARTS.size():
		if _have.has(i):
			continue
		left.append(PARTS[i][3])
		if bot_goal == null:
			bot_goal = mark(PARTS[i][0]) + Vector3(0, 0, 1.0)
	if left.is_empty():
		main.hud.counter = ""
		main.goal("Одень его. Он ждёт в центре")
		objective = at(13.5, 9.5) + Vector3(0, 1.6, 0)
		bot_goal = at(13.5, 11.4)
		add_spot("dress", at(13.5, 11.2), 2.6, "Надеть на него толстовку", _dress, "pull", {"dir": Vector2(0, -1), "need": 2.0, "y": 1.5})
	else:
		main.goal("Найди свои вещи на манекенах")
		main.hud.counter = ", ".join(left)


func _part(i: int) -> void:
	remove_spot("part%d" % i)
	_have[i] = true
	_remember()
	Snd.sfx("pickup", 0.0, 0.8)
	var n = _have.size()
	_wake(2)
	if n == 1:
		main.line("h_clothes", "Это моя толстовка. Та самая." if i == 0 else "Это моё. Та самая вещь.")
	elif n == 2:
		main.line("l_mann", "Тебе так идёт быть человеком.")
	elif n == 3:
		main.hud.phone("Лера", "Ты стоял в этой витрине две недели. Дети махали тебе рукой.")
	_blink()
	_list()


## Свет гаснет на миг: все делают шаг.
func _blink() -> void:
	var g = main.gen
	power(false)
	main.player.torch.visible = false
	blackout = true
	Snd.sfx("click", 4.0, 0.5)
	Hap.tap()
	await main.wait(0.55)
	if g != main.gen: return
	power(true)
	if not main.player.torch_dead:
		main.player.torch.visible = main.player.flash_on
	blackout = false


func caught(m) -> void:
	var g = main.gen
	main.cutscene()
	await main.jumpscare("hero", 0.7)
	if g != main.gen: return
	main.player.damage(24.0, m.position)
	if main.state == "dead":
		return
	main.play_mode()
	# откатываем остальных, чтобы дать вздохнуть
	for o in dolls:
		if o.active and o.position.distance_to(main.player.position) < 7.0:
			o.position = at(13.5 + randf_range(-9, 9), 7.0 if main.player.position.z > at(0, 10).z else 13.5)
	m.active = true
	m.position = at(3 if main.player.position.x > at(13, 0).x else 24, 10)


func _dress() -> void:
	var g = main.gen
	remove_spot("dress")
	objective = null
	for m in dolls:
		m.active = false
	main.cutscene()
	main.player.cam_free = true
	power(false)
	Snd.music("", 1.0)
	centre.queue_free()
	var me = actor("hero", at(13.5, 9.5) + Vector3(0, 0.35, 0), {})
	me.face(at(13.5, 11.2))
	me.play("Idle", 0.0, 0.0)
	await main.cam_move(at(13.5, 9.5) + Vector3(0, 1.8, 1.25), at(13.5, 9.5) + Vector3(0, 1.8, 0), 1.8)
	if g != main.gen: return
	await main.wait(1.2)
	if g != main.gen: return
	me.play("Idle", 0.4, 1.0)
	me.red_eyes(true)
	Snd.sfx("sting_low", 4.0)
	Hap.heavy()
	me.talk(4.0)
	await main.say("m_mann", "Ты там. А я здесь. Угадай, кто из нас настоящий.", 0.6)
	if g != main.gen: return
	main.tape(5, "Запись пятая. Один из нас вышел отсюда. А второй остался стоять в витрине.")
	await main.wait(6.6)
	if g != main.gen: return
	me.mood("ALL_Angry", 1.0)
	me.mood("HA_Fung1", 1.0)
	Snd.sfx("m_scream", 8.0)
	Hap.scare()
	main.player.shake(1.0)
	await main.wait(0.6)
	if g != main.gen: return
	me.queue_free()
	power(true)
	main.resume_player(at(13.5, 11.6), at(13.5, 14))
	_escape()


func _escape() -> void:
	step = 2
	Snd.music("chase", 0.5)
	main.goal("В ЛИФТ! ОНИ ВСЕ ПРОСНУЛИСЬ")
	drop_wall(lift_wall)
	var t = create_tween().set_parallel()
	t.tween_property(lift[0], "position:x", lift[0].position.x - 1.3, 0.8)
	t.tween_property(lift[1], "position:x", lift[1].position.x + 1.3, 0.8)
	for m in dolls:
		m.active = true
		m.speed = 3.0
	objective = at(14, 15) + Vector3(0, 1.4, 0)
	bot_goal = at(14, 15.6)
	add_trigger("lift", Rect2(at(13.5, 0).x, at(0, 14.9).z, 3.0, 6.0), _lift)


func _lift() -> void:
	var g = main.gen
	main.cutscene()
	objective = null
	for m in dolls:
		m.active = false
	for i in 4:
		dolls[i].position = at(14, 13) + Vector3(-1.8 + i * 1.2, 0, 0.2 * i)
		dolls[i].face(at(14, 16))
		dolls[i].pose()
	main.player.cam_free = true
	main.cam_move(at(14, 16) + Vector3(0, 1.6, 0.6), at(14, 13) + Vector3(0, 1.4, 0), 0.4)
	var x0 = lift[0].position.x
	var x1 = lift[1].position.x
	var ok = await main.gesture("hold", "ЗАКРОЙ ДВЕРИ", "жми кнопку", 7.0, 3.2, {"step": func(k):
		lift[0].position.x = x0 + 1.3 * k
		lift[1].position.x = x1 - 1.3 * k
		dolls[1].position.z = at(0, 13).z + k * 2.6
		dolls[2].position.z = at(0, 13).z + k * 3.2})
	if g != main.gen: return
	if not ok:
		await main.jumpscare("hunter", 0.7)
		if g != main.gen: return
		main.player.damage(200.0, at(14, 13))
		return
	Snd.sfx("slam", 6.0)
	Hap.heavy()
	await main.wait(1.0)
	if g != main.gen: return
	main.hud.phone("Лера", "В «Акварели» ты рисовал меня. Посвети на картины иначе.", 6.0)
	await main.wait(4.2)
	if g == main.gen:
		main.next_chapter()


func update(delta: float) -> void:
	if not main.playing() or step != 1:
		return
	_dark_t -= delta
	if _dark_t <= 0.0:
		_dark_t = randf_range(13.0, 24.0)
		_blink()
	for m in dolls:
		Snd.danger = maxf(Snd.danger, m.awareness())
