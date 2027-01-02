extends "res://src/mall.gd"
## Глава 6. «Цвет»: белый, синий и красный свет. Картины, которые врут и говорят правду.

const Stalker = preload("res://src/stalker.gd")

var hidden_blue: Array = []    # видно только в синем
var blue_walls: Array = []     # [узел, стена]: в синем исчезают
var stalkers: Array = []
var painted := 0
var easels := []


func build() -> void:
	step_sound = "step_tile"
	C = 3.0
	H = 4.2
	MAP = [
		"##########################",
		"#VVVVVV#....#VVV#....#VVV#",
		"#VVVVVV#.1..#VVV#.k..#VVV#",
		"#VVVVVV#....#VVV#....#VVV#",
		"#VVVVVV##bb##VVV##..##VVV#",
		"#............b...........#",
		"#............b...........#",
		"#..VVVV..VVVVVVVV..VVVV..#",
		"#..V##V..V######V..V##V..#",
		"#..VVVV..VVVVVVVV..VVVV..#",
		"#........................#",
		"#.......................P#",
		"#..VVVV..VVVVVVVV..VVVV..#",
		"#..V##V..V######V..V##V..#",
		"#..VVVV..VVVVVVVV..VVVV..#",
		"#......b.................#",
		"#......b.................#",
		"###bb###VVVV#b#VVVV##bb###",
		"#......#VVVV#.#VVVV#.....#",
		"#..2...#VVVV#E#VVVV#..3..#",
		"#......#VVVV###VVVV#.....#",
		"##########################",
	]
	tex.floor = "porc"
	tex.floor_tint = Color(0.55, 0.55, 0.55)
	tex.floor_uv = 1.2
	tex.wall = "paintw"
	tex.ceil = "oceil"
	tex.wall_tint = Color(0.6, 0.6, 0.6)
	tex.ceil_tint = Color(0.5, 0.5, 0.5)
	lamp_dead = 0.62
	build_mall(0.03, 0.95)
	_gallery()
	env.adjustment_saturation = 0.0
	commit()
	put_labels()
	label3d("КИНО", at(13, 6) + Vector3(C * 0.5 + 1.0, 3.5, C * 0.5 - 0.1), PI, 0.9, Color(0.8, 0.35, 1.0), "ui").shaded = false
	for r in MAP.size():
		for c in MAP[r].length():
			if MAP[r][c] == "b":
				_blue_wall(at(c, r))
	_hints()
	for i in 3:
		_easel(i)
	start_pos = mark("P")
	start_yaw = PI / 2
	build_astar()


## Галерея: скамейки, кадки, островки посреди прохода, световой фонарь.
func _gallery() -> void:
	var wood = pbr("pwood", Color(1.0, 0.75, 0.55))
	var pot = color_mat(Color(0.7, 0.7, 0.68), 0.4)
	var leaf = color_mat(Color(0.05, 0.16, 0.06), 0.8)
	for q in [[4, 10.5], [20, 10.5], [5, 5.5], [20, 15.5]]:
		var o = at(q[0], q[1])
		box(o + Vector3(0, 0.44, 0), Vector3(1.9, 0.07, 0.5), wood, true)
		for s in [-0.75, 0.75]:
			box(o + Vector3(s, 0.21, 0), Vector3(0.06, 0.42, 0.42), color_mat(Color(0.2, 0.2, 0.22), 0.4, 0.6))
		for s in [-1.4, 1.4]:
			box(o + Vector3(s, 0.3, 0), Vector3(0.55, 0.6, 0.55), pot, true)
			for k in 9:
				var g = k * 2.4
				rod(o + Vector3(s, 0.55, 0), o + Vector3(s + cos(g) * 0.45, 1.1 + 0.07 * k, sin(g) * 0.45), 0.05, 0.005, leaf, 4)
	# торговые островки
	for q in [[9, 10.5], [16, 10.5], [10, 15.5]]:
		var o = at(q[0], q[1])
		box(o + Vector3(0, 0.5, 0), Vector3(2.0, 1.0, 1.0), color_mat(Color(0.16, 0.15, 0.18), 0.3, 0.3), true)
		box(o + Vector3(0, 1.3, 0), Vector3(1.9, 0.6, 0.9), color_mat(Color(0.6, 0.72, 0.8, 0.2), 0.03, 0.6))
		box(o + Vector3(0, 1.02, 0), Vector3(1.9, 0.03, 0.9), glow_mat(Color(1.0, 0.92, 0.8), 0.7))
		for k in 10:
			box(o + Vector3(-0.8 + k * 0.17, 1.09, rng.randf_range(-0.3, 0.3)), Vector3(0.09, 0.1, 0.09), color_mat(GOODS[k % GOODS.size()] * 1.6, 0.3, 0.3))
	# стеклянный фонарь в потолке над средней галереей
	var white = color_mat(Color(0.8, 0.8, 0.82), 0.4, 0.3)
	for k in 22:
		box(at(2 + k, 10.5) + Vector3(0, H - 0.03, 0), Vector3(C - 0.25, 0.05, C * 1.1), color_mat(Color(0.05, 0.07, 0.12), 0.08, 0.5, Color(0.12, 0.16, 0.28), 0.7))
		box(at(2 + k, 10.5) + Vector3(C * 0.5, H - 0.1, 0), Vector3(0.12, 0.2, C * 1.15), white)


