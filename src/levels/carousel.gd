extends "res://src/mall.gd"
## Глава 7. «Карусель»: один и тот же коридор. Заметил перемену — поверни назад.

const NEED := 5

var items := {}
var heading := 1               # куда игрок идёт «вперёд»: 1 — от входа к концу
var anomaly := ""
var pool: Array = []
var streak := 0
var passes := 0
var signs: Array = []
var poster_ok: Texture2D
var poster_bad: Texture2D
var poster_you: Texture2D
var ride: Node3D
var ride_speed := 0.0
var _steps := 0.0
var _clock := 0.0
var _hand: Node3D
var stage := 0


func build() -> void:
	step_sound = "step_tile"
	# по фото «Браво Сити»: широкая белая галерея с витринами по сторонам
	C = 4.8
	H = 4.3
	MAP = [
		"###################",
		"#######.###########",
		"#######.###########",
		"####....###########",
		"####.######.....###",
		"####.######.....###",
		"###V.V#####..K..###",
		"####.V#####.....###",
		"###V.######..Q..###",
		"###V.V#############",
		"####.##############",
		"###V.V#############",
		"#....##############",
		"#.#################",
		"#.#################",
		"###################",
	]
	tex.floor = "porc"
	tex.floor_uv = 1.2
	tex.floor_tint = Color(0.5, 0.49, 0.47)
	tex.wall = "paintw"
	tex.ceil = "oceil"
	tex.wall_tint = Color(0.55, 0.53, 0.5)
	tex.ceil_tint = Color(0.45, 0.45, 0.44)
	lamp_every = 1000
	build_mall(0.022, 1.0)
	_gallery()
	# ровный ряд ламп
	for r in [4, 6, 8, 10]:
		_tube(at(4, r), true)
	_tube(at(5.6, 3), true)
	_tube(at(2.6, 12), true)
	commit()
	put_labels()
	_furniture()
	_hall()
	start_pos = at(5.4, 3)
	start_yaw = PI / 2
	build_astar()


## Карнизы, красный пояс и световые короба вдоль галереи.
func _gallery() -> void:
	var red = color_mat(Color(0.45, 0.02, 0.03), 0.35)
	var white = color_mat(Color(0.75, 0.75, 0.74), 0.5)
	for s in [-1.0, 1.0]:
		box(at(4, 7.5) + Vector3(s * (W - 0.12), H - 0.25, 0), Vector3(0.24, 0.5, C * 8.0), white)
		box(at(4, 7.5) + Vector3(s * (W - 0.25), H - 0.42, 0), Vector3(0.03, 0.1, C * 8.0), red)
		box(at(4, 7.5) + Vector3(s * 1.1, H - 0.03, 0), Vector3(0.1, 0.05, C * 8.0), red)
	for r in range(4, 12):
		for x in [-1.7, 1.7]:
			box(at(4, r) + Vector3(x, H - 0.02, 1.2), Vector3(0.22, 0.03, 0.22), glow_mat(Color(1.0, 0.95, 0.85), 1.6))


func _portrait(kind: String, style: Dictionary, evil: bool) -> Texture2D:
	var vp = SubViewport.new()
	vp.size = Vector2i(300, 400)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var we = WorldEnvironment.new()
	var e = Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.5, 0.45, 0.38)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 0.9
	we.environment = e
	vp.add_child(we)
	var a = Actor.new()
	vp.add_child(a)
	a.setup(kind, style)
	a.rotation.y = PI
	a.mood("ALL_Joy" if not evil else "ALL_Angry", 0.8)
	if evil:
		a.mood("HA_Fung1", 1.0)
		a.red_eyes(true)
	a.snap_mood()
	var cam = Camera3D.new()
	cam.fov = 24.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.46, 1.5), Vector3(0, 1.42, 0))
	cam.current = true
	get_tree().create_timer(1.5).timeout.connect(func(): if is_instance_valid(vp): vp.render_target_update_mode = SubViewport.UPDATE_DISABLED)
	return vp.get_texture()


func _node(name_: String, p: Vector3) -> Node3D:
	var n = Node3D.new()
	n.position = p
	add_child(n)
	items[name_] = n
	return n


