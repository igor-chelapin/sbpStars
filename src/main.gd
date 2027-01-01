extends Node
## Главный скрипт: меню, главы, катсцены, смерть, выбор и финалы.

const Hud = preload("res://src/hud.gd")
const Player = preload("res://src/player.gd")
const Yard = preload("res://src/levels/yard.gd")
const Flat = preload("res://src/levels/flat.gd")
const Stairs = preload("res://src/levels/stairs.gd")
const Roof = preload("res://src/levels/roof.gd")

const CHAPTERS = [
	["Глава 1 · Последний автобус", "Тамбов. Ноябрь. Два часа ночи."],
	["Глава 2 · Это был сон", "Ты просыпаешься в своей квартире. Шея болит."],
	["Глава 3 · Охота", "Охотники пришли за гулем. За тобой."],
	["Глава 4 · Подъезд", "Не оглядывайся."],
	["Глава 5 · Крыша", "Пятый этаж — последний. Выше только она."],
]

const CREDITS = [
	"#ТАМБОВСКИЙ ГУЛЬ",
	"демо 0.2 · игра для своих",
	"",
	"#Сделано из открытого",
	"Движок: Godot Engine 4.8 (MIT)",
	"Персонажи: образцы VRoid Studio, pixiv (CC0)",
	"Анимации: Universal Animation Library 1 и 2, Quaternius (CC0)",
	"Текстуры: ambientCG (CC0)",
	"Звуки ужаса: Little Robot Sound Factory, CC-BY 3.0",
	"Шаги: congusbongus, CC-BY 3.0",
	"Звуки: Kenney, rubberduck, Ogrebane, psychhead_, Independent.nu (CC0)",
	"Озвучка: Piper, голоса irina и dmitri",
	"Музыка: написана для этой игры",
	"Приёмы: gamedev-skills/awesome-gamedev-agent-skills (Apache-2.0)",
	"Шрифты: Rubik Wet Paint, PT Serif, Russo One (OFL)",
	"",
	"#Спасибо за игру",
	"Не ходи ночью один.",
]

var world
var player
var hud
var boss = null
var state := "boot"
var chapter := 0
var gen := 0
var combat := false
var can_dodge := false
var bars := false
var torch_allowed := true
var menu_cam: Camera3D
var _menu_t := 0.0
var _hunger_warn := 0.0
var _kills_seen := {}
var _stop_id := 0
var _cam_tween: Tween
var _fps_t := 0.0
var _fps_n := 0
var _quality := 0
var bot: Node = null


func _ready() -> void:
	randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	hud = Hud.new()
	add_child(hud)
	hud.setup(self)
	menu()
	var args = OS.get_cmdline_user_args()
	if "--bot" in args:
		bot = load("res://tools/bot.gd").new()
		bot.main = self
		add_child(bot)
	if "--views" in args:
		var views = load("res://tools/views.gd").new()
		views.main = self
		add_child(views)


# ---------- общее ----------

func playing() -> bool:
	return state == "play" and not get_tree().paused


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func _clear() -> void:
	gen += 1
	get_tree().paused = false
	Engine.time_scale = 1.0
	boss = null
	if _cam_tween:
		_cam_tween.kill()
	for n in [world, player, menu_cam]:
		if n != null and is_instance_valid(n):
			remove_child(n)
			n.queue_free()
	world = null
	player = null
	menu_cam = null
	Snd.hush()
	Snd.danger = 0.0
	Snd.ambience("")
	combat = false
	can_dodge = false
	bars = false
	torch_allowed = true
	_kills_seen.clear()
	hud.reset()


func _add_world(w) -> void:
	world = w
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	world.main = self
	add_child(world)
	var t0 = Time.get_ticks_msec()
	world.build()
	print("build ms: ", Time.get_ticks_msec() - t0)


func _add_player() -> void:
	player = Player.new()
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.main = self
	player.world = world
	add_child(player)
	player.teleport(world.start_pos, world.start_yaw)


func get_camera_position() -> Vector3:
	var c = get_viewport().get_camera_3d()
	return c.global_position if c else Vector3.ZERO


func player_pos() -> Vector3:
	return player.position if player else (world.start_pos if world else Vector3.ZERO)


# ---------- меню ----------