## Глухая перегородка «РЕМОНТ»: под синим светом её нет.
func _blue_wall(p: Vector3) -> void:
	var b = BoxMesh.new()
	b.size = Vector3(C, H, C)
	var mi = mesh(b, p + Vector3(0, H * 0.5, 0), pbr("plaster3", Color(0.8, 0.8, 0.8)))
	for k in 4:
		var l = Label3D.new()
		l.text = "РЕМОНТ"
		l.font = load("res://assets/fonts/ui.ttf")
		l.font_size = 96
		l.pixel_size = 0.005
		l.modulate = Color(0.25, 0.25, 0.25)
		l.double_sided = false
		l.rotation.y = k * PI / 2
		l.position = Basis(Vector3.UP, k * PI / 2) * Vector3(0, -0.2, C * 0.5 + 0.02)
		mi.add_child(l)
	blue_walls.append([mi, add_wall(p.x - C * 0.5, p.z - C * 0.5, p.x + C * 0.5, p.z + C * 0.5)])


func _blue_label(text: String, p: Vector3, yaw: float, size := 0.45) -> void:
	var l = label3d(text, p, yaw, size, Color(0.45, 0.7, 1.0))
	l.shaded = false
	l.visible = false
	hidden_blue.append(l)


func _hints() -> void:
	# стрелки к картинам и к проходам сквозь стены
	_blue_label("СТЕНЫ ЗДЕСЬ НЕТ", at(12, 5) + Vector3(C * 0.5 - 0.05, 2.0, 0), -PI / 2, 0.3)
	for a in [[7, 5, 0.0, "1 →"], [12, 5, 0.0, "← 1"], [2, 16, PI, "← 2"], [6, 16, PI, "2 →"], [20, 16, PI, "← 3"], [23, 16, PI, "3 →"], [24, 10, -PI / 2, "НЕ СВЕТИ БЕЛЫМ"], [1, 10, PI / 2, "ОНА ЗДЕСЬ БЫЛА"], [12, 16, PI, "← ВЫХОД"], [13, 11, PI, "ОНИ СЛЕПНУТ ОТ КРАСНОГО"]]:
		var n = Vector3(sin(a[2]), 0, cos(a[2]))
		_blue_label(a[3], at(a[0], a[1]) - n * (C * 0.5 - 0.05) + Vector3(0, 1.9, 0), a[2], 0.34)


const PAINTINGS := [
	["1", Color(0.95, 0.75, 0.2), 0.35], ["2", Color(0.25, 0.5, 1.0), 0.7], ["3", Color(1.0, 0.12, 0.1), 1.0],
]

