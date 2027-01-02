extends "res://src/mall.gd"
## Глава 4. «Голод»: гипермаркет ночью. Слепой охотится на звук.

const Listener = preload("res://src/listener.gd")

var beast
var fuses := 0
var step := 0
var shutter: Node3D
var shutter_wall: Rect2
var guard_wall: Rect2
var guard_door: Node3D
var monitors: Array = []
const DEPTS = {"B": "ХЛЕБ", "T": "ИГРУШКИ", "F": "ЗАМОРОЗКА"}
var fuse_nodes := {}


func build() -> void:
	step_sound = "step_tile"
	C = 2.8
	H = 7.0
	MAP = [
		"##################################",
		"#......#.....................#...#",
		"#.R....#.S..S..S..S..S..S....#.K.#",
		"#......#.S..S.BS..S..S..S....#...#",
		"#......#.S..S..S..S..S..S....##.##",
		"####.###.S..S..S..S.TS..S........#",
		"#........S..S..S..S..S..S...f....#",
		"#........S..S..S..S..S..S...f....#",
		"#...S.......................f....#",
		"#...S............x..........f....#",
		"#...S....S..S..S..S..S..S...f....#",
		"#...S..x.S..S..S..S..S..S...f....#",
		"#...S....S..S..S..S..S..S........#",
		"#...S....S..S..S..S..S..S...x....#",
		"#........S..S..S..S..S..S..F.....#",
		"#........S..S..S..S..S...........#",
		"#......x.........x...............#",
		"#.........................#####.##",
		"#.........................#...#..#",
		"#...P....................E#.O.M..#",
		"#.........................#...#..#",
		"##################################",
	]
	tex.floor = "porc"
	tex.floor_uv = 1.2
	tex.floor_tint = Color(0.48, 0.49, 0.5)
	tex.wall = "paintw"
	tex.wall_tint = Color(0.5, 0.52, 0.53)
	tex.ceil = "corr"
	tex.ceil_tint = Color(0.3, 0.31, 0.33)
	lamp_dead = 0.4
	lamp_y = 5.3
	lamp_size = Vector3(0.16, 0.08, 2.7)
	lamp_every = 2
	build_mall(0.022, 1.0)
	trusses(5.6, 5.6)
	for d in DEPTS:
		hang_sign(DEPTS[d], mark(d))
	hang_sign("МЯСО", at(31, 16))
	hang_sign("КАССЫ", at(12, 18.4))
	hang_sign("ОХРАНА", at(28, 16.2), 0.0, Color(1.0, 0.8, 0.4))
	# кассы в ряд, штора выхода
	var steel = pbr("corr", Color(0.5, 0.52, 0.55), 0.6, 0.5)
	for i in 7:
		_checkout(at(3.0 + i * 3.0, 17.6), i + 1)
	# красный пояс с плакатами над кассами и хлебная стена
	for i in 8:
		box(at(2.5 + i * 2.9, 16.9) + Vector3(0, 4.3, 0), Vector3(2.4, 1.5, 0.05), color_mat([Color(0.55, 0.02, 0.03), Color(0.75, 0.7, 0.6), Color(0.1, 0.3, 0.12)][i % 3], 0.6))
	for i in 7:
		box(at(9.0 + i * 2.6, 1) + Vector3(0, 1.0, -0.9), Vector3(5.0, 2.0, 0.7), pbr("pwood", Color(0.75, 0.55, 0.38)), true)
	# поддоны с товаром на центральном проходе
	for q in [[11, 9], [14, 8], [20, 9], [23, 8]]:
		var o = at(q[0], q[1])
		box(o + Vector3(0, 0.07, 0), Vector3(1.2, 0.14, 1.0), pbr("pwood", Color(0.7, 0.55, 0.4)), true)
		for y in 3:
			box(o + Vector3(rng.randf_range(-0.04, 0.04), 0.34 + y * 0.4, 0), Vector3(1.1 - y * 0.12, 0.38, 0.9), pbr("cardboard", GOODS[(y + q[0]) % GOODS.size()] * 1.7, 0.8), false, 1.0, rng.randf_range(-0.06, 0.06))
	for q in [[5.6, 19.8], [5.9, 19.8], [6.2, 19.8], [8.6, 15.9], [16.2, 9.2]]:
		_cart(at(q[0], q[1]), 0.0 if q[1] > 19 else 1.1)
	# щитовая, охрана
	box(at(2, 1) + Vector3(0, 1.2, -C * 0.5 + 0.2), Vector3(1.8, 2.0, 0.3), pbr("metal", Color(0.5, 0.55, 0.5), 0.5, 0.5))
	box(at(28, 20) + Vector3(0, 0.75, 0.9), Vector3(4.6, 0.1, 0.9), pbr("wood", Color(0.5, 0.4, 0.3)), true)
	commit()
	shutter = Node3D.new()
	shutter.position = at(25, 19) + Vector3(C * 0.5 - 0.1, 0, 0)
	add_child(shutter)
	var sm = BoxMesh.new()
	sm.size = Vector3(0.1, 3.4, 3.0)
	mesh(sm, Vector3(0, 1.7, 0), steel, shutter)
	label3d("ВЫХОД", at(25, 19) + Vector3(C * 0.5 - 0.2, 3.9, 0), -PI / 2, 0.45, Color(0.3, 1.0, 0.5), "ui").shaded = false
	guard_door = Node3D.new()
	guard_door.position = at(30, 19) + Vector3(0, 0, -1.3)
	add_child(guard_door)
	var gm = BoxMesh.new()
	gm.size = Vector3(0.12, 2.6, 2.7)
	mesh(gm, Vector3(0, 1.3, 1.3), pbr("plates", Color(0.35, 0.4, 0.5), 0.6, 0.5), guard_door)
	guard_wall = add_wall(at(30, 19).x - 0.3, at(30, 19).z - C * 0.5, at(30, 19).x + 0.3, at(30, 19).z + C * 0.5)
	for i in 4:
		var q = QuadMesh.new()
		q.size = Vector2(0.9, 0.6)
		var mi = mesh(q, at(28, 20) + Vector3(-1.6 + i * 1.07, 1.35, 1.1), load_static())
		mi.rotation.y = PI
		monitors.append(mi)
	omni(at(28, 19) + Vector3(0, 1.8, 0.6), Color(0.5, 0.7, 1.0), 1.0, 5.0, false, true)
	put_labels()
	_meat()
	_glass()
	start_pos = mark("P")
	start_yaw = 0.0
	build_astar()


