extends "res://src/city.gd"
## Глава 8. «Звон»: набережная Цны, собор и колокольня. Люди с фонарями без масок.

const TOWER := Vector3(2.8, 0, 4.6)      # у подножия колокольни
const LISTS := [
	[Vector3(-41.0, 0, 9.0), "ГРУППА 2. КВАДРАТ: ПЛОЩАДЬ", "Ищем с первого ноября. Без выходных.\n\nОн ходит ночью. Не бегите за ним и не светите в лицо: он пугается и бросается.\n\nОн не виноват. Он болен."],
	[Vector3(-22.0, 0, -28.0), "СПИСОК ТЕХ, КТО НЕ ВЕРНУЛСЯ", "%s\n\nМы всё равно выходим каждую ночь. Его мама печёт нам пироги.\n\nЕсли он это читает: мы на тебя не злимся."],
	[Vector3(34.0, 0, 4.0), "ВТОРАЯ ПРОПАВШАЯ", "Лера, 23 года. Красные волосы, синее платье.\n\nПоследний раз её видели первого ноября. Она сидела на скамейке у подъезда. Рядом стоял парень в белой толстовке.\n\nУ неё на шее был след укуса."],
]

var searchers := true
var rope: Node3D
var rung := 0
var read := 0
var lera: Node3D
var bot_goal = null


func build() -> void:
	step_sound = "step_water"
	focus = Vector2(20, 10)
	start_pos = Vector3(84.0, 0, 92.0)
	start_yaw = 0.9
	street_sky(0.022, 1.9)
	env.fog_light_color = Color(0.1, 0.11, 0.15)
	clear_z = [Rect2(-9, -9, 20, 22), Rect2(78, 84, 12, 14)]
	for l in LISTS:
		clear_z.append(Rect2(l[0].x - 2, l[0].z - 2, 4, 4))
	city("bell", 195.0, {"private_fences": false, "lamp_step": 30.0, "lamp_dead": 0.3, "path_tex": "cobble", "fence": "iron"})
	for b in [[Vector3(-12, 0, 12), 0.5], [Vector3(18, 0, 16), -0.6], [Vector3(-50, 0, 18), 2.0], [Vector3(70, 0, 84), 2.2]]:
		bench(b[0], b[1])
	park_cars(6, Vector2(20, -20), 120.0)
	_flame()
	finish_city(130)
	rope = Node3D.new()
	rope.position = TOWER + Vector3(0, 2.2, 0.2)
	add_child(rope)
	var c = CylinderMesh.new()
	c.top_radius = 0.03
	c.bottom_radius = 0.035
	c.height = 7.0
	mesh(c, Vector3(0, 2.2, 0), pbr("pwood", Color(1.0, 0.85, 0.6)), rope)
	omni(TOWER + Vector3(0, 3.0, 1.0), Color(1.0, 0.85, 0.6), 3.0, 10.0)
	for l in LISTS:
		var n = Node3D.new()
		n.position = l[0]
		add_child(n)
		var b = BoxMesh.new()
		b.size = Vector3(0.9, 1.3, 0.06)
		mesh(b, Vector3(0, 1.35, 0), color_mat(Color(0.7, 0.68, 0.6), 0.9), n)
		var leg = BoxMesh.new()
		leg.size = Vector3(0.08, 1.4, 0.08)
		for x in [-0.4, 0.4]:
			mesh(leg, Vector3(x, 0.7, -0.05), pbr("pwood", Color(0.8, 0.6, 0.4)), n)
		label3d("ШТАБ\nПОИСКА", l[0] + Vector3(0, 1.5, 0.04), 0.0, 0.16, Color(0.5, 0.05, 0.05), "ui")
		fade_light(omni(l[0] + Vector3(0, 2.2, 0.9), Color(1.0, 0.85, 0.6), 1.2, 5.0))
	for i in 8:
		fog_sheet(Vector3(90.0 - (i % 4) * 36.0, 0.3 + (i % 3) * 0.3, 80.0 - (i / 4) * 70.0), Vector2(50, 50), 0.3)
	street_probe(Vector3(20, 0, 20))
	_rain = make_rain(260)
	cell = 1.0
	build_astar()


var clear_z: Array = []