func _bm(s: Vector3) -> BoxMesh:
	var b = BoxMesh.new()
	b.size = s
	return b


const W := 2.4    # от середины коридора до стены

func _furniture() -> void:
	poster_ok = _portrait("lera", {"shade": 0.75}, false)
	poster_bad = _portrait("lera", {"shade": 0.75}, true)
	poster_you = _portrait("hero", {"shade": 0.6}, false)
	# плакаты слева (на стене x-)
	for i in 3:
		var n = _node("poster%d" % i, at(4, [5, 7, 10][i]) + Vector3(-W + 0.03, 1.75, 0))
		mesh(_bm(Vector3(0.03, 1.5, 1.1)), Vector3.ZERO, color_mat(Color(0.12, 0.1, 0.08), 0.5), n)
		var q = QuadMesh.new()
		q.size = Vector2(1.0, 1.32)
		var m = StandardMaterial3D.new()
		m.albedo_texture = poster_ok
		m.albedo_color = Color(0.5, 0.5, 0.5)
		m.roughness = 1.0
		m.metallic_specular = 0.0
		var mi = mesh(q, Vector3(0.025, 0.0, 0), m, n)
		mi.rotation.y = PI / 2
		n.set_meta("mat", m)
	# двери справа
	for i in 3:
		var n = _node("door%d" % i, at(4, [5, 8, 10][i]) + Vector3(W - 0.04, 0, 0))
		mesh(_bm(Vector3(0.08, 2.2, 1.0)), Vector3(0, 1.1, 0), pbr("plates", Color(0.45, 0.4, 0.35), 0.6, 0.4), n)
		mesh(_bm(Vector3(0.12, 0.05, 0.16)), Vector3(-0.06, 1.05, 0.36), color_mat(Color(0.7, 0.7, 0.7), 0.25, 0.9), n)
	items["door2"].visible = false
	# скамейка, автомат, часы, вывеска
	var b = _node("bench", at(4, 7.0) + Vector3(W - 0.45, 0, 0))
	mesh(_bm(Vector3(0.5, 0.07, 1.8)), Vector3(0, 0.46, 0), pbr("pwood", Color(1.0, 0.7, 0.5)), b)
	for z in [-0.7, 0.7]:
		mesh(_bm(Vector3(0.4, 0.44, 0.06)), Vector3(0, 0.22, z), color_mat(Color(0.2, 0.2, 0.22), 0.4, 0.6), b)
	var v = _node("vend", at(4, 9.3) + Vector3(-W + 0.45, 0, 0))
	mesh(_bm(Vector3(0.8, 2.0, 1.0)), Vector3(0, 1.0, 0), color_mat(Color(0.35, 0.04, 0.05), 0.3, 0.3), v)
	mesh(_bm(Vector3(0.02, 1.2, 0.7)), Vector3(0.41, 1.2, 0), glow_mat(Color(0.7, 0.85, 1.0), 1.3), v)
	add_wall(v.position.x - 0.4, v.position.z - 0.5, v.position.x + 0.4, v.position.z + 0.5, false)
	var c = _node("clock", at(4, 6.0) + Vector3(0, 2.95, 0))
	for s in [-1.0, 1.0]:
		var d = CylinderMesh.new()
		d.top_radius = 0.3
		d.bottom_radius = 0.3
		d.height = 0.05
		var mi2 = mesh(d, Vector3(0, 0, s * 0.03), color_mat(Color(0.8, 0.78, 0.7), 0.4), c)
		mi2.rotation.x = PI / 2
		_hand = Node3D.new()
		_hand.position = Vector3(0, 0, s * 0.07)
		c.add_child(_hand)
		_hand.set_meta("side", s)
		mesh(_bm(Vector3(0.02, 0.24, 0.01)), Vector3(0, 0.11, 0), color_mat(Color(0.05, 0.05, 0.05)), _hand)
		c.set_meta("ha" if s > 0.0 else "hb", _hand)
	var g = _node("sign", at(4, 8.2) + Vector3(0, 2.85, 0))
	mesh(_bm(Vector3(2.4, 0.5, 0.06)), Vector3.ZERO, color_mat(Color(0.35, 0.02, 0.03), 0.4), g)
	for k in 2:
		var l = Label3D.new()
		l.text = "КАРУСЕЛЬ"
		l.font = load("res://assets/fonts/ui.ttf")
		l.font_size = 96
		l.pixel_size = 0.0036
		l.position = Vector3(0, 0, 0.04 if k == 0 else -0.04)
		l.rotation.y = PI * k
		l.double_sided = false
		l.modulate = Color(1.0, 0.85, 0.5)
		g.add_child(l)
	# счётчик кругов на стенах у поворотов
	for d in [[at(4, 3) + Vector3(-W + 0.02, 1.9, 0), PI / 2], [at(1, 12) + Vector3(-W + 0.02, 1.9, 0), PI / 2], [at(7, 3) + Vector3(W - 0.02, 1.9, 0), -PI / 2], [at(4, 12) + Vector3(W - 0.02, 1.9, 0), -PI / 2]]:
		signs.append(label3d("КРУГ 0", d[0], d[1], 0.5, Color(0.5, 0.04, 0.04)))
	# то, что появляется только в неправильных кругах
	var bl = _node("blood", at(4, 8.0))
	for i in 20:
		var e = CylinderMesh.new()
		e.top_radius = randf_range(0.05, 0.4)
		e.bottom_radius = e.top_radius
		e.height = 0.004
		mesh(e, Vector3(randf_range(-0.9, 0.9), 0.01 + i * 0.0003, randf_range(-0.9, 0.9)), color_mat(Color(0.16, 0.0, 0.0), 0.06, 0.2), bl)
	var man = Actor.new()
	_node("man", at(4, 11.6)).add_child(man)
	man.setup("hunter", {"cloth": Color(0.1, 0.08, 0.08), "hair": Color(0.1, 0.08, 0.09), "red_eyes": true})
	man.wear_mask()
	items["man"].set_meta("a", man)
	var girl = Actor.new()
	_node("girl", at(4, 7.0) + Vector3(W - 0.5, 0, 0)).add_child(girl)
	girl.setup("lera", {})
	girl.rotation.y = PI / 2
	girl.play("Sitting_Idle", 0.0)
	var doll = Actor.new()
	_node("doll", at(4, 9.8) + Vector3(W - 0.6, 0, 0)).add_child(doll)
	doll.setup("hero", {"skin": Color(0.9, 0.88, 0.82), "cloth": Color(0.9, 0.88, 0.82), "hair": Color(2, 2, 2)})
	doll.rotation.y = PI / 2
	doll.play("Idle_FoldArms", 0.0, 0.0)
	_reset()