## Касса: лента, стойка, номер на столбике.
func _checkout(p: Vector3, number: int) -> void:
	var grey = color_mat(Color(0.5, 0.52, 0.55), 0.4, 0.3)
	box(p + Vector3(0, 0.42, 0), Vector3(0.75, 0.84, 3.2), grey, true)
	box(p + Vector3(0, 0.86, -0.5), Vector3(0.55, 0.03, 2.0), color_mat(Color(0.03, 0.03, 0.035), 0.7))
	box(p + Vector3(0, 0.3, 0), Vector3(0.78, 0.16, 3.22), color_mat(Color(0.5, 0.02, 0.03), 0.4))
	box(p + Vector3(0.1, 1.15, 0.75), Vector3(0.4, 0.34, 0.06), color_mat(Color(0.05, 0.05, 0.06), 0.2, 0.4))
	box(p + Vector3(0.55, 0.9, 1.0), Vector3(0.45, 1.8, 0.05), color_mat(Color(0.3, 0.32, 0.34), 0.4))
	rod(p + Vector3(-0.3, 0.8, 1.4), p + Vector3(-0.3, 2.5, 1.4), 0.025, 0.025, grey, 6)
	box(p + Vector3(-0.3, 2.65, 1.4), Vector3(0.36, 0.36, 0.14), glow_mat(Color(0.9, 0.1, 0.08), 0.7) if number % 3 else color_mat(Color(0.2, 0.2, 0.2)))
	_labels.append([str(number), p + Vector3(-0.3, 2.65, 1.48), 0.0, false])