func menu() -> void:
	_clear()
	state = "menu"
	chapter = 0
	var w = Yard.new()
	w.mode = "menu"
	_add_world(w)
	menu_cam = Camera3D.new()
	menu_cam.fov = 55.0
	add_child(menu_cam)
	menu_cam.current = true
	_menu_t = 0.0
	_menu_camera()
	hud.set_mode("menu")
	_menu_buttons()
	hud.fx.fade = 1.0
	hud.fade_to(0.0, 2.0)
	Snd.music("menu", 2.0)
	Snd.rain(true, -11.0)


func _menu_buttons() -> void:
	var m = hud.margins().x
	var s = hud.screen()
	hud.add_button("new", "НАЧАТЬ", Rect2(m + 36, s.y - 220, 300, 62), true)
	hud.add_button("chapters", "ГЛАВЫ", Rect2(m + 36, s.y - 144, 300, 52))
	hud.add_button("credits", "АВТОРЫ", Rect2(m + 36, s.y - 80, 300, 52))


func _menu_camera() -> void:
	var from = Vector3(-2.6 + sin(_menu_t * 0.13) * 0.5, 1.45 + sin(_menu_t * 0.21) * 0.06, 26.6 + cos(_menu_t * 0.1) * 0.4)
	menu_cam.global_transform = Transform3D(Basis.looking_at(Vector3(-4.35, 1.3, 23.4) - from), from)


func on_button(id: String) -> void:
	var s = hud.screen()
	match id:
		"new":
			start_chapter(1)
		"chapters":
			hud.set_mode("chapters")
			for i in CHAPTERS.size():
				hud.add_button("ch%d" % (i + 1), CHAPTERS[i][0], Rect2(s.x * 0.5 - 260, 140 + i * 68, 520, 56), i == 4)
			hud.add_button("back", "НАЗАД", Rect2(s.x * 0.5 - 120, 140 + 5 * 68 + 8, 240, 48))
		"back":
			hud.set_mode("menu")
			_menu_buttons()
		"credits":
			hud.set_mode("credits")
			state = "credits"
		"menu":
			menu()
		"resume":
			resume()
		"retry":
			start_chapter(chapter, true)
		"eat":
			ending(true)
		"human":
			ending(false)
		_:
			if id.begins_with("ch"):
				start_chapter(int(id.substr(2)))


func pause() -> void:
	if state != "play":
		return
	get_tree().paused = true
	var s = hud.screen()
	hud.set_mode("pause")
	hud.add_button("resume", "ПРОДОЛЖИТЬ", Rect2(s.x * 0.5 - 170, 240, 340, 62), true)
	hud.add_button("menu", "В МЕНЮ", Rect2(s.x * 0.5 - 170, 320, 340, 56))


func resume() -> void:
	get_tree().paused = false
	hud.set_mode("play")


# ---------- главы ----------

func start_chapter(n: int, retry := false) -> void:
	_clear()
	var g = gen
	chapter = n
	state = "card"
	hud.set_mode("none")
	hud.fx.fade = 1.0
	Snd.music("", 0.8)
	Snd.rain(false)
	# чёрный экран успевает нарисоваться до тяжёлой сборки уровня
	hud.card(CHAPTERS[n - 1][0], CHAPTERS[n - 1][1], 3.4 if not retry else 1.4)
	await get_tree().process_frame
	await get_tree().process_frame
	if g != gen:
		return
	match n:
		1:
			var w = Yard.new()
			w.mode = "walk"
			_add_world(w)
		2:
			_add_world(Flat.new())
		3:
			var w = Yard.new()
			w.mode = "hunt"
			_add_world(w)
		4:
			_add_world(Stairs.new())
		5:
			_add_world(Roof.new())
	_add_player()
	_apply_quality()
	if n == 1 and not retry:
		Snd.voice("n_intro")
	await wait(3.0 if not retry else 1.0)
	if g != gen:
		return
	match n:
		1: _chapter1()
		2: _chapter2()
		3: _chapter3()
		4: _chapter4()
		5: _chapter5(retry)


func _play_mode() -> void:
	state = "play"
	hud.set_mode("play")