func _reset() -> void:
	for n in ["blood", "man", "girl", "doll", "door2"]:
		items[n].visible = false
	for n in ["bench", "vend", "clock", "sign", "door0", "door1", "poster0", "poster1", "poster2"]:
		items[n].visible = true
	for i in 3:
		items["poster%d" % i].get_meta("mat").albedo_texture = poster_ok
		items["poster%d" % i].rotation.x = 0.0
	items.vend.rotation.y = 0.0
	for l in items.sign.find_children("*", "Label3D", true, false):
		l.text = "КАРУСЕЛЬ"
	for l in lamps:
		l.light.light_color = lamp_color
		l.light.visible = true
		l.mesh.material_override = l.on
	items.door1.get_child(0).position = Vector3(0, 1.1, 0)
	items.door1.get_child(0).rotation.y = 0.0


const ALL := ["bench", "door", "poster_bad", "poster_you", "red", "dark", "sign", "man", "girl", "doll", "blood", "vend", "clock", "pulse", "steps", "ajar", "upside", "noclock"]

func _apply(id: String) -> void:
	_reset()
	anomaly = id
	match id:
		"bench": items.bench.visible = false
		"door": items.door2.visible = true
		"poster_bad": items.poster1.get_meta("mat").albedo_texture = poster_bad
		"poster_you": items.poster2.get_meta("mat").albedo_texture = poster_you
		"red":
			for l in lamps:
				l.light.light_color = Color(1.0, 0.25, 0.18)
		"dark":
			lamps[1].light.visible = false
			lamps[1].mesh.material_override = lamps[1].off
		"sign":
			for l in items.sign.find_children("*", "Label3D", true, false):
				l.text = "ОНА ЗДЕСЬ"
		"man":
			items.man.position = at(4, 11.6 if heading > 0 else 3.6)
			items.man.visible = true
			items.man.get_meta("a").rotation.y = 0.0 if heading > 0 else PI
		"girl": items.girl.visible = true
		"doll": items.doll.visible = true
		"blood": items.blood.visible = true
		"vend": items.vend.rotation.y = PI
		"noclock": items.clock.visible = false
		"ajar":
			items.door1.get_child(0).rotation.y = -0.7
			items.door1.get_child(0).position = Vector3(-0.3, 1.1, -0.1)
		"upside":
			items.poster0.rotation.x = PI