## Тележка.
func _cart(p: Vector3, yaw: float) -> void:
	var b = Basis(Vector3.UP, yaw)
	var wire = color_mat(Color(0.55, 0.57, 0.6), 0.3, 0.9)
	for s in [-0.25, 0.25]:
		rod(p + b * Vector3(s, 0.12, -0.4), p + b * Vector3(s, 0.12, 0.4), 0.014, 0.014, wire, 5)
		rod(p + b * Vector3(s, 0.12, 0.4), p + b * Vector3(s, 1.0, 0.5), 0.014, 0.014, wire, 5)
		for k in 5:
			rod(p + b * Vector3(s, 0.45 + k * 0.11, -0.45 - k * 0.02), p + b * Vector3(s, 0.45 + k * 0.11, 0.42 + k * 0.015), 0.006, 0.006, wire, 4)
		for z in [-0.35, 0.35]:
			rod(p + b * Vector3(s - 0.02, 0.06, z), p + b * Vector3(s + 0.02, 0.06, z), 0.06, 0.06, color_mat(Color(0.03, 0.03, 0.03)), 8)
	for k in 5:
		rod(p + b * Vector3(-0.25, 0.45 + k * 0.11, -0.45), p + b * Vector3(0.25, 0.45 + k * 0.11, -0.45), 0.006, 0.006, wire, 4)
	for k in 6:
		rod(p + b * Vector3(-0.25 + k * 0.1, 0.45, -0.45), p + b * Vector3(-0.25 + k * 0.1, 0.45, 0.42), 0.006, 0.006, wire, 4)
	rod(p + b * Vector3(-0.28, 1.0, 0.5), p + b * Vector3(0.28, 1.0, 0.5), 0.025, 0.025, color_mat(Color(0.5, 0.02, 0.03)), 6)
	add_wall(p.x - 0.35, p.z - 0.45, p.x + 0.35, p.z + 0.45, false)


func load_static() -> ShaderMaterial:
	var m = ShaderMaterial.new()
	m.shader = load("res://shaders/static.gdshader")
	return m


func _meat() -> void:
	var red = color_mat(Color(0.35, 0.02, 0.03), 0.18, 0.1)
	var fat = color_mat(Color(0.55, 0.35, 0.33), 0.3)
	for i in 3:
		var p = at(31.2, 13.0 + i * 1.5) + Vector3(1.1, 0, 0)
		mesh(_box(Vector3(0.8, 1.0, 3.2)), p + Vector3(0, 0.5, 0), color_mat(Color(0.6, 0.62, 0.65), 0.25, 0.4))
		for k in 7:
			mesh(_box(Vector3(0.45, 0.14, 0.3)), p + Vector3(0, 1.07, -1.3 + k * 0.42), red if k % 3 else fat).rotation.y = randf_range(-0.3, 0.3)
	omni(at(31, 14.5) + Vector3(0.6, 2.4, 0), Color(1.0, 0.25, 0.25), 2.4, 7.0, false, true)


func _box(s: Vector3) -> BoxMesh:
	var b = BoxMesh.new()
	b.size = s
	return b


func _glass() -> void:
	var m = color_mat(Color(0.5, 0.65, 0.7, 0.5), 0.05, 0.3)
	for p in marks.get("x", []):
		for i in 16:
			var s = mesh(_box(Vector3(randf_range(0.05, 0.2), 0.01, randf_range(0.04, 0.14))), p + Vector3(randf_range(-1.2, 1.2), 0.012, randf_range(-1.2, 1.2)), m)
			s.rotation.y = randf() * TAU