func _chapter1() -> void:
	Snd.music("tension", 4.0)
	Snd.rain(true, -12.0)
	Snd.ambience("amb_belly", -20.0)
	_play_mode()
	hud.fade_to(0.0, 2.0)
	goal("Дойди до подъезда № 3")
	hud.hint("Левый палец — идти (до упора — бег). Правый — смотреть.", 7.0)
	line("h_bus", "Автобус ушёл. Пешком шёл.")


func _chapter2() -> void:
	Snd.ambience("amb_belly", -16.0)
	Snd.rain(true, -24.0)
	world.begin()


func _chapter3() -> void:
	combat = true
	can_dodge = true
	bars = true
	player.hunger = 45.0
	Snd.music("fight", 2.0)
	Snd.rain(true, -11.0)
	_play_mode()
	hud.fade_to(0.0, 1.2)
	world._update_goal()
	hud.hint("РЫВОК — уйти в момент замаха, потом БЕЙ", 7.0)
	thought("Она ждёт. Но сначала — они.")


func _chapter4() -> void:
	can_dodge = true
	bars = true
	player.hunger = 55.0
	player.walk_speed = 4.0
	player.sprint_speed = 5.8
	Snd.music("chase", 0.5)
	Snd.ambience("amb_hell", -16.0)
	world.begin()
	_play_mode()
	hud.fade_to(0.0, 0.8)
	goal("БЕГИ НА КРЫШУ")
	hud.hint("Тяни стик до упора — бег", 4.0)
	player.yaw = -PI / 2
	line("h_run", "Бежать. Наверх. Быстрее!")
	player.shake(0.6)


func _chapter5(retry: bool) -> void:
	combat = true
	can_dodge = true
	bars = true
	player.hunger = 50.0
	Snd.music("fight", 1.5)
	Snd.rain(true, -7.0)
	world.begin(retry)
	if retry:
		hud.fade_to(0.0, 0.8)


# ---------- помощники для сценариев ----------

func goal(text: String) -> void:
	hud.goal(text)


func thought(text: String) -> void:
	hud.thought(text, 3.6)


func line(id: String, text: String) -> float:
	var length = Snd.voice(id)
	var who = ""
	if id.begins_with("l_"):
		who = "Лера"
		var l = null
		if boss != null and is_instance_valid(boss):
			l = boss
		elif world != null and "lera" in world and world.lera != null and is_instance_valid(world.lera):
			l = world.lera
		if l:
			l.talk(length)
		if world != null and "visitor" in world and world.visitor != null and is_instance_valid(world.visitor):
			world.visitor.talk(length)
	elif id.begins_with("h_"):
		who = "Ты"
	hud.subtitle(who, text, length + 0.9)
	return length


func flash_light() -> void:
	hud.fx.flash = 0.55


func hit_stop(duration: float) -> void:
	_stop_id += 1
	var id = _stop_id
	Engine.time_scale = 0.06
	await get_tree().create_timer(duration, true, false, true).timeout
	if id == _stop_id:
		Engine.time_scale = 1.0