func begin(_retry: bool) -> void:
	main.player.walk_speed = 3.3
	Snd.ambience("amb_hell", -20.0)
	Snd.music("", 1.0)
	main.play_mode()
	main.hud.fade_to(0.0, 1.6)
	if main.checkpoint >= 1:
		_to_hall()
		return
	main.goal("Запомни этот коридор")
	main.line("h_closed", "Этот магазин закрыли много лет назад. Почему здесь горит свет?")
	_apply("")
	get_tree().create_timer(5.5, false).timeout.connect(func():
		if is_inside_tree() and main.playing():
			main.line("a_rule1", "Добро пожаловать в «Карусель». Запомните, как здесь всё выглядит."))


## Игрок дошёл до поворота: вперёд (+1) или вернулся (-1).
func _cross(dir: int) -> void:
	var fwd = dir == heading
	if not fwd:
		heading = dir
	passes += 1
	var right = fwd == (anomaly == "")
	if passes == 1 and fwd:
		main.line("a_rule2", "Если что-то изменилось, вернитесь назад. Если всё как прежде, идите вперёд.")
		main.goal("Изменилось — назад. Как прежде — вперёд")
		main.hud.counter = "Круг 0 из %d" % NEED
		_next(0.0)
		return
	if passes == 1:
		right = true
	if right:
		streak += 1
		Snd.sfx("sting_mid2", -10.0)
		Hap.tap()
		if streak < NEED:
			main.line("a_circle%d" % streak, ["Вы прошли один круг.", "Вы прошли два круга.", "Вы прошли три круга.", "Вы прошли четыре круга."][streak - 1])
		if streak == 3:
			main.hud.phone("Лера", "Ты раньше никогда не доходил так далеко.")
	else:
		streak = 0
		Snd.sfx("sting_low", 2.0)
		Hap.pattern([[120, 1.0, 60], [120, 1.0, 0]])
		main.hud.fx.glitch = 0.8
		main.line("a_wrong", "Вы ошиблись. Начните сначала.")
	main.hud.counter = "Круг %d из %d" % [streak, NEED]
	for s in signs:
		s.text = "КРУГ %d" % streak
	if streak >= NEED:
		_finish_loop()
		return
	_next(0.62)


func _next(p_bad: float) -> void:
	if randf() < p_bad or passes == 2:
		if pool.is_empty():
			pool = ALL.duplicate()
			pool.shuffle()
		_apply(pool.pop_back())
	else:
		_apply("")


func _finish_loop() -> void:
	var g = main.gen
	main.cutscene()
	main.hud.counter = ""
	await main.say("a_circle5", "Вы прошли пять кругов.", 0.3)
	if g != main.gen: return
	await main.say("h_again", "Я здесь уже был. Сколько раз я здесь уже был?", 0.4)
	if g != main.gen: return
	main.hud.fade_to(1.0, 0.8)
	await main.wait(1.2)
	if g != main.gen: return
	main.save_point(1)
	main.hud.fade_to(0.0, 1.0)
	_to_hall()


# ---------- зал с каруселью ----------