func blocked(x: float, z: float, r: float) -> bool:
	if r >= 0.55 and astar == null:
		for c in clear_z:
			if c.has_point(Vector2(x, z)):
				return true
	return super(x, z, r)


## Вечный огонь на Соборной площади.
func _flame() -> void:
	var p = Vector3(-101.0, 0, -52.0)
	fade_light(omni(p + Vector3(0, 1.4, 0), Color(1.0, 0.5, 0.15), 5.0, 14.0), 90.0)


func begin(_retry: bool) -> void:
	main.combat = true
	main.can_dodge = true
	main.bars = true
	main.player.hunger = 40.0
	Snd.music("tension", 3.0)
	Snd.rain(true, -16.0)
	main.play_mode()
	main.hud.fade_to(0.0, 1.8)
	for r in [[Vector3(60, 0, 70), Vector3(40, 0, 84)], [Vector3(24, 0, 36), Vector3(-10, 0, 30)], [Vector3(-30, 0, 14), Vector3(-44, 0, 22)], [Vector3(46, 0, 30), Vector3(30, 0, 12)], [Vector3(-20, 0, -18), Vector3(-36, 0, -24)]]:
		var g = Ghoul.new()
		add_child(g)
		g.init(self, main, r)
		ghouls.append(g)
	match main.checkpoint:
		0:
			main.goal("Дойди до колокольни")
			objective = TOWER + Vector3(0, 1.6, 0)
			main.hud.phone("Мама", "Они у колокольни. Просто подойди к ним. Пожалуйста.")
			_rope_spot()
		1:
			main.player.teleport(TOWER + Vector3(0, 0, 3), 0.0)
			_lists()
		_:
			read = 3
			main.player.teleport(TOWER + Vector3(0, 0, 6), 0.0)
			_last_ring()


func _rope_spot() -> void:
	add_spot("rope", TOWER + Vector3(0, 0, 0.6), 2.4, "Дёрнуть верёвку", _pull_rope, "pull", {"dir": Vector2(0, 1), "need": 1.5, "y": 1.4, "step": func(k): rope.position.y = 2.2 - k * 0.7})


func _pull_rope() -> void:
	var g = main.gen
	remove_spot("rope")
	_bell()
	rung += 1
	if rung == 1:
		await main.wait(1.2)
		if g != main.gen: return
		main.line("h_bell", "Она не любит этот звон.")
		await main.wait(2.6)
		if g != main.gen: return
		rope.position.y = 2.2
		main.goal("Ещё раз. Сильнее")
		_rope_spot()
		return
	main.save_point(1)
	for gh in ghouls:
		if is_instance_valid(gh):
			gh.unmask(26.0)
	main.hud.fx.glitch = 0.5
	await main.wait(1.5)
	if g != main.gen: return
	main.line("h_people", "Без масок. Они обычные люди.")
	await main.wait(3.0)
	if g != main.gen: return
	_lists()


func _bell() -> void:
	Snd.sfx("bell", 6.0)
	Hap.pattern([[260, 1.0, 120], [160, 0.7, 160], [120, 0.45, 200], [90, 0.25, 0]])
	main.player.shake(0.35)
	main.flash_light()
	rope.position.y = 2.2
	for gh in ghouls:
		if is_instance_valid(gh) and rung > 0:
			gh.unmask(14.0)


func _lists() -> void:
	if not _knows:
		_knows = true
		main.hud.hint("Пока звенит колокол, видно, кто они. Не бей их.", 7.0)
	main.goal("Прочитай, что у них на щитах: %d из 3" % read)
	main.hud.counter = ""
	for i in LISTS.size():
		if not _got.has(i):
			add_spot("list%d" % i, LISTS[i][0] + Vector3(0, 0, 0.9), 2.2, "Отогнуть плёнку", _list.bind(i), "rub", {"need": 1500.0, "y": 1.4})
	_mark_list()
	add_spot("rope2", TOWER + Vector3(0, 0, 0.6), 2.2, "Звонить", func(): _bell(), "pull", {"dir": Vector2(0, 1), "need": 1.2, "y": 1.4, "step": func(k): rope.position.y = 2.2 - k * 0.7})


var _knows := false
var _got := {}

func _mark_list() -> void:
	objective = null
	var best = INF
	for i in LISTS.size():
		if _got.has(i):
			continue
		var d = main.player.position.distance_to(LISTS[i][0])
		if d < best:
			best = d
			objective = LISTS[i][0] + Vector3(0, 1.5, 0)