func cam_move(to: Vector3, look: Vector3, duration: float) -> void:
	var cam: Camera3D = player.cam
	var g = gen
	var from = cam.global_transform
	var target = Transform3D(Basis.looking_at(look - to), to)
	if _cam_tween:
		_cam_tween.kill()
	_cam_tween = create_tween()
	_cam_tween.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_cam_tween.tween_method(func(k: float):
		if g == gen and is_instance_valid(cam):
			cam.global_transform = from.interpolate_with(target, k)
	, 0.0, 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await wait(duration)


func cam_look(point: Vector3, duration: float) -> void:
	cam_move(player.cam.global_position, point, duration)


## Вернуть управление: игрок встаёт в pos и смотрит на look.
func resume_player(pos: Vector3, look: Vector3) -> void:
	var d = look - pos
	if _cam_tween:
		_cam_tween.kill()
	player.teleport(pos, atan2(-d.x, -d.z))
	hud.fx.vignette = 1.0
	_play_mode()


func use() -> void:
	if state != "play" or player == null:
		return
	var s = world.spot_near(player.position)
	if not s.is_empty():
		s.cb.call()


## Страшная морда прямо перед лицом.
func jumpscare(kind := "hunter", hold := 0.65) -> void:
	var g = gen
	var cam: Camera3D = player.cam
	var was_torch = player.torch.visible
	player.cam_free = true
	player.torch.visible = false
	hud._sub_t = 0.0
	hud._thought_t = 0.0
	var fwd = -cam.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var eye = cam.global_position
	cam.global_transform = Transform3D(Basis.looking_at(fwd).rotated(fwd, 0.2), eye)
	var style = {"red_eyes": true, "sclera": Color(0.03, 0.0, 0.0), "skin": Color(0.72, 0.68, 0.74), "cloth": Color(0.05, 0.04, 0.05), "hair": Color(0.08, 0.06, 0.07), "glow": 0.03}
	var face = world.actor(kind, Vector3.ZERO, style)
	face.wear_mask()
	face.mood("EYE_Surprised", 0.8)
	face.mood("BRW_Angry", 1.0)
	face.snap_mood()
	var bone = face.skeleton.find_bone("J_Bip_C_Head")
	var head_y: float = face.skeleton.get_bone_global_pose(bone).origin.y + 0.055
	face.rotation.y = atan2(fwd.x, fwd.z)
	var near = eye + fwd * 0.34 - Vector3(0, head_y, 0)
	face.position = near + fwd * 0.55
	var light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.5)
	light.light_energy = 0.42
	light.omni_range = 1.6
	world.add_child(light)
	light.global_position = eye + fwd * 0.1 + Vector3(0, -0.2, 0)
	create_tween().tween_property(face, "position", near, 0.09)
	cam.fov = 72.0
	Snd.sfx("m_scream", 9.0)
	Snd.sfx("sting_high", 7.0)
	Snd.sfx("sting_low", 3.0)
	player.shake(1.0)
	hud.fx.glitch = 0.55
	flash_light()
	await wait(hold)
	if g != gen:
		return
	face.queue_free()
	light.queue_free()
	player.torch.visible = was_torch
	player.cam_free = false
	hud.fx.glitch = 0.7


## Фонарик гаснет, а когда загорается — кто-то стоит вплотную.
func blackout() -> void:
	var g = gen
	Snd.music("", 0.5)
	for i in 4:
		player.torch.visible = i % 2 == 1
		Snd.sfx("click", 0.0)
		await wait(0.09 + i * 0.05)
		if g != gen:
			return
	player.torch.visible = false
	var saved: Array = []
	for l in world.lamps:
		saved.append(l.light.visible)
		l.light.visible = false
	hud.fx.fade = 0.35
	Snd.sfx("heart", 4.0)
	await wait(0.8)
	if g != gen:
		return
	Snd.sfx("heart", 6.0)
	Snd.sfx("m_breath", 4.0)
	await wait(1.0)
	if g != gen:
		return
	hud.fx.fade = 0.0
	state = "cutscene"
	hud.set_mode("cutscene")
	await jumpscare("hunter", 0.75)
	if g != gen:
		return
	hud.fx.fade = 1.0
	await wait(0.7)
	if g != gen:
		return
	for i in world.lamps.size():
		world.lamps[i].light.visible = saved[i]
	player.torch.visible = true
	hud.fade_to(0.0, 0.6)
	_play_mode()
	Snd.music("tension", 3.0)
	line("h_showed", "Показалось. Просто показалось.")


# ---------- конец первой главы ----------

