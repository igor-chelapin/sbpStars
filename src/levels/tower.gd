extends "res://src/home.gd"
## Глава 3. «Вышка»: от подъезда к телемачте. Три усилителя, люди с фонарями, эфир.

const BOXES := [Vector3(58.5, 0, 37.5), Vector3(3.2, 0, 92.0), Vector3(83.5, 0, 86.0)]
const CONSOLE := Vector3(28.2, 0, 176.5)

var done := 0
var box_nodes: Array = []
var covers: Array = []
var _hiss := 0.0


func build() -> void:
	step_sound = "step_water"
	start_pos = Vector3(12.0, 0, 11.5)
	start_yaw = PI * 1.15
	street_sky(0.017, 1.55)
	env.fog_light_color = Color(0.085, 0.04, 0.06)
	env.ambient_light_color = Color(0.42, 0.34, 0.56)
	for b in BOXES:
		clear_zone(Rect2(b.x - 3, b.z - 3, 6, 6))
	clear_zone(Rect2(CONSOLE.x - 3, CONSOLE.z - 4, 8, 8))
	home(205.0)
	for b in BOXES:
		_amplifier(b)
	var steel = pbr("plates", Color(0.4, 0.45, 0.5), 0.6, 0.5)
	box(CONSOLE + Vector3(-1.2, 0.9, 0), Vector3(0.7, 1.8, 2.2), steel, true)
	box(CONSOLE + Vector3(-0.82, 1.25, 0), Vector3(0.05, 0.5, 1.5), glow_mat(Color(0.25, 1.0, 0.5), 0.9))
	home_done(150)
	omni(CONSOLE + Vector3(0.4, 1.8, 0), Color(0.3, 1.0, 0.5), 1.4, 6.0)
	omni(MAST + Vector3(0, 6, 4), Color(1.0, 0.15, 0.1), 4.0, 22.0)
	label3d("НЕ СЛУШАЙ", Vector3(82, 1.5, 119.4), PI, 0.7, Color(0.6, 0.02, 0.02))
	for i in 6:
		fog_sheet(Vector3(70.0 - (i % 3) * 32.0, 0.3 + (i % 3) * 0.25, 20.0 + i * 28.0), Vector2(36, 26), 0.22)
	street_probe(Vector3(50, 0, 60))
	_rain = make_rain()
	cell = 1.0
	build_astar()


func _amplifier(p: Vector3) -> void:
	box(p + Vector3(0, 0.9, 0), Vector3(0.9, 1.7, 0.5), pbr("metal", Color(0.45, 0.5, 0.5), 0.6, 0.5), true)
	rod(p + Vector3(0.3, 1.7, 0), p + Vector3(0.3, 5.0, 0), 0.03, 0.015, pbr("iron", Color(0.4, 0.4, 0.4)))
	box_nodes.append(null)
	var c = Node3D.new()
	c.position = p + Vector3(-0.4, 1.0, 0.27)
	add_child(c)
	var b = BoxMesh.new()
	b.size = Vector3(0.8, 1.3, 0.03)
	mesh(b, Vector3(0.4, 0, 0), pbr("plates", Color(0.6, 0.35, 0.3), 0.6, 0.5), c)
	covers.append(c)
	var l = fade_light(omni(p + Vector3(0, 2.0, 0.7), Color(1.0, 0.15, 0.1), 1.8, 6.0, false, true), 80.0)
	box_nodes[-1] = l


