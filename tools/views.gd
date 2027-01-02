extends Node
## Снимки отдельных ракурсов (в сборку не попадает).

var main
var out := "/tmp/v"
var only := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv = a.split("=")
		if kv[0] == "--out": out = kv[1]
		if kv[0] == "--only": only = kv[1]
	DirAccess.make_dir_recursive_absolute(out)
	RenderingServer.render_loop_enabled = false   # нужен --fixed-fps; частицы дождя рисуются только в отрисованных кадрах
	call_deferred("_run")


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func shot(name_: String, warm := 8) -> void:
	RenderingServer.render_loop_enabled = true
	await frames(warm)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])
	print("shot %s draws=%d tris=%dk" % [name_, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	RenderingServer.render_loop_enabled = false


func chapter(n: int, retry := true) -> void:
	main.start_chapter(n, retry)
	while main.state == "card" or main.world == null or not main.world.is_inside_tree():
		await frames(1)
	await frames(15)
	main.hud._card_t = 0.0
	main.hud.fade_to(0.0, 0.0)


func at(pos: Vector3, yaw: float, pitch := 0.0) -> void:
	main.player.position = pos
	main.player.yaw = yaw
	main.player.pitch = pitch
	main.player.cam_free = false
	main.player._apply_camera(0.0)
	await frames(4)


func look(from: Vector3, to: Vector3, fov := 72.0) -> void:
	main.player.cam_free = true
	main.player.cam.fov = fov
	main.player.cam.global_transform = Transform3D(Basis.looking_at(to - from), from)
	await frames(2)


func want(group: String) -> bool:
	return only == "" or group in only.split(",")


func _run() -> void:
	await frames(5)
	if want("menu"):
		await frames(30)
		await shot("menu")
	if want("yard"):
		await chapter(1)
		await at(Vector3(139, 0, 12), PI / 2)
		await shot("y1_start", 10)
		await at(Vector3(112, 0, 11), PI / 2)
		await shot("y2_street")
		await at(Vector3(96, 0, 60), 0.7)
		await shot("y3_park")
		await at(Vector3(40, 0, 22), 0.9)
		await shot("y4_house")
		await at(Vector3(8.5, 0, 20), 0.0)
		await shot("y5_door")
		await at(Vector3(-32, 0, 60), PI * 0.5)
		await shot("y6_private")
		await at(Vector3(80, 0, 108), PI + 0.35, 0.3)
		await shot("y7_mast")
		await look(Vector3(60, 45, 90), Vector3(20, 0, 0), 70.0)
		await shot("y8_top")
	if want("ui"):
		Save.visited = {}
		Save.chapter = 4
		Geo.fake = Vector2(52.7401, 41.4352)
		main.open_map()
		await frames(30)
		await shot("u1_map")
		main._geo_gate(8)
		await frames(40)
		await shot("u2_radar")
		Geo.fake = null
		await chapter(1)
		main.player.position = Vector3(140.3, 0, 11.4)
		main.player.yaw = 0.0
		await frames(6)
		main.hud.phone("Лера", "Ты где? Я тебя вижу из окна.")
		await frames(12)
		main.hud._sub_t = 0.0
		await shot("u3_gesture")
		main.hud.show_note("ПРОПАЛ ЧЕЛОВЕК", "1 ноября вышел с ночной смены и не вернулся домой.\n\nРост 178. Белая толстовка, тёмные джинсы.")
		await frames(5)
		await shot("u4_note")
		main.hud.note_text = ""
		main.keypad("КОД ДОМОФОНА", "4719")
		await frames(5)
		await shot("u5_code")
		main.hud.mini = {}
		main.levers("ВКЛЮЧИ СВЕТ", 2)
		await frames(30)
		await shot("u6_levers")
		main.hud.mini = {}
	if want("tower"):
		await chapter(3)
		main.state = "cutscene"
		await at(Vector3(12, 0, 12), PI * 1.15)
		await shot("t1_start", 10)
		main.hud.ui.visible = false
		await at(Vector3(83.5, 0, 89), 0.0)
		await shot("t2_box")
		await at(Vector3(76, 0, 128), PI - 0.5, 0.35)
		await shot("t3_mast")
		await at(Vector3(31, 0, 178), PI / 2)
		await shot("t4_console")
		var gh = main.world.ghouls[0]
		gh.position = Vector3(40, 0, 24)
		gh.rotation.y = -PI / 2 - 0.2
		await at(Vector3(47, 0, 25), PI / 2)
		await shot("t5_searcher")
		main.hud.ui.visible = true
	if want("store"):
		await chapter(4)
		main.state = "cutscene"
		main.hud.ui.visible = false
		var w = main.world
		await at(w.at(5, 16), -PI / 2)
		await shot("a1_lit", 10)
		w.power(false)
		await at(w.at(9, 15), 0.0)
		await shot("a2_dark")
		w.beast.visible = true
		w.beast.position = w.at(9, 12.4)
		w.beast.face(w.at(9, 15))
		await at(w.at(9, 14), 0.0)
		await shot("a3_beast", 14)
		await at(w.at(30, 13), -PI / 2 - 0.2, -0.1)
		await shot("a4_meat")
		await at(w.at(28, 18.4), PI, -0.05)
		await shot("a5_guard")
		await at(w.at(17, 4.5), -0.3)
		await shot("a6_sign")
		main.hud.ui.visible = true
	if want("rio"):
		await chapter(5)
		main.state = "cutscene"
		main.hud.ui.visible = false
		var w = main.world
		await at(w.at(13.5, 13.5), 0.0)
		await shot("b1_hall", 10)
		await at(w.at(5, 7), 0.3)
		await shot("b2_shop")
		w.dolls[0].position = w.at(13, 12)
		w.dolls[1].position = w.at(14.3, 12.3)
		w.dolls[2].position = w.at(12.2, 11.6)
		for i in 3: w.dolls[i].face(w.at(13.5, 14))
		await at(w.at(13.5, 13.4), 0.0)
		await shot("b3_dolls")
		await at(w.at(14, 13.6), PI)
		await shot("b4_lift")
		main.hud.ui.visible = true
	if want("akva"):
		await chapter(6)
		main.state = "cutscene"
		main.hud.ui.visible = false
		var w = main.world
		await at(w.at(1, 1), PI * 1.3)
		await shot("c1_gray", 10)
		await at(w.at(3, 3), -PI / 2)
		main.player.next_filter()
		await shot("c2_blue")
		main.player.next_filter()
		w.stalkers[0].position = w.at(18, 9)
		w.stalkers[0].face(w.at(18, 12))
		await at(w.at(18, 11), 0.0)
		await shot("c3_red", 10)
		main.player.next_filter()
		for i in 3:
			w._finish_paint(i)
			w.env.adjustment_saturation = [0.35, 0.7, 1.05][i]
			await frames(4)
			var q = w.mark(str(i + 1))
			await look(q + Vector3(0, 1.5, 1.35), q + Vector3(0, 1.45, 0.2))
			await shot("c%d_art" % (4 + i), 12)
		main.hud.ui.visible = true
	if want("karusel"):
		await chapter(7)
		main.state = "cutscene"
		main.hud.ui.visible = false
		var w = main.world
		await at(w.at(4, 3.6), PI)
		await shot("d1_hall", 24)
		w._apply("girl")
		w.items.man.visible = true
		await at(w.at(4, 4.4), PI)
		await shot("d2_girl")
		w._apply("poster_bad")
		await at(w.at(4.1, 6.9), PI / 2 + 0.5)
		await shot("d3_poster")
		await at(w.at(15, 10.6), 0.0)
		w.ride.rotation.y = -1.57 - 1.57
		await shot("d4_ride", 10)
		main.hud.ui.visible = true
	if want("bell"):
		await chapter(8)
		main.state = "cutscene"
		main.hud.ui.visible = false
		var w = main.world
		await at(Vector3(96, 0, 88), -PI / 2 - 0.4)
		await shot("e1_river", 10)
		await at(Vector3(14, 0, 30), 0.35, 0.12)
		await shot("e2_tower")
		await at(Vector3(4, 0, 12), 0.1, 0.25)
		await shot("e3_rope")
		await at(Vector3(-20, 0, -8), 0.3, 0.1)
		await shot("e4_cathedral")
		w.ghouls[0].position = Vector3(5, 0, 11)
		w.ghouls[0].unmask(100.0)
		w.ghouls[0].face(Vector3(4, 0, 16))
		await at(Vector3(5, 0, 14), 0.0)
		await shot("e5_human", 12)
		main.hud.ui.visible = true
	if want("climb"):
		await chapter(9)
		main.state = "cutscene"
		main.hud.ui.visible = false
		var w = main.world
		w._labels_now()
		main.player.position = Vector3(w.SX + 0.7, 0, w.SZ + 1.2)
		await at(Vector3(w.SX + 0.7, 0, w.SZ + 1.0), PI, 0.15)
		await shot("f1_up", 10)
		await at(Vector3(w.SX + 2.15, 1.5, w.SZ + 5.2), 0.15, 0.2)
		await shot("f2_floor")
		main.hud.ui.visible = true
	if only == "touch":
		await frames(20)
		await touch_test()
		get_tree().quit(0)
		return
	if want("hunt"):
		await chapter(3)
		main.state = "cutscene"
		var g = main.world.ghouls[0]
		g.position = Vector3(0.1, 0, -32.0)
		g.face(Vector3(0, 0, -36))
		g.play("Zombie_Scratch", 0.0)
		await at(Vector3(0, 0, -34.2), PI)
		main.hud.set_mode("play")
		await shot("hunt", 10)
	if want("flat"):
		await chapter(2)
		main.state = "cutscene"
		main.hud.set_mode("cutscene")
		await look(Vector3(-2.0, 1.6, 2.0), Vector3(1.5, 0.9, 5.2))
		await shot("flat_room")
		await look(Vector3(0.5, 1.6, 2.5), Vector3(-4.0, 1.1, 3.8))
		await shot("flat_bed")
		await look(Vector3(-0.6, 1.6, -1.4), Vector3(-3.0, 0.9, -4.2))
		await shot("flat_kitchen")
		await look(Vector3(3.3, 1.6, 0.4), Vector3(-2.0, 1.2, -0.3))
		await shot("flat_hall")
		await at(Vector3(2.0, 0, -3.5), 0.0)
		main.player.torch.visible = false
		main.world.ghost = main.world.actor("lera", Vector3(2.35, 0, -5.5), {})
		main.world.ghost.face(main.world.reflection.position)
		await look(Vector3(1.85, 1.6, -3.55), Vector3(2.03, 1.47, -5.2))
		await shot("flat_mirror", 12)
	if want("stairs"):
		await chapter(4)
		main.state = "cutscene"
		main.hud.set_mode("cutscene")
		var S = load("res://src/levels/stairs.gd")
		await at(S.at(5, 1), -PI / 2)
		await shot("stairs_a")
		await at(S.at(8, 3), PI / 2)
		await shot("stairs_b")
		main.boss.position = S.at(2, 5)
		main.boss.face(S.at(6, 5))
		main.boss.play("Sprint", 0.0)
		main.boss.arms.grow = 1.0
		await at(S.at(4, 5), PI / 2)
		await shot("stairs_chase", 10)
		await at(S.at(9, 11), PI)
		await shot("stairs_exit")
	if want("roof"):
		await chapter(10)
		main.state = "cutscene"
		await at(Vector3(0, 0, 6), 0.0)
		await shot("roof_a")
		main.boss.arms.grow = 1.0
		main.boss.arms.grow_speed = 1.0
		main.boss.position = Vector3(0, 0, 1.5)
		main.boss.face(Vector3(0, 0, 6))
		main.hud.set_mode("play")
		await at(Vector3(0, 0, 6), 0.0)
		await shot("roof_boss", 14)
		main.world._flash_left = 0.35
		await at(Vector3(-5, 0, 7), -0.8, -0.05)
		await shot("roof_wide", 3)
	if want("kag"):
		await chapter(10)
		main.state = "cutscene"
		main.hud.set_mode("cutscene")
		var b = main.boss
		b.arms.grow = 1.0
		b.position = Vector3(0, 0, 2.0)
		b.rotation.y = 0.0
		for an in ["Idle", "Jog_Fwd", "Crouch_Idle", "Idle_Talking"]:
			b.play(an, 0.0)
			await look(Vector3(2.3, 1.5, 2.6), Vector3(0, 1.1, 2.0), 60.0)
			await shot("k_side_" + an, 12)
		await look(Vector3(0.9, 1.7, 4.3), Vector3(0, 1.1, 2.0), 60.0)
		await shot("k_back", 4)
		await look(Vector3(0.3, 1.5, -0.8), Vector3(0, 1.1, 2.0), 60.0)
		b.arms.strike(0, Vector3(0.2, 0.1, -0.6), 1.2)
		b.arms.strike(1, Vector3(-0.2, 0.1, -0.6), 1.2)
		await shot("k_front_strike", 14)
		b.position = Vector3(0, 0, 0)
		b.face(Vector3(0, 0, 4))
		main.hud.set_mode("play")
		await at(Vector3(0, 0, 3.6), 0.0)
		main.state = "play"
		main.hud.boss_hp = 0.7
		main.player.turn_beast()
		await shot("k_beast", 22)
	if want("cred"):
		main.menu()
		await frames(70)
		await shot("menu", 4)
		main.on_button("credits")
		await frames(5)
		main.hud._credits_y = 560.0
		await shot("cred1", 3)
		main.hud._credits_y = 1150.0
		await shot("cred2", 3)
		print("MUSIC ", Snd._current, " playing=", Snd._music[Snd._active].playing)
		main.on_button("menu")
		print("MUSIC ", Snd._current)
	if want("human"):
		await chapter(10)
		main.boss.position = Vector3(0, 0, -3)
		main.hud.set_mode("play")
		await at(Vector3(0, 0, 3.4), 0.0)
		main.state = "play"
		main.boss.state = "off"
		var p = main.player
		var H = main.hud
		p.god = true
		p.turn_beast()
		# 1: короткое нажатие не должно помогать
		await tap(1, H._human_at(), true)
		await tap(1, H._human_at(), false)
		await frames(5)
		print("HUMAN tap: beast=", p.beast, " p=", snappedf(p.human_p, 0.01))
		# 2: держать палец на месте — кнопка уходит
		var fix = H._human_at()
		await tap(1, fix, true)
		var slipped = -1
		for k in 240:
			p.health = 90.0
			await frames(1)
			if not p.grip and slipped < 0 and k > 3: slipped = k
			if not p.beast: break
		print("HUMAN still finger: beast=", p.beast, " slipped at frame ", slipped)
		await shot("slip", 2)
		await tap(1, fix, false)
		await frames(90)
		# 3: вести палец за кнопкой, левой рукой идти
		var z = p.position
		await tap(0, Vector2(150, 450), true)
		await drag(0, Vector2(150, 390), Vector2(0, -60))
		await tap(1, H._human_at(), true)
		var k2 = 0
		while p.beast and k2 < 400:
			k2 += 1
			p.health = 90.0
			await drag(1, H._human_at(), Vector2.ZERO)
			if k2 == 45: await shot("hold", 2)
		print("HUMAN follow: beast=", p.beast, " events=", k2, " moved=", snappedf(z.distance_to(p.position), 0.1), " holding=", p.holding)
	if want("malls"):
		for q in [[4, [[3, 19.5, 12, 8, 1.7], [10.6, 15.6, 10.6, 2, 1.6], [17, 9, 30, 9, 1.7], [22, 19.6, 4, 16.5, 1.7]]], [5, [[13.5, 13.4, 9, 5, 2.4], [4.5, 13.5, 22, 7, 3.0], [24.5, 7, 8, 11, 2.2], [13.5, 12.5, 13.5, 4, 1.7]]], [6, [[24, 10.5, 2, 10.5, 1.7], [12, 5.5, 2, 6, 1.7], [18, 16, 20, 6, 1.7], [5, 18.6, 3.5, 19, 1.7]]], [7, [[4, 4.2, 4, 12, 1.7], [4, 10.6, 4, 4, 1.7], [13, 8.3, 13, 5, 1.7]]]]:
			main.inside = true
			await chapter(q[0])
			main.state = "cutscene"
			main.hud.set_mode("cutscene")
			if main.world.get("beast"): main.world.beast.visible = false
			await frames(20)
			var n = 0
			for v in q[1]:
				n += 1
				await look(main.world.at(v[0], v[1]) + Vector3(0, v[4], 0), main.world.at(v[2], v[3]) + Vector3(0, v[4] + (1.5 if q[0] == 5 else 0.0), 0), 75.0)
				await shot("m%d_%d" % [q[0], n], 5)
	if want("fridge"):
		await chapter(2)
		main.state = "cutscene"
		main.hud.set_mode("cutscene")
		main.player.torch.visible = false
		var w = main.world
		w.fridge_door.rotation.y = 1.8
		w.fridge_light.light_energy = 0.9
		w._fridge_fill.light_energy = 0.55
		await look(Vector3(-2.86, 1.32, -3.88), Vector3(-3.62, 0.9, -3.9), 72.0)
		await shot("fr1", 12)
		await look(Vector3(-3.05, 1.0, -3.8), Vector3(-3.6, 0.85, -3.88), 60.0)
		await shot("fr2", 4)
		main.player.torch.visible = true
		await look(Vector3(-3.05, 1.35, 0.75), Vector3(-3.6, 0.88, 0.62), 50.0)
		await shot("fr3", 6)
	if want("out"):
		for q in [[4, "a"], [5, "r"], [6, "k"], [7, "b"]]:
			await chapter(q[0])
			main.state = "cutscene"
			main.hud.set_mode("cutscene")
			await frames(20)
			var w = main.world
			await at(w.start_pos, w.start_yaw)
			await shot("o%s1" % q[1], 5)
			await look(w.P(5, 1.7, 17), w.P(0, 6.0, 0), 80.0)
			await shot("o%s2" % q[1], 5)
			await look(w.P(1, 1.6, 7), w.P(0, 1.8, 0), 75.0)
			await shot("o%s3" % q[1], 5)
	get_tree().quit(0)


func tap(id: int, pos: Vector2, down: bool) -> void:
	var e = InputEventScreenTouch.new()
	e.index = id
	e.position = pos
	e.pressed = down
	Input.parse_input_event(e)
	await frames(2)


func drag(id: int, pos: Vector2, rel: Vector2) -> void:
	var e = InputEventScreenDrag.new()
	e.index = id
	e.position = pos
	e.relative = rel
	Input.parse_input_event(e)
	await frames(2)


## Настоящие касания: карта, стик, обзор, жесты, кодовый замок, рычаги, пауза.
func touch_test() -> void:
	Save.visited = {}
	Save.chapter = 1
	for k in 11:
		Save.visited["c%d" % k] = "skip"
	var H = main.hud
	var press = func(r: Rect2) -> void:
		await tap(0, r.get_center(), true)
		await tap(0, r.get_center(), false)
	for b in H.buttons:
		if b.id == "chapters":
			await press.call(b.rect)
			break
	print("touch map: ", H.mode, " buttons=", H.buttons.size())
	for b in H.buttons:
		if b.id == "play":
			await press.call(b.rect)
			break
	while main.state != "play":
		await frames(1)
	var p = main.player
	p.god = true
	print("touch chapter ", main.chapter)
	# стик и обзор
	var from = p.position
	await tap(0, Vector2(150, 450), true)
	await drag(0, Vector2(150, 390), Vector2(0, -60))
	await frames(15)
	var yaw = p.yaw
	await tap(1, Vector2(800, 200), true)
	await drag(1, Vector2(700, 200), Vector2(-100, 0))
	await tap(1, Vector2(700, 200), false)
	await tap(0, Vector2(150, 390), false)
	print("touch walk ", snapped(from.distance_to(p.position), 0.01), " look ", snapped(p.yaw - yaw, 0.01), " stop ", p.move)
	# тянуть объявление
	p.position = Vector3(140.3, 0, 11.3)
	p.yaw = 0.0
	await frames(4)
	var f = main.focus_spot
	print("focus ", f.get("id", "-"), " ", f.get("kind", "-"))
	var h0 = Hap.log_count
	var c = H.spot_screen(f)
	await tap(2, c, true)
	for i in 12:
		await drag(2, c + Vector2(0, i * 22.0), Vector2(0, 22))
	await tap(2, c, false)
	await frames(3)
	print("pull done: note=", H.note_text != "", " haptic ticks=", Hap.log_count - h0)
	await frames(30)
	await tap(2, Vector2(600, 300), true)
	await tap(2, Vector2(600, 300), false)
	await frames(4)
	print("note closed: ", H.note_text == "", " state ", main.state)
	# каждый вид жеста на пробной точке
	for kind in ["hold", "turn", "rub", "tap", "tune"]:
		var ok = [false]
		main.play_mode()
		main.world.spots.clear()
		main.world.add_spot("t", p.position + p.dir() * 1.2, 3.0, "проба", func():
			main.world.remove_spot("t")
			ok[0] = true, kind)
		await frames(4)
		f = main.focus_spot
		c = H.spot_screen(f)
		await tap(3, c, true)
		for i in 260:
			if ok[0]:
				break
			match kind:
				"turn": await drag(3, c + Vector2(cos(i * 0.3), sin(i * 0.3)) * 60.0, Vector2(5, 5))
				"rub": await drag(3, c + Vector2((i % 2) * 50.0, 0), Vector2(50.0 if i % 2 else -50.0, 0))
				"tap":
					await tap(3, c, false)
					await tap(3, c, true)
				"tune":
					var dx = clampf((f.target - f.get("v", 0.5)) * 520.0, -20.0, 20.0)
					await drag(3, c, Vector2(dx, 0))
				_: await frames(1)
		await tap(3, c, false)
		print("gesture ", kind, ": ", ok[0])
	# отпустил раньше времени — прогресс уходит
	main.world.add_spot("t2", p.position + p.dir() * 1.2, 3.0, "проба", func(): print("WRONG"), "hold", {"need": 3.0})
	await frames(4)
	f = main.focus_spot
	await tap(3, H.spot_screen(f), true)
	await frames(20)
	var was = f.p
	await tap(3, H.spot_screen(f), false)
	await frames(20)
	print("hold released: ", snapped(was, 0.01), " -> ", snapped(f.p, 0.01))
	main.world.spots.clear()
	# замок и рычаги
	var res = []
	var run = func(): res.append(await main.keypad("КОД", "47"))
	run.call()
	await frames(3)
	for d in ["5", "5", "4", "7"]:
		for r in H._mini_rects():
			if r[0] == d:
				await press.call(r[1])
				break
	await frames(4)
	print("keypad: ", res)
	var run2 = func(): res.append(await main.levers("РЫЧАГИ", 2))
	run2.call()
	for guard in 600:
		await frames(1)
		if H.mini.is_empty():
			break
		if H.mini.show < 0.0 and not H.mini.has("done"):
			var k = H.mini.seq[H.mini.at]
			await press.call(H._mini_rects()[k][1])
	print("levers: ", res)
	# фонарь
	p.kill_torch()
	for i in 12:
		for b in H._play_buttons():
			if b[0] == "torch":
				await tap(4, b[1], true)
				await tap(4, b[1], false)
				break
	print("torch revived: ", not p.torch_dead)
	for b in H._play_buttons():
		if b[0] == "pause":
			await tap(4, b[1], true)
			await tap(4, b[1], false)
			break
	print("pause: ", H.mode)
	# радар
	get_tree().paused = false
	Save.visited.erase("c8")
	Geo.fake = Vector2(52.7350, 41.4500)
	main.start_chapter(8)
	await frames(30)
	print("geo far: ", main.state, " ", roundi(Geo.distance("bell")), " m ", Geo.side("bell"))
	Geo.fake = Vector2(52.7268, 41.4592)
	for i in 200:
		await frames(1)
		if main.state != "geo":
			break
	print("geo here: ", main.state, " visited=", Save.visited.get("c8"))