func _list(i: int) -> void:
	var g = main.gen
	remove_spot("list%d" % i)
	_got[i] = true
	read += 1
	var t: String = LISTS[i][2]
	if i == 1:
		t = t % ("Не вернулись: %d. Их нашли во дворах, где видели его." % Save.kills if Save.kills > 0 else "Пока вернулись все.")
	await main.note(LISTS[i][1], t)
	if g != main.gen: return
	main.goal("Прочитай, что у них на щитах: %d из 3" % read)
	_mark_list()
	if read == 2:
		main.line("h_what", "Они не охотились. Они меня искали. А я их...")
	if read >= 3:
		main.save_point(2)
		remove_spot("rope2")
		_last_ring()


func _last_ring() -> void:
	main.goal("Вернись к верёвке. Звони, пока она не уйдёт")
	objective = TOWER + Vector3(0, 1.6, 0)
	add_spot("rope3", TOWER + Vector3(0, 0, 0.6), 2.4, "Взяться за верёвку", _finale, "hold", {"need": 1.0, "y": 1.4})


func _finale() -> void:
	var g = main.gen
	remove_spot("rope3")
	objective = null
	main.cutscene()
	for gh in ghouls:
		if is_instance_valid(gh):
			gh.queue_free()
	ghouls.clear()
	Snd.music("fight", 0.6)
	lera = actor("lera", TOWER + Vector3(0, 0, 13), {"red_eyes": true})
	lera.face(TOWER)
	lera.mood("HA_Fung1", 1.0)
	lera.mood("ALL_Angry", 0.6)
	var arms = load("res://src/tentacles.gd").new()
	arms.position = Vector3(0, 1.12, 0.1)
	lera.add_child(arms)
	arms.setup(6, 1.3, 0.1)
	arms.grow_speed = 1.0
	main.player.cam_free = true
	main.cam_move(TOWER + Vector3(0.4, 1.6, 0.8), TOWER + Vector3(0, 1.4, 10), 1.2)
	await main.say("l_bell", "Уйди оттуда. Мне больно!", 0.3)
	if g != main.gen: return
	# три удара, каждый труднее
	for i in 3:
		lera.play("Jog_Fwd", 0.2, 0.9)
		var z0 = 12.0 - i * 2.0
		var ok = await main.gesture("pull", ["ЗВОНИ", "ЕЩЁ", "НЕ ОТПУСКАЙ"][i], "тяни верёвку вниз", 5.0 - i * 0.6, 2.2 + i * 0.9, {"dir": Vector2(0, 1), "keep": true, "step": func(k): rope.position.y = 2.2 - k * 0.9})
		if g != main.gen: return
		if not ok:
			for a in 4:
				arms.strike(a, main.player.cam.global_position, 0.5)
			main.player.damage(36.0, lera.position)
			if main.state == "dead":
				return
			main.cutscene()
			main.player.cam_free = true
		_bell()
		lera.play("Hit_Knockback", 0.1, 1.0, true)
		Snd.sfx3d("m_scream", self, lera.position + Vector3.UP, 12.0, 50.0, 1.2)
		create_tween().tween_property(lera, "position", TOWER + Vector3(0, 0, z0 - 2.0), 1.4)
		await main.wait(1.6)
		if g != main.gen: return
	lera.visible = false
	burst(lera.position + Vector3(0, 1, 0), Color(0.4, 0.0, 0.05), 60, 4.0, 1.0)
	Snd.music("", 2.0)
	await main.wait(1.4)
	if g != main.gen: return
	main.tape(8, "Запись последняя. Ты не жертва. Иди домой. Поднимись на пятый этаж и попроси у неё прощения.")
	await main.wait(8.0)
	if g == main.gen:
		main.next_chapter()


func update(delta: float) -> void:
	super(delta)
	# кто ударил человека при звоне, теряет человечность
	for gh in ghouls:
		if is_instance_valid(gh) and gh.state == "dead" and _knows and not _blamed.has(gh.get_instance_id()):
			_blamed[gh.get_instance_id()] = true
			main.player.humanity = maxf(0.0, main.player.humanity - 20.0)
			main.thought("Он кричал по-человечески.")
			main.hud.fx.glitch = 0.6


var _blamed := {}