func begin(_retry: bool) -> void:
	main.combat = true
	main.can_dodge = true
	main.bars = true
	main.player.hunger = 45.0
	Snd.music("fight", 2.0)
	Snd.rain(true, -11.0)
	main.play_mode()
	main.hud.fade_to(0.0, 1.4)
	done = mini(main.checkpoint, 3)
	if done == 0:
		main.line("h_tower", "Вышка. Если голос идёт оттуда, я его выключу.")
		main.hud.hint("РЫВОК — уйти в момент замаха, потом БЕЙ", 7.0)
		get_tree().create_timer(6.0, false).timeout.connect(func(): if is_inside_tree(): main.line("h_hunters", "Их много. И все ищут меня."))
	for i in done:
		covers[i].rotation.y = -1.9
		box_nodes[i].light_color = Color(0.3, 1.0, 0.4)
	for r in [[Vector3(30, 0, 22), Vector3(60, 0, 20), Vector3(20, 0, 27)], [Vector3(-32, 0, 70), Vector3(-33, 0, 110), Vector3(20, 0, 86)], [Vector3(75, 0, 70), Vector3(70, 0, 104), Vector3(40, 0, 86)], [Vector3(93, 0, 52), Vector3(110, 0, 44), Vector3(76, 0, 52)]]:
		searcher(r)
	for p in [Vector3(20, 0, 62), Vector3(64, 0, 96)]:
		_pill(p)
	if done == 1:
		main.player.teleport(Vector3(55, 0, 50), PI / 2)
	elif done == 2:
		main.player.teleport(Vector3(10, 0, 88), -PI / 2)
	elif done == 3:
		main.player.teleport(Vector3(82, 0, 112), PI)
	_next_box()


func _pill(p: Vector3) -> void:
	var n = Node3D.new()
	n.position = p + Vector3(0, 0.35, 0)
	add_child(n)
	var b = BoxMesh.new()
	b.size = Vector3(0.26, 0.16, 0.12)
	mesh(b, Vector3.ZERO, glow_mat(Color(0.35, 1.0, 0.85), 2.5), n)
	var id = "pill%d" % int(p.x)
	add_spot(id, p, 1.7, "Проглотить таблетки", func():
		remove_spot(id)
		n.queue_free()
		Snd.sfx("pickup", 3.0)
		main.player.hunger = maxf(0.0, main.player.hunger - 25.0)
		main.player.health = minf(100.0, main.player.health + 40.0)
		main.line("h_pills", "Таблетки. Таблетки всё исправят."), "hold", {"need": 0.9, "y": 0.5})


func _next_box() -> void:
	if done >= 3:
		_gate_open()
		return
	main.goal("Заглуши усилители: %d из 3" % done)
	var p: Vector3 = BOXES[done]
	objective = p + Vector3(0, 1.5, 0)
	var i = done
	add_spot("cover", p + Vector3(0, 0, 0.4), 1.9, "Отогнуть щиток", _opened, "pull", {"dir": Vector2(-1, 0), "need": 1.5, "y": 1.1, "step": func(k): covers[i].rotation.y = -k * 1.9})


func _opened() -> void:
	remove_spot("cover")
	covers[done].rotation.y = -1.9
	Snd.sfx("metal_heavy", -4.0, 1.3)
	add_spot("dial", BOXES[done] + Vector3(0, 0, 0.4), 1.9, "Найти частоту", _tuned, "tune", {"need": 1.6, "y": 1.1, "keep": true})


func _tuned() -> void:
	var g = main.gen
	remove_spot("dial")
	while not await main.levers("ОТКЛЮЧИ УСИЛИТЕЛЬ", 1 + mini(done, 1), _noise):
		if g != main.gen: return
	if g != main.gen: return
	box_nodes[done].light_color = Color(0.3, 1.0, 0.4)
	done += 1
	main.save_point(done)
	Snd.sfx("sting_mid2", -4.0)
	Snd.voice3d("xv_%d" % done, self, main.player.position + Vector3(0, 2, 0), 12.0)
	if done == 1:
		await main.wait(1.6)
		if g != main.gen: return
		main.line("h_signal", "Это не музыка. Это кто-то зовёт по имени.")
		searcher([Vector3(40, 0, 60), Vector3(30, 0, 50)], true)
	elif done == 2:
		searcher([Vector3(-30, 0, 120), Vector3(0, 0, 112)], true)
		searcher([Vector3(50, 0, 84), Vector3(30, 0, 88)], true)
		await main.wait(1.4)
		if g != main.gen: return
		main.hud.phone("Лера", "Не слушай их. Слушай меня.")
	_next_box()