func meet_cutscene() -> void:
	var g = gen
	state = "cutscene"
	hud.set_mode("cutscene")
	world.objective = null
	Snd.music("lera", 1.5)
	var lera = world.lera
	player.cam_free = true
	player.set_flash(false)
	var lamp: OmniLight3D = world.omni(Vector3(2.4, 2.1, -37.0), Color(1.0, 0.8, 0.7), 0.0, 4.5)
	create_tween().tween_property(lamp, "light_energy", 0.9, 1.5)
	await cam_move(Vector3(2.35, 1.2, -36.75), Vector3(2.82, 0.86, -38.1), 2.4)
	if g != gen: return
	lera.mood("MTH_Fun", 0.8)
	line("l_sleep", "Ты тоже не спишь?")
	await wait(2.6)
	if g != gen: return
	line("h_who", "Мы знакомы?")
	await wait(1.8)
	if g != gen: return
	lera.play("Sitting_Talking", 0.4)
	var d = line("l_floor", "Пятый этаж. Ты каждое утро проходишь мимо и не смотришь на меня.")
	await wait(d + 0.6)
	if g != gen: return
	lera.play("Sitting_Exit", 0.3)
	Snd.sfx("creak", -6.0, 1.4)
	cam_move(Vector3(2.25, 1.55, -35.8), Vector3(2.85, 1.4, -37.6), 1.4)
	await wait(1.15)
	if g != gen: return
	lera.play("Walk", 0.3, 0.75)
	create_tween().tween_property(lera, "position", Vector3(2.4, 0, -36.85), 1.5)
	lera.face(Vector3(2.25, 0, -35.8))
	await wait(1.5)
	if g != gen: return
	lera.play("Idle", 0.35)
	lera.mood("BRW_Fun", 0.8)
	cam_move(Vector3(2.28, 1.52, -35.95), Vector3(2.4, 1.46, -36.85), 0.8)
	d = line("l_look", "А сегодня посмотрел.")
	await wait(d + 0.8)
	if g != gen: return
	d = line("l_cold", "Бедный. Замёрз, наверное. Постой со мной.")
	create_tween().tween_property(lera, "position", Vector3(2.35, 0, -36.5), d)
	await wait(d + 0.5)
	if g != gen: return
	Snd.music("", 2.5)
	cam_move(Vector3(2.33, 1.47, -36.14), Vector3(2.35, 1.45, -36.5), 2.6)
	lera.mood("ALL_Joy", 0.9)   # закрывает глаза, вдыхает
	d = line("l_smell", "Как же ты пахнешь.")
	Snd.sfx("m_sniff", 2.0, 1.3)
	await wait(d + 0.4)
	if g != gen: return
	Snd.sfx("heart", 6.0)
	await wait(1.0)
	if g != gen: return
	Snd.sfx("heart", 8.0)
	await wait(1.0)
	if g != gen: return
	lera.red_eyes(true)
	lera.calm()
	lera.mood("HA_Fung1", 1.0)
	lera.mood("ALL_Angry", 0.35)
	lera.mood("MTH_Joy", 0.6)
	Snd.sfx("sting_high", 5.0)
	Snd.sfx("sting_low", 5.0)
	hud.fx.glitch = 0.7
	var arms = load("res://src/tentacles.gd").new()
	arms.position = Vector3(0, 1.12, 0.1)
	lera.add_child(arms)
	arms.setup(4, 1.2, 0.09)
	arms.grow_speed = 2.0
	Snd.sfx("bonecrack", 8.0, 0.8)
	Snd.sfx("flesh", 4.0, 0.6)
	player.shake(0.6)
	cam_move(Vector3(2.25, 1.5, -35.6), Vector3(2.35, 1.45, -36.5), 0.5)
	await wait(1.0)
	if g != gen: return
	d = line("l_hurt", "Не бойся. Больно только сначала.")
	cam_move(Vector3(2.3, 1.46, -35.85), Vector3(2.35, 1.46, -36.5), d)
	await wait(d + 0.4)
	if g != gen: return
	# бросок
	for i in 4:
		arms.strike(i, player.cam.global_position + Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.2), 0.3), 0.6)
	lera.mood("MTH_A", 0.5)
	create_tween().tween_property(lera, "position", Vector3(2.34, 0.02, -36.12), 0.14)
	Snd.sfx("m_scream", 9.0, 1.15)
	Snd.sfx("whoosh", 8.0)
	await wait(0.22)
	if g != gen: return
	Snd.sfx("flesh", 9.0)
	Snd.sfx("bonecrack", 8.0)
	Snd.sfx("breath_heavy", 8.0)
	player.shake(1.0)
	hud.fx.blood = 1.0
	hud.fx.glitch = 1.0
	cam_move(Vector3(2.15, 0.9, -35.6), Vector3(2.5, 1.9, -36.5), 0.35)
	await wait(0.4)
	if g != gen: return
	hud.fx.blood = 1.0
	hud.fade_to(1.0, 0.5)
	Snd.sfx("slam", 6.0, 0.6)
	await wait(1.8)
	if g != gen: return
	start_chapter(2)


# ---------- бой, смерть, финал ----------