func _hall() -> void:
	ride = Node3D.new()
	ride.position = at(13, 6)
	add_child(ride)
	var red = pbr("paint", Color(1.0, 0.3, 0.28), 0.5, 0.2)
	var gold = color_mat(Color(0.8, 0.55, 0.2), 0.3, 0.85)
	var base = CylinderMesh.new()
	base.top_radius = 4.2
	base.bottom_radius = 4.4
	base.height = 0.35
	mesh(base, Vector3(0, 0.18, 0), red, ride)
	var col = CylinderMesh.new()
	col.top_radius = 0.7
	col.bottom_radius = 0.8
	col.height = 3.2
	mesh(col, Vector3(0, 1.6, 0), gold, ride)
	var top = CylinderMesh.new()
	top.top_radius = 0.6
	top.bottom_radius = 4.5
	top.height = 0.8
	mesh(top, Vector3(0, 3.05, 0), red, ride)
	for i in 8:
		var a = TAU * i / 8.0
		var p = Vector3(cos(a), 0, sin(a)) * 3.2
		var pole = CylinderMesh.new()
		pole.top_radius = 0.035
		pole.bottom_radius = 0.035
		pole.height = 2.6
		mesh(pole, p + Vector3(0, 1.5, 0), gold, ride)
		if i == 2:
			var l = Actor.new()
			ride.add_child(l)
			l.setup("lera", {"red_eyes": true})
			l.position = p + Vector3(0, 0.35, 0)
			l.rotation.y = -a + PI
			l.play("Sitting_Idle", 0.0)
			l.name = "rider"
		else:
			_horse(ride, p + Vector3(0, 1.0 + 0.2 * (i % 2), 0), -a, [Color(0.75, 0.72, 0.68), Color(0.12, 0.1, 0.1), Color(0.5, 0.3, 0.2)][i % 3])
		var bulb = SphereMesh.new()
		bulb.radius = 0.07
		bulb.height = 0.14
		mesh(bulb, Vector3(cos(a + 0.4), 0, sin(a + 0.4)) * 4.3 + Vector3(0, 2.7, 0), glow_mat(Color(1.0, 0.7, 0.3), 4.0), ride)
	add_wall(at(13, 6).x - 3.3, at(13, 6).z - 3.3, at(13, 6).x + 3.3, at(13, 6).z + 3.3, false)
	omni(at(13, 6) + Vector3(0, 2.4, 4.6), Color(1.0, 0.6, 0.3), 4.0, 10.0)
	omni(at(13, 6) + Vector3(0, 2.4, -4.6), Color(1.0, 0.25, 0.2), 3.0, 9.0)
	label3d("НЕ КАТАЙСЯ ОДИН", at(13, 4) + Vector3(0, 2.4, -C * 0.5 + 0.03), 0.0, 0.7, Color(0.5, 0.02, 0.02))
	# пульт и дверь
	mesh(_bm(Vector3(0.7, 1.1, 0.5)), at(15.1, 8.0) + Vector3(0, 0.55, 0), color_mat(Color(0.2, 0.22, 0.25), 0.4, 0.5))
	mesh(_bm(Vector3(1.4, 2.5, 0.12)), at(13, 8) + Vector3(0, 1.25, C * 0.5 - 0.05), pbr("plates", Color(0.5, 0.3, 0.25), 0.6, 0.5))


func _horse(parent: Node3D, p: Vector3, yaw: float, c: Color) -> void:
	var n = Node3D.new()
	n.position = p
	n.rotation.y = yaw
	parent.add_child(n)
	var m = color_mat(c, 0.35, 0.1)
	var b = CapsuleMesh.new()
	b.radius = 0.24
	b.height = 1.15
	mesh(b, Vector3.ZERO, m, n).rotation.x = PI / 2
	var neck = CapsuleMesh.new()
	neck.radius = 0.13
	neck.height = 0.75
	mesh(neck, Vector3(0, 0.36, -0.55), m, n).rotation.x = 0.55
	var hd = CapsuleMesh.new()
	hd.radius = 0.1
	hd.height = 0.45
	mesh(hd, Vector3(0, 0.66, -0.85), m, n).rotation.x = 1.15
	for k in [[-0.14, -0.4, 0.5], [0.14, -0.35, -0.4], [-0.14, 0.4, -0.5], [0.14, 0.42, 0.4]]:
		var leg = CapsuleMesh.new()
		leg.radius = 0.055
		leg.height = 0.62
		mesh(leg, Vector3(k[0], -0.38, k[1]), m, n).rotation.x = k[2]
	for x in [-0.08, 0.08]:
		var e = SphereMesh.new()
		e.radius = 0.022
		e.height = 0.044
		mesh(e, Vector3(x, 0.72, -0.9), glow_mat(Color(1.0, 0.05, 0.03), 4.0), n)


