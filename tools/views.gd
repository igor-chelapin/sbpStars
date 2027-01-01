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
	print("shot ", name_)
	RenderingServer.render_loop_enabled = false


func chapter(n: int, retry := true) -> void:
	main.start_chapter(n, retry)
	while main.state == "card" or main.world == null:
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
		await at(Vector3(0, 0, 31), 0.0)
		await shot("yard_a")
		await at(Vector3(0, 0, 14), 0.25)
		await shot("yard_b")
		await at(Vector3(-1, 0, -18), 0.0)
		await shot("yard_c")
		await at(Vector3(0, 0, -30), 0.0)
		await shot("yard_door")
		main.player.torch.visible = false
		main.world.omni(Vector3(2.4, 2.1, -35.6), Color(1.0, 0.8, 0.7), 0.9, 4.5)
		await look(Vector3(2.4, 1.35, -36.4), Vector3(2.9, 1.05, -38.1))
		await shot("lera_bench")
		await look(Vector3(4.9, 1.2, -36.9), Vector3(2.9, 0.8, -38.1))
		await shot("lera_side")
		var l = main.world.lera
		l.play("Idle", 0.0)
		l.position = Vector3(2.35, 0, -36.5)
		l.face(Vector3(2.35, 0, -35.0))
		l.mood("ALL_Joy", 0.7)
		await look(Vector3(2.33, 1.46, -35.9), Vector3(2.35, 1.45, -36.5))
		await shot("lera_face", 20)
		l.red_eyes(true)
		l.calm()
		l.mood("HA_Fung1", 1.0)
		l.mood("ALL_Angry", 0.35)
		l.mood("MTH_Joy", 0.6)
		await shot("lera_evil", 20)
		await look(Vector3(2.33, 1.46, -36.05), Vector3(2.35, 1.45, -36.5))
		main.hud.ui.visible = false
		await shot("lera_close", 12)
		l.calm()
		l.mood("MTH_A", 1.0)
		l.mood("ALL_Surprised", 1.0)
		l.mood("HA_Fung1", 1.0)
		await shot("lera_scream", 20)
		main.hud.ui.visible = true
		await look(Vector3(1.2, 1.3, -34.4), Vector3(2.35, 1.0, -36.5))
		await shot("lera_full", 10)
	if want("scare"):
		await chapter(1)
		await at(Vector3(0, 0, -10), 0.0)
		main.state = "cutscene"
		main.jumpscare("hunter", 30.0)
		await frames(8)
		await shot("scare", 3)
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
		await chapter(5)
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


## Настоящие касания: меню, стик, обзор, кнопки, пауза.
func touch_test() -> void:
	var b = main.hud.buttons[1].rect.get_center()
	await tap(0, b, true)
	await tap(0, b, false)
	print("touch chapters menu: ", main.hud.mode)
	b = main.hud.buttons[2].rect.get_center()
	await tap(0, b, true)
	await tap(0, b, false)
	while main.state != "play":
		await frames(1)
	print("touch chapter: ", main.chapter)
	var p = main.player
	p.god = true
	var from = p.position
	await tap(0, Vector2(150, 450), true)
	await drag(0, Vector2(150, 390), Vector2(0, -60))
	await frames(20)
	print("touch walk: ", snapped(from.distance_to(p.position), 0.01), " sprint=", p.sprinting)
	from = p.position
	await drag(0, Vector2(150, 320), Vector2(0, -70))
	await frames(20)
	print("touch run: ", snapped(from.distance_to(p.position), 0.01), " sprint=", p.sprinting)
	var yaw = p.yaw
	await tap(1, Vector2(800, 300), true)
	await drag(1, Vector2(700, 300), Vector2(-100, 0))
	print("touch look: ", snapped(p.yaw - yaw, 0.01), " still moving=", p.move)
	await tap(1, Vector2(700, 300), false)
	await tap(0, Vector2(150, 320), false)
	print("touch stop: ", p.move)
	for item in main.hud._play_buttons():
		print("button ", item[0], " ", item[1])
	var at_ = {}
	for item in main.hud._play_buttons():
		at_[item[0]] = item[1]
	await tap(2, at_["attack"], true)
	await tap(2, at_["attack"], false)
	print("touch attack combo=", p.combo)
	from = p.position
	await tap(2, at_["dodge"], true)
	await tap(2, at_["dodge"], false)
	await frames(8)
	print("touch dodge: ", snapped(from.distance_to(p.position), 0.01))
	await tap(3, at_["human"], true)
	await frames(5)
	print("touch human: ", p.holding)
	await tap(3, at_["human"], false)
	await tap(4, at_["pause"], true)
	await tap(4, at_["pause"], false)
	print("touch pause: ", main.hud.mode, " ", get_tree().paused)
	b = main.hud.buttons[0].rect.get_center()
	await tap(4, b, true)
	await tap(4, b, false)
	print("touch resume: ", main.hud.mode, " ", get_tree().paused)