func heard(p: Vector3, volume: float) -> void:
	if beast:
		beast.hear(p, volume)


func begin(_retry: bool) -> void:
	main.hud.noise = 0.0
	main.can_throw = true
	main.bars = false
	main.player.stones = 5
	main.player.hunger = 60.0
	main.player.walk_speed = 2.7
	Snd.ambience("amb_hell", -16.0)
	Snd.music("tension", 3.0)
	beast = Listener.new()
	add_child(beast)
	beast.init(self, main, at(16, 11))
	main.play_mode()
	main.hud.fade_to(0.0, 1.6)
	var cp = main.checkpoint
	if cp == 0:
		beast.awake = false
		beast.visible = false
		main.line("h_store", "Камеры. Они должны были меня записать.")
		main.goal("Найди пост охраны")
		add_trigger("close", Rect2(0, at(0, 14).z, 60, 6), _closing)
		bot_goal = at(12, 14)
	elif cp >= 5:
		# смерть в погоне: сразу в комнату охраны, без повтора кода и записи
		drop_wall(guard_wall)
		guard_door.rotation.y = 1.4
		beast.awake = false
		beast.visible = false
		main.player.teleport(at(28, 19.2), -PI / 2)
		_run()
	else:
		_fuse_hunt(mini(cp, 3) if cp < 4 else 3)
		if cp >= 4:
			_powered()
	# бутылки, чтобы отвлекать
	for p in [at(8, 6), at(22, 9), at(26, 12), at(2, 15)]:
		_bottles(p)


func _bottles(p: Vector3) -> void:
	var n = Node3D.new()
	n.position = p
	add_child(n)
	for i in 3:
		var c = CylinderMesh.new()
		c.top_radius = 0.03
		c.bottom_radius = 0.045
		c.height = 0.3
		mesh(c, Vector3(i * 0.12 - 0.12, 0.15, (i % 2) * 0.08), color_mat(Color(0.05, 0.25, 0.1), 0.1, 0.2), n)
	var id = "b%d_%d" % [int(p.x), int(p.z)]
	add_spot(id, p, 1.5, "Взять бутылки", func():
		remove_spot(id)
		n.queue_free()
		main.player.stones += 3
		Snd.sfx("pickup", 0.0, 1.3), "hold", {"need": 0.7, "y": 0.4})


func _closing() -> void:
	var g = main.gen
	main.cutscene()
	Snd.sfx("metal_heavy", 8.0, 0.5)
	Hap.heavy()
	main.player.shake(0.6)
	power(false)
	await main.wait(1.0)
	if g != main.gen: return
	await main.say("a_shop1", "Уважаемые покупатели! Магазин закрывается. Просим вас не бежать.", 0.6)
	if g != main.gen: return
	beast.visible = true
	beast.awake = true
	Snd.sfx3d("m_roar", self, beast.position, 14.0, 80.0, 0.6)
	Hap.scare()
	await main.wait(1.4)
	if g != main.gen: return
	main.line("h_blind", "Оно не видит. Оно слушает.")
	main.hud.hint("Иди тихо: веди стик чуть-чуть. Бутылка отвлечёт его, стекло под ногами выдаст тебя.", 8.0)
	main.play_mode()
	_fuse_hunt(0)


func _fuse_hunt(have: int) -> void:
	power(false)
	beast.awake = true
	beast.visible = true
	fuses = have
	main.save_point(maxi(1, have))
	var i = 0
	for d in DEPTS:
		i += 1
		if i <= have:
			continue
		var p: Vector3 = mark(d) + Vector3.ZERO
		var n = Node3D.new()
		n.position = p + Vector3(0, 0.3, 0)
		add_child(n)
		mesh(_box(Vector3(0.14, 0.3, 0.1)), Vector3.ZERO, glow_mat(Color(1.0, 0.6, 0.15), 1.6), n)
		fuse_nodes[d] = n
		add_spot("f" + d, p, 1.6, "Вытащить предохранитель", _fuse.bind(d), "turn", {"need": 2.0, "y": 0.4})
	_count()