func _to_hall() -> void:
	stage = 1
	main.player.teleport(at(13, 8.3), 0.0)
	main.player.walk_speed = 3.0
	main.play_mode()
	Snd.music("lera", 1.0)
	ride_speed = 0.9
	main.goal("Останови карусель")
	bot_goal = at(14.6, 8.0)
	objective = at(15.1, 8.0) + Vector3(0, 1.2, 0)
	add_spot("brake", at(14.8, 8.0), 2.0, "Крутить тормоз", _brake, "turn", {"need": 6.0, "y": 1.1, "keep": true, "step": func(k): ride_speed = 0.9 * (1.0 - k)})
	get_tree().create_timer(2.0, false).timeout.connect(func(): if is_inside_tree(): main.line("l_circle", "Покатаемся ещё?"))


func _brake() -> void:
	var g = main.gen
	remove_spot("brake")
	ride_speed = 0.0
	objective = null
	Snd.music("", 0.4)
	Snd.sfx("metal_heavy", 2.0, 0.7)
	Hap.heavy()
	main.tape(7, "Запись седьмая. Ты проходил это одиннадцать раз. Каждый раз ты выбираешь забыть.")
	await main.wait(7.4)
	if g != main.gen: return
	main.goal("Уходи")
	objective = at(13, 8) + Vector3(0, 1.3, 0)
	bot_goal = at(13, 8)
	# она слезла, пока ты слушал
	var r = ride.get_node("rider")
	r.visible = false
	var l = actor("lera", at(13, 7.9), {"red_eyes": true})
	l.visible = false
	add_trigger("turn", Rect2(at(9, 0).x - 2, at(0, 7.4).z, 24, 8), func():
		l.visible = true
		l.face(main.player.position)
		l.mood("HA_Fung1", 1.0)
		Snd.sfx("sting_high", 4.0)
		Hap.scare()
		main.player.shake(0.8)
		main.hud.fx.glitch = 1.0
		get_tree().create_timer(0.7, false).timeout.connect(func(): if is_instance_valid(l): l.queue_free()))
	add_spot("out", at(13, 8), 2.0, "Навалиться на дверь", _leave, "hold", {"need": 2.2, "y": 1.3})


func _leave() -> void:
	var g = main.gen
	remove_spot("out")
	main.cutscene()
	Snd.sfx("slam", 4.0, 0.7)
	main.hud.phone("Мама", "Сынок, они сейчас у колокольни, на набережной. Иди к ним. Пожалуйста.", 6.0)
	await main.wait(4.4)
	if g == main.gen:
		main.next_chapter()


func update(delta: float) -> void:
	if ride:
		ride.rotation.y += ride_speed * delta
	_clock += delta * (-6.0 if anomaly == "clock" else 1.0)
	for s in [-1, 1]:
		var h: Node3D = items.clock.get_meta("ha" if s > 0 else "hb")
		h.rotation.z = -_clock * 0.6 * s
	if stage > 0 or not main.playing():
		return
	var p = main.player
	var x = p.position.x
	var z = p.position.z
	var shift = Vector3(3 * C, 0, -9 * C)
	if z > at(0, 11.4).z and x < at(2, 0).x:
		p.position += shift
		_cross(1)
	elif z < at(0, 3.6).z and x > at(6, 0).x:
		p.position -= shift
		_cross(-1)
	var fwd = (anomaly == "") if passes > 0 else true
	var go = heading if fwd else -heading
	bot_goal = at(1.4, 12) if go > 0 else at(6.6, 3)
	_steps -= delta
	if _steps <= 0.0:
		_steps = 0.55
		if anomaly == "steps" and p.loud > 0.1:
			Snd.sfx3d("step_tile", self, p.position - p.dir() * 2.2, 8.0, 20.0, 0.8)
		if anomaly == "pulse":
			_steps = 0.9
			Hap.heart(0.9)