func _easel(i: int) -> void:
	var p = mark(PAINTINGS[i][0])
	var n = Node3D.new()
	n.position = p
	add_child(n)
	var wood = pbr("wood", Color(0.5, 0.38, 0.28))
	for k in [[-0.5, 0.15], [0.5, 0.15], [0.0, -0.45]]:
		var c = CylinderMesh.new()
		c.top_radius = 0.025
		c.bottom_radius = 0.03
		c.height = 2.0
		mesh(c, Vector3(k[0] * 0.8, 1.0, k[1]), wood, n)
	var b = BoxMesh.new()
	b.size = Vector3(1.3, 1.0, 0.05)
	mesh(b, Vector3(0, 1.45, 0.2), color_mat(Color(0.1, 0.08, 0.06), 0.6), n)
	# сама картина — живая сцена из наших моделей в рамке
	var q = QuadMesh.new()
	q.size = Vector2(1.16, 0.86)
	var canvas = StandardMaterial3D.new()
	canvas.albedo_color = Color(0.35, 0.35, 0.36)
	canvas.roughness = 0.95
	var face = mesh(q, Vector3(0, 1.45, 0.231), canvas, n)
	easels.append([n, canvas, face])
	var l = omni(p + Vector3(0, 2.9, 1.0), Color(1, 1, 1), 1.5, 4.5)
	l.distance_fade_enabled = true
	l.distance_fade_begin = 25.0
	add_spot("art%d" % i, p + Vector3(0, 0, 0.9), 2.0, "Стереть серую краску", _paint.bind(i), "rub", {"need": 4200.0, "y": 1.45, "keep": true, "step": func(k): canvas.albedo_color = Color(0.35, 0.35, 0.36).lerp(Color(0.95, 0.95, 0.95), k)})


## Снимок сцены для картины: модели рисуются в отдельном окошке.
func _portrait(i: int) -> Texture2D:
	var vp = SubViewport.new()
	vp.size = Vector2i(512, 380)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_2X
	add_child(vp)
	var we = WorldEnvironment.new()
	var e = Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = [Color(0.85, 0.62, 0.3), Color(0.12, 0.2, 0.42), Color(0.35, 0.02, 0.03)][i]
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 0.75
	we.environment = e
	vp.add_child(we)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 150, 0)
	sun.light_energy = 0.8
	vp.add_child(sun)
	var h = Actor.new()
	var l = Actor.new()
	vp.add_child(h)
	vp.add_child(l)
	h.setup("hero", {"shade": 0.5, "red_eyes": i == 2})
	l.setup("lera", {"shade": 0.6})
	var cam = Camera3D.new()
	cam.fov = 32.0
	vp.add_child(cam)
	if i == 0:
		h.position = Vector3(-0.28, 0, 0)
		l.position = Vector3(0.28, 0, 0.05)
		h.rotation.y = PI - 0.25
		l.rotation.y = PI + 0.25
		h.mood("ALL_Joy", 0.8)
		l.mood("ALL_Joy", 1.0)
		cam.look_at_from_position(Vector3(0, 1.45, 1.9), Vector3(0, 1.38, 0))
	elif i == 1:
		h.position = Vector3(-0.5, 0, 0)
		l.position = Vector3(0.45, 0, 0)
		h.rotation.y = -PI / 2
		l.rotation.y = PI + 0.5
		l.play("Sitting_Idle", 0.0)
		h.play("Interact", 0.0)
		cam.look_at_from_position(Vector3(0, 1.3, 2.9), Vector3(0, 1.0, 0))
	else:
		l.position = Vector3(0.1, 0, 0.1)
		h.position = Vector3(-0.22, 0.0, -0.06)
		l.rotation.y = PI + 0.5
		h.rotation.y = PI + 1.1
		l.mood("ALL_Surprised", 1.0)
		l.mood("ALL_Sorrow", 0.6)
		h.mood("HA_Fung1", 1.0)
		h.mood("MTH_A", 0.8)
		h.mood("ALL_Angry", 0.7)
		cam.look_at_from_position(Vector3(0, 1.45, 1.5), Vector3(0, 1.36, 0))
	for a in [h, l]:
		a.snap_mood()
	cam.current = true
	get_tree().create_timer(1.2).timeout.connect(func(): if is_instance_valid(vp): vp.render_target_update_mode = SubViewport.UPDATE_DISABLED)
	return vp.get_texture()


func begin(_retry: bool) -> void:
	main.filters = true
	main.player.walk_speed = 3.0
	Snd.ambience("amb_hell", -18.0)
	Snd.music("lera", 3.0)
	main.play_mode()
	main.hud.fade_to(0.0, 1.6)
	painted = mini(main.checkpoint, 3)
	for i in painted:
		_finish_paint(i)
	if painted == 0:
		main.line("h_gray", "Здесь всё серое. Кто-то забрал цвет.")
		main.hud.hint("Кнопка справа меняет свет фонаря. Синий показывает скрытое, красный отгоняет тех, кто прячется.", 9.0)
	else:
		main.player.teleport(mark(PAINTINGS[painted - 1][0]) + Vector3(0, 0, 1.2), 0.0)
	for p in [at(12, 5), at(1, 9)]:
		_stalker(p)
	for i in painted:
		_stalker(at(18, 11 + i))
	_goal()