func _count() -> void:
	if fuses >= 3:
		main.hud.counter = ""
		main.goal("Вставь предохранители в щитовой")
		objective = at(2, 1) + Vector3(0, 1.4, -1.0)
		bot_goal = at(2, 1)
		add_spot("board", at(2, 1), 2.4, "Открыть щит", _board, "pull", {"dir": Vector2(-1, 0), "need": 1.4, "y": 1.3})
		return
	var left = []
	for d in DEPTS:
		if fuse_nodes.has(d):
			left.append(DEPTS[d])
			bot_goal = fuse_nodes[d].position
	main.goal("Света нет. Предохранители спрятаны в отделах")
	main.hud.counter = ", ".join(left) + "  (%d из 3)" % fuses


func _fuse(d: String) -> void:
	remove_spot("f" + d)
	fuse_nodes[d].queue_free()
	fuse_nodes.erase(d)
	fuses += 1
	Snd.sfx("metal_heavy", -8.0, 1.6)
	heard(main.player.position, 0.7)
	if fuses == 1:
		main.hud.phone("Лера", "Тише. Он слышит, как у тебя стучит сердце.")
	elif fuses == 2:
		main.line("a_shop2", "Свежее мясо. Только сегодня. Только для вас.")
		heard(main.player.position, 0.3)
	main.save_point(mini(fuses, 3))
	_count()


func _board() -> void:
	var g = main.gen
	remove_spot("board")
	objective = null
	while not await main.levers("ПОДАЙ ПИТАНИЕ", 3, func(): heard(main.player.position, 1.0)):
		if g != main.gen: return
	if g != main.gen: return
	_powered()


func _powered() -> void:
	main.save_point(4)
	power(true)
	Snd.sfx("metal_heavy", 6.0, 0.8)
	Hap.heavy()
	main.goal("Охрана за мясным отделом. Там кодовый замок")
	objective = at(31, 15.5) + Vector3(0, 1.4, 0)
	bot_goal = at(31, 16)
	add_trigger("meat", Rect2(at(29.5, 0).x, at(0, 12).z, 9, 13), _hungry)
	say_note("staff", mark("K"), "СМЕНА ОХРАНЫ", "Код поста опять забыли.\n\nПодсказка для своих: сколько этажей в его доме, сколько дней в ноябре и сколько раз он сюда приходил.\n\nПоследнее знаем: один раз. Но с девушкой.", func(): main.hud.counter = "Этажи · дни ноября · сколько раз приходил")
	add_spot("guard", at(31, 19), 2.0, "Кодовый замок", _guard, "hold", {"need": 0.5, "y": 1.3})


func _hungry() -> void:
	var g = main.gen
	main.cutscene()
	beast.awake = false
	main.hud.fx.hunger = 1.0
	main.hud.fx.wobble = 0.8
	Snd.sfx("amb_belly", 4.0)
	main.player.cam_free = true
	main.cam_move(at(31, 14.5) + Vector3(-0.5, 1.5, 0), at(31, 14.5) + Vector3(1.5, 1.0, 0), 1.2)
	await main.say("l_shop", "Возьми что-нибудь. Я никому не скажу.", 0.3)
	if g != main.gen: return
	var ok = await main.gesture("tap", "НЕ ЕШЬ", "убери руку", 6.0, 22.0)
	if g != main.gen: return
	if ok:
		main.line("h_noeat", "Нет. Я не буду это есть.")
		main.player.humanity = minf(100.0, main.player.humanity + 10.0)
	else:
		Snd.sfx("flesh", 8.0, 0.7)
		main.hud.fx.blood = 1.0
		main.player.humanity = maxf(0.0, main.player.humanity - 25.0)
		main.thought("Вкусно. Господи, как вкусно.")
	await main.wait(2.4)
	if g != main.gen: return
	main.hud.fx.hunger = 0.0
	main.hud.fx.wobble = 0.0
	# отводим тварь подальше, чтобы у замка было время подумать
	beast.position = at(4, 8)
	beast.anger = 0.0
	beast.state = "wander"
	beast._pick()
	beast.awake = true
	main.resume_player(at(31, 15.5), at(31, 18))
	main.goal("Код: этажи, дни ноября, сколько раз")
	objective = at(31, 19) + Vector3(0, 1.3, 0)
	bot_goal = at(31, 19)
	if not main.hud.counter.begins_with("Этажи"):
		main.hud.hint("Код записан у персонала, в дальнем углу", 5.0)