func boss_phase(n: int) -> void:
	if world.has_method("summon"):
		world.summon(1 if n == 2 else 2)
	player.health = minf(100.0, player.health + 30.0)
	hud.hint("Она зовёт своих!", 3.0)


func boss_defeated() -> void:
	var g = gen
	state = "cutscene"
	hud.set_mode("cutscene")
	hud.boss_hp = -1.0
	goal("")
	for gh in world.ghouls.duplicate():
		if is_instance_valid(gh):
			gh.take_hit(999.0, player.position)
	Snd.music("lera", 2.5)
	Snd.danger = 0.0
	var l = boss
	await wait(0.9)
	if g != gen: return
	l.arms.grow_speed = 0.0
	create_tween().tween_property(l.arms, "grow", 0.0, 1.5)
	l.red_eyes(false)
	l.calm()
	l.mood("ALL_Sorrow", 1.0)
	l.play("Crouch_Idle", 0.9)
	player.cam_free = true
	var front = l.position + l.forward() * 1.35
	if world.blocked(front.x, front.z, 0.2):
		l.face(Vector3.ZERO)
		front = l.position + l.forward() * 1.35
	await cam_move(Vector3(front.x, 1.25, front.z), l.position + Vector3(0, 0.75, 0), 1.6)
	if g != gen: return
	# присаживаемся к ней и заглядываем в лицо снизу
	var hp: Vector3 = l.head_position()
	var low: Vector3 = hp + l.forward() * 0.62
	await cam_move(Vector3(low.x, maxf(0.35, hp.y - 0.42), low.z), hp, 1.3)
	if g != gen: return
	l.red_eyes(true)
	var d = line("l_end", "Ну же. Ты ведь так хочешь есть.")
	await wait(d + 0.8)
	if g != gen: return
	state = "choice"
	hud.set_mode("choice")
	var s = hud.screen()
	hud.add_button("eat", "СЪЕСТЬ ЕЁ", Rect2(s.x * 0.5 - 430, s.y - 150, 380, 74), true)
	hud.add_button("human", "ОСТАТЬСЯ ЧЕЛОВЕКОМ", Rect2(s.x * 0.5 + 50, s.y - 150, 380, 74))
	Snd.danger = 0.35


func ending(eat: bool) -> void:
	var g = gen
	state = "ending"
	hud.set_mode("none")
	Snd.danger = 0.0
	var l = boss
	if eat:
		player.humanity = 0.0
		cam_move(l.position + Vector3(0, 0.95, 0) + l.forward() * 0.35, l.position + Vector3(0, 0.85, 0), 0.45)
		await wait(0.45)
		if g != gen: return
		Snd.sfx("flesh", 10.0)
		Snd.sfx("bonecrack", 9.0)
		Snd.sfx("m_roar", 8.0, 0.65)
		hud.fx.blood = 1.0
		hud.fx.glitch = 1.0
		hud.fx.hunger = 1.0
		hud.fade_to(1.0, 0.9)
		await wait(1.6)
		if g != gen: return
		Snd.music("ending", 1.0)
		hud.card("КОНЦОВКА: ГОЛОДНЫЙ", "Ты больше не голоден. И больше не человек. Утром кто-то на первом этаже спросит: ты тоже не спишь?", 8.0)
		await wait(8.5)
	else:
		var d = line("h_no", "Нет. Я не буду.")
		await wait(d + 0.6)
		if g != gen: return
		l.mood("ALL_Surprised", 0.7)
		l.red_eyes(false)
		await cam_move(player.cam.global_position + Vector3(0, 0.4, 0), l.position + Vector3(0, 2.5, -6), 2.4)
		if g != gen: return
		d = line("h_human", "Я человек. Я человек. Я человек.")
		Snd.music("ending", 2.0)
		Snd.rain(false)
		world.env.ambient_light_color = Color(0.9, 0.62, 0.45)
		create_tween().tween_property(world.env, "ambient_light_energy", 1.4, 3.5)
		create_tween().tween_property(world.env, "fog_light_color", Color(0.45, 0.25, 0.18), 3.5)
		await wait(d + 1.2)
		if g != gen: return
		hud.fade_to(1.0, 2.0)
		await wait(2.2)
		if g != gen: return
		hud.card("КОНЦОВКА: ЧЕЛОВЕК", "Рассвет. Ты впервые за ночь сам выбрал, кем быть. Но в окне на пятом этаже всё ещё горит свет.", 8.0)
		await wait(8.5)
	if g != gen: return
	Snd.sfx("sting_high", 4.0)
	Snd.sfx("m_scream", 2.0, 1.2)
	await wait(0.2)
	if g != gen: return
	state = "credits"
	hud.set_mode("credits")