## Ошибся — все, кто рядом, услышали.
func _noise() -> void:
	for gh in ghouls:
		if is_instance_valid(gh) and gh.position.distance_to(main.player.position) < 45.0:
			gh.enrage()


func _gate_open() -> void:
	main.goal("Ворота открылись. Иди к вышке")
	objective = Vector3(82, 1.4, 131)
	open_gate()
	add_trigger("yardin", Rect2(70, 124, 24, 14), func():
		objective = CONSOLE + Vector3(0, 1.3, 0)
		main.goal("Пульт у здания телецентра")
		searcher([Vector3(60, 0, 150), Vector3(40, 0, 140)])
		searcher([Vector3(40, 0, 192), Vector3(60, 0, 190)])
		Snd.sfx("sting_low", 0.0))
	add_spot("tape", CONSOLE, 2.2, "Включить запись", _tape, "turn", {"need": 2.0, "y": 1.2})


func _tape() -> void:
	var g = main.gen
	remove_spot("tape")
	objective = null
	main.tape(3, "Запись третья. Если ты дошёл до вышки, послушай, что они передают. Только не закрывай уши.")
	await main.wait(6.5)
	if g != main.gen: return
	add_spot("air", CONSOLE, 2.2, "Включить эфир", _air, "tune", {"need": 2.4, "y": 1.2, "keep": true})
	main.goal("Найди их частоту")


func _air() -> void:
	var g = main.gen
	remove_spot("air")
	main.cutscene()
	for gh in ghouls:
		if is_instance_valid(gh) and gh.state != "dead":
			gh.queue_free()
	ghouls.clear()
	main.player.cam_free = true
	Snd.music("", 1.0)
	main.cam_move(CONSOLE + Vector3(3.0, 1.4, 3.0), MAST + Vector3(0, 60, 0), 3.0)
	await main.say("a_missing", "Внимание. Пропал человек. Первого ноября вышел с ночной смены и не вернулся домой. Был одет в белую толстовку. Если вы его видели, не подходите. Сообщите нам.", 1.0)
	if g != main.gen: return
	Snd.sfx("heart", 6.0)
	Hap.heart(1.0)
	await main.say("h_me", "Белая толстовка. Ночная смена. Это же я.", 0.6)
	if g != main.gen: return
	await main.say("l_hear", "Слышишь, как они тебя ищут? А нашла тебя я.", 0.5)
	if g != main.gen: return
	Snd.sfx("sting_high", 4.0)
	main.flash_light()
	main.resume_player(CONSOLE + Vector3(1.5, 0, 0), CONSOLE + Vector3(20, 0, -20))
	Snd.music("chase", 0.5)
	main.goal("ОНИ ИДУТ. БЕГИ ЗА ВОРОТА")
	main.line("h_run", "Бежать. Быстрее!")
	main.player.walk_speed = 3.6
	main.player.sprint_speed = 6.0
	objective = Vector3(82, 1.2, 108)
	for p in [Vector3(60, 0, 190), Vector3(30, 0, 150), Vector3(20, 0, 158), Vector3(100, 0, 170)]:
		searcher([p, p], true)
	add_trigger("out", Rect2(70, 98, 24, 14), _escaped)


func _escaped() -> void:
	var g = main.gen
	main.cutscene()
	objective = null
	main.player.god = true
	main.hud.phone("Лера", "Хочешь правду? В Ашане тебя снимали камеры. Первого ноября.", 6.0)
	await main.wait(5.0)
	if g == main.gen:
		main.next_chapter()


func update(delta: float) -> void:
	super(delta)
	_hiss -= delta
	if _hiss <= 0.0 and done < 3:
		_hiss = randf_range(1.2, 2.6)
		Snd.sfx3d("click", self, BOXES[done] + Vector3(0, 1.5, 0), 10.0, 45.0, randf_range(0.4, 0.8))