func _guard() -> void:
	var g = main.gen
	if not await main.keypad("ПОСТ ОХРАНЫ", "4301", func(): heard(main.player.position, 0.8)):
		return
	if g != main.gen: return
	remove_spot("guard")
	main.hud.counter = ""
	objective = null
	drop_wall(guard_wall)
	guard_door.rotation.y = 1.4
	Snd.sfx("door", 2.0)
	main.goal("Посмотри запись за 1 ноября")
	bot_goal = at(28, 19)
	add_spot("tape", at(28, 19.4), 2.4, "Отмотать на 1 ноября", _camera, "turn", {"need": 4.0, "y": 1.3})


## Камера наблюдения показывает нас обоих.
func _camera() -> void:
	var g = main.gen
	remove_spot("tape")
	beast.awake = false
	beast.visible = false
	main.cutscene()
	main.player.cam_free = true
	main.player.torch.visible = false
	await main.cam_move(at(28, 19.3) + Vector3(0, 1.5, 0), at(28, 20) + Vector3(0, 1.3, 1.0), 1.0)
	if g != main.gen: return
	main.hud.fx.glitch = 1.0
	Snd.sfx("sting_mid2", 0.0)
	var h = actor("hero", at(8.5, 16), {})
	var l = actor("lera", at(7.9, 16) + Vector3(0, 0, 0.75), {})
	for a in [h, l]:
		a.face(a.position + Vector3(5, 0, 0))
		a.play("Walk", 0.0, 0.8)
	var cam = main.player.cam
	cam.fov = 60.0
	cam.global_transform = Transform3D(Basis.looking_at(at(13, 16) - (at(17, 14.6) + Vector3(0, 3.9, 0))), at(17, 14.6) + Vector3(0, 3.9, 0))
	main.hud.fx.hunger = 0.9
	main.hud.fx.vignette = 2.0
	main.hud.card("КАМЕРА 7 · 01.11 · 02:31", "", 8.0)
	power(true)
	var tw = create_tween().set_parallel()
	tw.tween_property(h, "position:x", at(14.5, 0).x, 9.0)
	tw.tween_property(l, "position:x", at(13.9, 0).x, 9.0)
	await main.wait(3.0)
	if g != main.gen: return
	await main.say("h_cam", "Это я. Месяц назад. И она держит меня за руку.", 0.6)
	if g != main.gen: return
	l.face(cam.global_position)
	l.play("Idle", 0.1)
	l.red_eyes(true)
	l.mood("ALL_Joy", 1.0)
	Snd.sfx("sting_high", 2.0)
	Hap.scare()
	main.hud.fx.glitch = 1.0
	await main.wait(1.2)
	if g != main.gen: return
	h.queue_free()
	l.queue_free()
	cam.fov = 72.0
	main.hud.fx.hunger = 0.0
	main.hud.fx.vignette = 1.0
	main.hud._card_t = 0.0
	main.tape(4, "Запись четвёртая. Я смотрел плёнку сто раз. Посмотри внимательно, кто кого ведёт.")
	main.resume_player(at(28, 19.2), at(31, 19))
	await main.wait(6.0)
	if g != main.gen: return
	_run()