func die() -> void:
	if state == "dead":
		return
	var g = gen
	state = "dead"
	hud.set_mode("cutscene")
	Snd.music("", 0.6)
	Snd.danger = 0.0
	Snd.sfx("bonecrack", 8.0)
	Snd.sfx("m_roar", 6.0, 0.8)
	player.cam_free = true
	var cam = player.cam
	var tw = create_tween()
	tw.tween_property(cam, "position", cam.position + Vector3(0, -1.25, 0), 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(cam, "rotation:z", 0.9, 0.7)
	hud.fx.blood = 1.0
	await wait(1.2)
	if g != gen: return
	var s = hud.screen()
	hud.set_mode("dead")
	hud.add_button("retry", "ЕЩЁ РАЗ", Rect2(s.x * 0.5 - 170, 320, 340, 66), true)
	hud.add_button("menu", "В МЕНЮ", Rect2(s.x * 0.5 - 170, 406, 340, 56))


# ---------- кадр ----------

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_tune_quality(delta)
	if state == "menu" or (state == "credits" and menu_cam != null):
		_menu_t += delta
		if menu_cam:
			_menu_camera()
		return
	if world == null or player == null:
		return
	var danger = 0.0
	if state == "play":
		player.update(delta)
		world.check_triggers(player.position)
		for gh in world.ghouls:
			if is_instance_valid(gh):
				danger = maxf(danger, gh.awareness())
				if gh.state == "dead" and not _kills_seen.has(gh.get_instance_id()):
					_kills_seen[gh.get_instance_id()] = true
					player.hunger = minf(100.0, player.hunger + 7.0)
					player.health = minf(100.0, player.health + 8.0)
		if boss != null and is_instance_valid(boss):
			var d = player.position.distance_to(boss.position)
			if boss.chase:
				danger = maxf(danger, clampf(1.2 - d / 14.0, 0.25, 1.0))
			else:
				hud.boss_hp = boss.hp / boss.max_hp if boss.state != "dead" else -1.0
				danger = maxf(danger, clampf(0.8 - player.health / 160.0, 0.0, 0.8))
		if bars and combat:
			_hunger_tick(delta)
		if bars:
			danger = maxf(danger, clampf((40.0 - player.health) / 40.0, 0.0, 1.0))
		Snd.danger = danger
	elif state != "choice":
		Snd.danger = 0.0
	if world.has_method("update"):
		world.update(delta)


func _hunger_tick(delta: float) -> void:
	if not player.holding:
		player.hunger = minf(100.0, player.hunger + 0.9 * delta)
	_hunger_warn -= delta
	if player.hunger >= 99.5:
		player.humanity = maxf(0.0, player.humanity - 4.0 * delta)
		player.health = maxf(1.0, player.health - 2.0 * delta)
		if _hunger_warn <= 0.0:
			_hunger_warn = 5.0
			thought("ЕШЬ. ЕШЬ. ЕШЬ.")
			hud.fx.glitch = 0.6
			Snd.sfx("m_growl", 4.0, 0.6)


## Если телефон не тянет, шаг за шагом снижаем чёткость и тени.
func _tune_quality(delta: float) -> void:
	if not OS.has_feature("mobile") or state != "play" or Engine.time_scale < 0.9:
		return
	_fps_t += delta
	_fps_n += 1
	if _fps_t < 4.0:
		return
	var fps = _fps_n / _fps_t
	_fps_t = 0.0
	_fps_n = 0
	if fps > 42.0 or _quality >= 3:
		return
	_quality += 1
	get_viewport().scaling_3d_scale = [0.75, 0.62, 0.55, 0.48][_quality]
	_apply_quality()


func _apply_quality() -> void:
	if _quality < 2 or world == null:
		return
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	for l in world.find_children("*", "OmniLight3D", true, false):
		l.shadow_enabled = false