func _stalker(p: Vector3) -> void:
	var s = Stalker.new()
	add_child(s)
	s.init(self, main, p)
	stalkers.append(s)
	ghouls.append(s)


func _goal() -> void:
	if painted >= 3:
		main.goal("Выход за последней серой стеной")
		bot_goal = mark("E")
		objective = null
		add_spot("exit", mark("E"), 1.8, "Открыть дверь", _leave, "pull", {"dir": Vector2(-1, 0), "need": 1.6})
		return
	main.goal("Найди картины: %d из 3" % painted)
	for i in 3:
		if not easels[i].has("done"):
			bot_goal = mark(PAINTINGS[i][0]) + Vector3(0, 0, 1.0)
			break


func on_filter(f: int) -> void:
	env.adjustment_saturation = maxf([0.0, 0.35, 0.7, 1.05][painted], 0.75 if f > 0 else 0.0)
	for l in hidden_blue:
		l.visible = f == 1
	var p = main.player.position
	for w in blue_walls:
		var inside = w[1].grow(0.34).has_point(Vector2(p.x, p.z))
		if f == 1:
			w[0].visible = false
			if walls.has(w[1]):
				drop_wall(w[1])
		elif not inside:
			_shut(w)
	if f == 1 and not _told:
		_told = true
		main.line("h_filter", "Синий свет. Под ним что-то написано.")


var _told := false

func _shut(w: Array) -> void:
	w[0].visible = true
	if not walls.has(w[1]):
		var r: Rect2 = w[1]
		w[1] = add_wall(r.position.x, r.position.y, r.end.x, r.end.y)
		_mark(w[1], true)


func _finish_paint(i: int) -> void:
	remove_spot("art%d" % i)
	easels[i].append("done")
	easels[i][1].albedo_texture = _portrait(i)
	easels[i][1].albedo_color = Color(0.6, 0.6, 0.6)
	easels[i][1].emission_enabled = true
	easels[i][1].emission_texture = easels[i][1].albedo_texture
	easels[i][1].emission_energy_multiplier = 0.25
	env.adjustment_saturation = maxf(env.adjustment_saturation, PAINTINGS[i][2])


func _paint(i: int) -> void:
	var g = main.gen
	painted += 1
	main.save_point(painted)
	main.cutscene()
	_finish_paint(i)
	env.adjustment_saturation = [0.35, 0.7, 1.05][painted - 1]
	Snd.sfx("sting_mid2", -2.0)
	main.player.cam_free = true
	var p = mark(PAINTINGS[i][0])
	main.cam_move(p + Vector3(0, 1.5, 1.35), p + Vector3(0, 1.45, 0.2), 1.2)
	await main.wait(1.8)
	if g != main.gen: return
	if i == 0:
		await main.say("h_paint1", "Мы улыбаемся. Мы были знакомы.", 0.6)
	elif i == 1:
		await main.say("h_paint2", "Тот же двор. Та же скамейка. Первое ноября.", 0.6)
	else:
		main.hud.fx.glitch = 0.8
		Hap.scare()
		await main.say("h_paint3", "Нет. Здесь всё наоборот. Это я её...", 0.8)
	if g != main.gen: return
	if painted == 2:
		await main.say("l_paint", "Ты сам это нарисовал. Чтобы не забыть.", 0.4)
	elif painted == 3:
		main.tape(6, "Запись шестая. Она тебя не кусала.")
		await main.wait(4.2)
	if g != main.gen: return
	main.resume_player(p + Vector3(0, 0, 1.3), p + Vector3(0, 0, 4))
	_stalker(at(18, 11))
	if painted == 3:
		_stalker(at(8, 16))
		Snd.music("fight", 1.0)
	_goal()


func _leave() -> void:
	var g = main.gen
	remove_spot("exit")
	main.cutscene()
	Snd.sfx("door", 2.0)
	main.hud.phone("Неизвестный номер", "Север. «Карусель». Её закрыли. Ты там ходишь по кругу.", 6.0)
	await main.wait(4.2)
	if g == main.gen:
		main.next_chapter()


func update(_delta: float) -> void:
	# стена не должна закрыться прямо на игроке
	if main.player and main.player.filter != 1:
		for w in blue_walls:
			if not walls.has(w[1]) and not w[1].grow(0.4).has_point(Vector2(main.player.position.x, main.player.position.z)):
				_shut(w)