var chase := 0                 # 1 — бежим из охраны, 2 — тварь уже сзади
const ROUTE = [[31.0, 19.0], [31.0, 16.0], [24.5, 16.0], [24.5, 18.6]]
var leg := 0


func _run() -> void:
	main.save_point(5)
	Snd.music("chase", 0.5)
	power(false)
	beast.visible = false
	beast.awake = false
	chase = 1
	leg = 0
	Snd.sfx("m_roar", 8.0, 0.7)
	Snd.sfx("slam", 6.0, 0.6)
	Hap.scare()
	main.goal("К ВЫХОДУ! БЕГИ ПО СТРЕЛКЕ")
	main.hud.hint("Выход по стрелке. Стик до упора. Не останавливайся.", 6.0)
	main.player.health = 100.0
	main.player.stamina = 100.0
	main.player.sprint_speed = 6.4
	main.player.walk_speed = 5.6
	bot_goal = at(24.5, 19)
	objective = at(ROUTE[0][0], ROUTE[0][1]) + Vector3(0, 1.3, 0)
	main.line("h_run", "Бежать. Быстрее!")
	add_spot("exit", at(24.6, 19), 2.6, "Рвануть штору", _exit, "pull", {"dir": Vector2(0, -1), "need": 1.3, "y": 1.2, "step": func(k): shutter.position.y = k * 0.8})


## Стрелка ведёт по проходам, а тварь выходит только за спиной.
func _chase_step() -> void:
	var p = main.player.position
	while leg < ROUTE.size():
		var q = at(ROUTE[leg][0], ROUTE[leg][1])
		if Vector2(q.x - p.x, q.z - p.z).length() > 2.4:
			break
		leg += 1
	# срезал угол — не возвращаем назад
	if leg < 2 and p.x < at(29.5, 0).x and p.z < at(0, 17).z:
		leg = 2
	if leg < 3 and p.x < at(26, 0).x:
		leg = 3
	if leg < ROUTE.size():
		objective = at(ROUTE[leg][0], ROUTE[leg][1]) + Vector3(0, 1.3, 0)
	else:
		objective = at(25, 19) + Vector3(0, 1.3, 0)
	if chase == 1 and leg >= 2:
		chase = 2
		beast.position = at(31, 20)
		beast.state = "hunt"
		beast.visible = true
		beast.awake = true
		beast.mad = true
		Snd.sfx3d("m_roar", self, beast.position, 14.0, 80.0, 0.6)
		Hap.heavy()


func _exit() -> void:
	var g = main.gen
	remove_spot("exit")
	main.cutscene()
	beast.awake = false
	if not await main.gesture("tap", "ПОДНИМАЙ", "ещё!", 9.0, 13.0, {"step": func(k): shutter.position.y = 0.8 + k * 1.6}):
		if g != main.gen: return
		await main.jumpscare("hunter", 0.7)
		if g != main.gen: return
		main.player.damage(200.0, main.player.position + Vector3(1, 0, 0))
		return
	if g != main.gen: return
	Snd.sfx("metal_heavy", 8.0, 0.6)
	main.hud.phone("Лера", "В РИО тебе подбирали одежду. Там ещё стоит твой размер.", 6.0)
	await main.wait(4.0)
	if g == main.gen:
		main.next_chapter()


func update(_delta: float) -> void:
	var p = main.player
	if p == null:
		return
	if chase > 0 and main.playing():
		_chase_step()
	# стекло хрустит
	if p.loud > 0.12:
		for q in marks.get("x", []):
			if p.position.distance_to(q) < 1.5 and randf() < 0.06:
				Snd.sfx("glass_crunch", 2.0)
				Hap.tap()
				p.loud = 1.0
				heard(p.position, 0.9)
	main.hud.noise = p.loud if main.playing() else -1.0
	if beast and beast.awake and main.playing():
		Snd.danger = maxf(Snd.danger, beast.awareness())
