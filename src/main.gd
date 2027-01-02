extends Node
## Главный скрипт: меню, главы, катсцены, смерть, выбор и финалы.

const Hud = preload("res://src/hud.gd")
const Player = preload("res://src/player.gd")
const LEVELS = [
	"yard", "flat", "tower", "store", "mannequins", "colors", "carousel", "belltower", "stairs", "roof",
]

# название, подзаголовок, место в Тамбове
const CHAPTERS = [
	["Последний автобус", "Тамбов. Ноябрь. Два часа ночи.", "home"],
	["Это был сон", "Ты просыпаешься в своей квартире. Шея болит.", "home"],
	["Вышка", "Триста шестьдесят метров железа. И все они говорят о тебе.", "tower"],
	["Голод", "Магазин закрыт. Но кто-то ходит между полками.", "ashan"],
	["Манекены", "Они двигаются, когда ты не смотришь.", "rio"],
	["Цвет", "Посвети иначе, и увидишь, как было на самом деле.", "akva"],
	["Карусель", "Этот магазин закрыли много лет назад.", "karusel"],
	["Звон", "Она не любит этот звук.", "bell"],
	["Пятый этаж", "В твоём доме четыре этажа.", "home"],
	["Крыша", "Выше только она.", "home"],
]

# главы в торговых центрах начинаются на улице
const OUTSIDE = {4: "ashan", 5: "rio", 6: "akva", 7: "karusel"}

const CREDITS = [
	"#ТАМБОВСКИЙ ГУЛЬ",
	"версия 0.3 · игра для своих",
	"",
	"#Авторы",
	"CHELYAP: идея, сюжет, голос героя",
	"Claude (Anthropic): код, сборка, сценарий",
	"",
	"#Тамбов",
	"Дома и улицы: © участники OpenStreetMap (ODbL)",
	"",
	"#Голоса",
	"Герой: голос автора, синтез Chatterbox Multilingual",
	"Лера, объявления и люди: Silero TTS v5 (CC BY-NC)",
	"",
	"#Сделано из открытого",
	"Движок: Godot Engine 4.8 (MIT)",
	"Персонажи: образцы VRoid Studio, pixiv (CC0)",
	"Анимации: Universal Animation Library 1 и 2, Quaternius (CC0)",
	"Текстуры: ambientCG (CC0)",
	"Еда в холодильнике: Poly Haven (CC0)",
	"Звуки ужаса: Little Robot Sound Factory, CC-BY 3.0",
	"Шаги: congusbongus, CC-BY 3.0",
	"Звуки: Kenney, rubberduck, Ogrebane, psychhead_, Independent.nu (CC0)",
	"Музыка в игре: написана для неё",
	"В концовке и титрах: «Unravel», TK from Ling tosite sigure",
	"Приёмы: gamedev-skills/awesome-gamedev-agent-skills (Apache-2.0)",
	"Шрифты: Rubik Wet Paint, PT Serif, Russo One (OFL)",
	"",
	"#Спасибо за игру",
	"Не ходи ночью один.",
]

signal torch_revived

var world
var player
var hud
var boss = null
var state := "boot"
var chapter := 0
var gen := 0
var combat := false
var filters := false
var can_throw := false
var focus_spot := {}           # место перед игроком, с которым можно что-то сделать
var roof_deaths := 0
var inside := false             # уже вошёл в торговый центр с улицы
var checkpoint := 0            # откуда продолжать главу после смерти
var map_place := ""
var map_pick := 0
var map_bounds := {}
var geo_place := ""
var geo_next := 0
var _geo_t := 0.0
var _geo_pulse := 0.0
var _note_open := false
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
	map_bounds = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/city.json"))
	menu()
	var args = OS.get_cmdline_user_args()
	if "--bot" in args:
		bot = load("res://tools/bot.gd").new()
		bot.main = self
		add_child(bot)
	if "--probe" in args:
		var pr = load("res://tools/probe.gd").new()
		pr.main = self
		add_child(pr)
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
	filters = false
	can_throw = false
	focus_spot = {}
	_note_open = false
	hud.forced = {}
	hud.note_text = ""
	Geo.stop()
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
	hud.shake_hint(0.0)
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
	checkpoint = 0
	var w = load("res://src/levels/yard.gd").new()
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
	var more = Save.chapter > 1
	hud.add_button("go", "ПРОДОЛЖИТЬ: ГЛ. %d" % mini(Save.last(), CHAPTERS.size()) if more else "НАЧАТЬ", Rect2(m + 36, s.y - 232, 330, 62), true)
	hud.add_button("chapters", "КАРТА ТАМБОВА", Rect2(m + 36, s.y - 156, 330, 52))
	if more:
		hud.add_button("new", "СНАЧАЛА", Rect2(m + 36, s.y - 90, 158, 48))
		hud.add_button("credits", "АВТОРЫ", Rect2(m + 208, s.y - 90, 158, 48))
	else:
		hud.add_button("credits", "АВТОРЫ", Rect2(m + 36, s.y - 90, 330, 48))


func _menu_camera() -> void:
	var c: Vector3 = world.cut
	var from = c + Vector3(-1.5 + sin(_menu_t * 0.13) * 0.5, 1.45 + sin(_menu_t * 0.21) * 0.06, -33.2 + cos(_menu_t * 0.1) * 0.4)
	menu_cam.global_transform = Transform3D(Basis.looking_at(c + Vector3(0.1, 1.75, -38.0) - from), from)


## Карта города: главы слева, места справа.
func open_map() -> void:
	hud.set_mode("chapters")
	if map_pick == 0:
		map_pick = mini(Save.last(), CHAPTERS.size())
	map_place = CHAPTERS[map_pick - 1][2]
	Geo.start()
	var s = hud.screen()
	var m = hud.margins().x
	for i in CHAPTERS.size():
		var open = i < Save.chapter
		var t = "%d. %s" % [i + 1, CHAPTERS[i][0] if open else "???"]
		hud.add_button("pick%d" % (i + 1), t, Rect2(m + 4, 64 + i * 43, s.x * 0.5 - m - 20, 38), i + 1 == map_pick)
	hud.add_button("play", "ИГРАТЬ", Rect2(m + 4, s.y - 86, 200, 54), true)
	hud.add_button("back", "НАЗАД", Rect2(m + 216, s.y - 86, 130, 54))
	if Save.chapter < CHAPTERS.size():
		hud.add_button("unlock", "ОТКРЫТЬ ВСЕ", Rect2(m + 358, s.y - 86, 190, 54))


func on_button(id: String) -> void:
	match id:
		"go":
			start_chapter(mini(Save.last(), CHAPTERS.size()))
		"new":
			# первое нажатие только спрашивает
			for b in hud.buttons:
				if b.id == "new" and b.label != "СТЕРЕТЬ?":
					b.label = "СТЕРЕТЬ?"
					hud.hint("Весь прогресс сотрётся, главы закроются. Нажми ещё раз.", 4.0)
					return
			roof_deaths = 0
			map_pick = 0
			Save.new_game()
			start_chapter(1)
		"chapters":
			open_map()
		"play":
			Save.cp = 0          # с карты глава начинается заново
			start_chapter(map_pick)
		"unlock":
			Save.reach(CHAPTERS.size())
			open_map()
		"back":
			Geo.stop()
			hud.set_mode("menu")
			_menu_buttons()
		"credits":
			hud.set_mode("credits")
			state = "credits"
			Snd.finale(1.0)
		"menu":
			menu()
		"resume":
			resume()
		"haptics":
			Save.haptics = not Save.haptics
			Save.store()
			Hap.heavy()
			get_tree().paused = false
			pause()
		"retry":
			start_chapter(chapter, true)
		"geo_skip":
			Save.visited["c%d" % geo_next] = "skip"
			Save.store()
			start_chapter(geo_next)
		"geo_back":
			menu()
		"eat", "human", "sorry":
			ending(id)
		_:
			if id.begins_with("pick"):
				var n = int(id.substr(4))
				if n <= Save.chapter:
					map_pick = n
				open_map()


func pause() -> void:
	if state != "play":
		return
	get_tree().paused = true
	var s = hud.screen()
	hud.set_mode("pause")
	hud.add_button("resume", "ПРОДОЛЖИТЬ", Rect2(s.x * 0.5 - 170, 240, 340, 62), true)
	hud.add_button("menu", "В МЕНЮ", Rect2(s.x * 0.5 - 170, 320, 340, 56))
	hud.add_button("haptics", "ВИБРАЦИЯ: " + ("ВКЛ" if Save.haptics else "ВЫКЛ"), Rect2(s.x * 0.5 - 170, 394, 340, 48))


func resume() -> void:
	get_tree().paused = false
	hud.set_mode("play")


# ---------- главы ----------

## Глава ждёт игрока на настоящем месте.
func _geo_gate(n: int) -> bool:
	if Save.visited.has("c%d" % n) or Geo.places.is_empty():
		return false
	_clear()
	state = "geo"
	geo_next = n
	geo_place = CHAPTERS[n - 1][2]
	_geo_t = 0.0
	Geo.start()
	hud.set_mode("geo")
	var m = hud.margins().x
	var s = hud.screen()
	hud.add_button("geo_skip", "Я НЕ МОГУ ПРИЙТИ", Rect2(m + 6, s.y - 96, 300, 54))
	hud.add_button("geo_back", "В МЕНЮ", Rect2(m + 320, s.y - 96, 170, 54))
	hud.fx.fade = 0.0
	Snd.music("lera", 2.0)
	return true


func _geo_step(delta: float) -> void:
	var d = Geo.distance(geo_place)
	if d == INF:
		return
	if Geo.here(geo_place):
		_geo_t += delta
		if _geo_t > 2.0:
			Save.visited["c%d" % geo_next] = "real"
			Save.store()
			Hap.scare()
			Snd.sfx("sting_low", 2.0)
			start_chapter(geo_next)
		return
	_geo_t = 0.0
	_geo_pulse -= delta
	if _geo_pulse <= 0.0 and d < 3000.0:
		var k = clampf(1.0 - d / 1500.0, 0.0, 1.0)
		_geo_pulse = lerpf(4.0, 0.7, k)
		Hap.heart(k)
		if d < 1500.0:
			Snd.sfx("heart", lerpf(-18.0, 0.0, k))


func start_chapter(n: int, retry := false) -> void:
	if not retry:
		checkpoint = Save.cp if Save.cp_ch == n else 0
		Save.cp = checkpoint
		Save.cp_ch = n
		Save.reach(n)
		if _geo_gate(n):
			return
	_clear()
	var g = gen
	var entered = inside
	inside = false
	chapter = n
	state = "card"
	hud.set_mode("none")
	hud.fx.fade = 1.0
	Snd.music("", 0.8)
	Snd.rain(false)
	if not entered:
		hud.card("Глава %d · %s" % [n, CHAPTERS[n - 1][0]], CHAPTERS[n - 1][1], 3.6 if not retry else 1.6)
	# чёрный экран успевает нарисоваться до тяжёлой сборки уровня
	await get_tree().process_frame
	await get_tree().process_frame
	if g != gen:
		return
	if not ResourceLoader.exists("res://src/levels/%s.gd" % LEVELS[n - 1]):
		hud.card("ПРОДОЛЖЕНИЕ СЛЕДУЕТ", "Эта глава ещё делается.", 4.0)
		await wait(4.5)
		if g == gen:
			menu()
		return
	if OUTSIDE.has(n) and checkpoint == 0 and not entered:
		var w = load("res://src/levels/outside.gd").new()
		w.place = OUTSIDE[n]
		_add_world(w)
	else:
		_add_world(load("res://src/levels/%s.gd" % LEVELS[n - 1]).new())
	_add_player()
	_apply_quality()
	if n == 1 and not retry and checkpoint == 0:
		Snd.voice("n_intro")
	await wait(0.3 if entered else (3.2 if not retry else 1.2))
	if g != gen:
		return
	world.begin(retry)


## Глава пройдена: дальше следующая.
func next_chapter() -> void:
	var g = gen
	state = "cutscene"
	hud.set_mode("cutscene")
	hud.fade_to(1.0, 1.0)
	Snd.music("", 1.5)
	await wait(1.4)
	if g == gen:
		start_chapter(chapter + 1)


func play_mode() -> void:
	state = "play"
	hud.set_mode("play")


func cutscene() -> void:
	state = "cutscene"
	hud.set_mode("cutscene")


## Запомнить место: после смерти начнём отсюда.
## С улицы внутрь торгового центра.
func go_inside() -> void:
	inside = true
	start_chapter(chapter, true)


func save_point(n: int) -> void:
	if n > checkpoint:
		checkpoint = n
		Save.cp = n
		Save.cp_ch = chapter
		Save.store()
		if player:
			player.health = 100.0
		hud.hint("Запомнил", 1.5)


# ---------- помощники для сценариев ----------

func goal(text: String) -> void:
	hud.goal(text)


func thought(text: String) -> void:
	hud.thought(text, 3.6)


## Реплика и ожидание, пока она договорит.
func say(id: String, text: String, gap := 0.5) -> void:
	await wait(line(id, text) + gap)


## Найденная запись с собственным голосом.
func tape(n: int, text: String) -> void:
	Save.tapes["t%d" % n] = true
	Save.store()
	Snd.sfx("click", 4.0, 0.7)
	Hap.tap()
	line("r_%d" % n if n < 9 else "r_call", text)
	hud.hint("Запись %d из 8" % n, 4.0)


## Записка во весь экран: закрывается касанием.
func note(title: String, text: String) -> void:
	var g = gen
	var was = state
	cutscene()
	Snd.sfx("pickup", -2.0, 0.7)
	hud.show_note(title, text)
	while hud.note_text != "" and g == gen:
		await get_tree().process_frame
	if g == gen and was == "play":
		play_mode()


## Жест посреди сцены. Возвращает, успел ли игрок.
func gesture(kind: String, text: String, label: String, seconds: float, need: float, opts := {}) -> bool:
	var g = gen
	var spot = {"id": "forced", "pos": Vector3.ZERO, "y": 0.0, "kind": kind, "label": label, "p": 0.0, "need": need, "forced": true,
		"step": opts.get("step", Callable()), "dir": opts.get("dir", Vector2(1, 0)), "target": randf_range(0.15, 0.85), "keep": opts.get("keep", false)}
	hud.gest = {}
	hud.forced = {"spot": spot, "time": seconds, "left": seconds, "text": text}
	while g == gen and not hud.forced.is_empty() and not hud.forced.get("done", false):
		await get_tree().process_frame
	if g != gen:
		return false
	var ok = not hud.forced.get("fail", false)
	hud.forced = {}
	return ok


## Кодовый замок. Вернёт true, если код верный.
func keypad(title: String, code: String, wrong := Callable()) -> bool:
	return await _mini({"kind": "code", "title": title, "code": code, "typed": ""}, wrong)


## Повторить порядок рычагов (раундов: rounds).
func levers(title: String, rounds := 2, wrong := Callable()) -> bool:
	return await _mini({"kind": "simon", "title": title, "seq": [], "at": 0, "round": 0, "rounds": rounds, "show": 0.0}, wrong)


func _mini(m: Dictionary, wrong: Callable) -> bool:
	var g = gen
	if wrong.is_valid():
		m["wrong"] = wrong
	hud._release_all()
	hud.mini = m
	if m.kind == "simon":
		hud._simon_next()
	while g == gen and not hud.mini.is_empty() and not hud.mini.has("done"):
		if state == "dead":
			hud.mini = {}
			return false
		await get_tree().process_frame
	if g != gen:
		return false
	var ok = hud.mini.get("done", "no") == "yes"
	hud.mini = {}
	return ok


func finish_spot(s: Dictionary) -> void:
	s.p = 0.0
	focus_spot = {}
	s.cb.call()


func _find_focus() -> void:
	if not hud.gest.is_empty():
		return
	focus_spot = {}
	if state != "play" or player == null or world == null:
		return
	var best = INF
	for s in world.spots:
		if not s.on:
			continue
		var v = Vector3(s.pos.x - player.position.x, 0, s.pos.z - player.position.z)
		var d = v.length()
		if d < s.r and d < best and (d < 0.7 or player.dir().dot(v / d) > 0.25):
			best = d
			focus_spot = s


func line(id: String, text: String) -> float:
	var length = Snd.voice(id)
	var who = ""
	if id.begins_with("l_"):
		who = "Лера"
		var l = null
		if boss != null and is_instance_valid(boss) and boss.has_method("talk"):
			l = boss
		elif world != null and "lera" in world and world.lera != null and is_instance_valid(world.lera):
			l = world.lera
		if l:
			l.talk(length)
		if world != null and "visitor" in world and world.visitor != null and is_instance_valid(world.visitor):
			world.visitor.talk(length)
	elif id.begins_with("h_"):
		who = "Ты"
	elif id.begins_with("r_"):
		who = "Запись"
	elif id.begins_with("a_"):
		who = "Громкоговоритель"
	elif id.begins_with("v_"):
		who = "Люди с фонарями"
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
	play_mode()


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


## Фонарь гаснет. Потряс телефон, он загорелся, а перед тобой лицо.
func blackout(then := "h_showed", text := "Показалось. Просто показалось.") -> void:
	var g = gen
	Snd.music("", 0.5)
	for i in 4:
		player.torch.visible = i % 2 == 1
		Snd.sfx("click", 0.0)
		await wait(0.09 + i * 0.05)
		if g != gen: return
	player.kill_torch()
	line("h_torch", "Ну давай же. Только не сейчас.")
	if "lamps" in world:
		for l in world.lamps:
			l.light.visible = false
	Snd.danger = 0.5
	await torch_revived
	if g != gen: return
	cutscene()
	await jumpscare("hunter", 0.75)
	if g != gen: return
	hud.fx.fade = 1.0
	await wait(0.7)
	if g != gen: return
	if "lamps" in world:
		for l in world.lamps:
			l.light.visible = true
	player.torch.visible = true
	hud.fade_to(0.0, 0.6)
	play_mode()
	Snd.music("tension", 3.0)
	line(then, text)


# ---------- конец первой главы ----------

## Точка сцены у подъезда: старые координаты двора переводим к настоящему подъезду.
func at(x: float, y: float, z: float) -> Vector3:
	return world.cut + Vector3(x, y, z)


func meet_cutscene() -> void:
	var g = gen
	state = "cutscene"
	hud.set_mode("cutscene")
	world.objective = null
	Snd.music("lera", 1.5)
	var lera = world.lera
	player.cam_free = true
	player.set_flash(false)
	var lamp: OmniLight3D = world.omni(at(2.4, 2.1, -37.0), Color(1.0, 0.8, 0.7), 0.0, 4.5)
	create_tween().tween_property(lamp, "light_energy", 0.9, 1.5)
	await cam_move(at(2.35, 1.2, -36.75), at(2.82, 0.86, -38.1), 2.4)
	if g != gen: return
	lera.mood("MTH_Fun", 0.8)
	line("l_sleep", "Ты тоже не спишь?")
	await wait(2.6)
	if g != gen: return
	line("h_who", "Мы знакомы?")
	await wait(1.8)
	if g != gen: return
	lera.play("Sitting_Talking", 0.4)
	var d = line("l_floor", "Я живу на пятом этаже. Ты каждое утро проходишь мимо и не смотришь на меня.")
	await wait(d + 0.6)
	if g != gen: return
	lera.play("Sitting_Exit", 0.3)
	Snd.sfx("creak", -6.0, 1.4)
	cam_move(at(2.25, 1.55, -35.8), at(2.85, 1.4, -37.6), 1.4)
	await wait(1.15)
	if g != gen: return
	lera.play("Walk", 0.3, 0.75)
	create_tween().tween_property(lera, "position", at(2.4, 0, -36.85), 1.5)
	lera.face(at(2.25, 0, -35.8))
	await wait(1.5)
	if g != gen: return
	lera.play("Idle", 0.35)
	lera.mood("BRW_Fun", 0.8)
	cam_move(at(2.28, 1.52, -35.95), at(2.4, 1.46, -36.85), 0.8)
	d = line("l_look", "А сегодня посмотрел.")
	await wait(d + 0.8)
	if g != gen: return
	d = line("l_cold", "Бедный. Замёрз, наверное. Постой со мной.")
	create_tween().tween_property(lera, "position", at(2.35, 0, -36.5), d)
	await wait(d + 0.5)
	if g != gen: return
	Snd.music("", 2.5)
	cam_move(at(2.33, 1.47, -36.14), at(2.35, 1.45, -36.5), 2.6)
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
	cam_move(at(2.25, 1.5, -35.6), at(2.35, 1.45, -36.5), 0.5)
	await wait(1.0)
	if g != gen: return
	d = line("l_hurt", "Не бойся. Больно только сначала.")
	cam_move(at(2.3, 1.46, -35.85), at(2.35, 1.46, -36.5), d)
	await wait(d + 0.4)
	if g != gen: return
	# бросок
	gesture("tap", "ВЫРВИСЬ", "отталкивай её", 2.4, 40.0)
	for i in 4:
		arms.strike(i, player.cam.global_position + Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.2), 0.3), 0.6)
	lera.mood("MTH_A", 0.5)
	create_tween().tween_property(lera, "position", at(2.34, 0.02, -36.12), 0.14)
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
	cam_move(at(2.15, 0.9, -35.6), at(2.5, 1.9, -36.5), 0.35)
	await wait(0.4)
	if g != gen: return
	hud.fx.blood = 1.0
	hud.fade_to(1.0, 0.5)
	Snd.sfx("slam", 6.0, 0.6)
	await wait(1.8)
	if g != gen: return
	next_chapter()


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
	player.beast = false
	player._arms.visible = false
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
	if Save.tapes.size() >= 6:
		hud.add_button("sorry", "ПОПРОСИТЬ ПРОЩЕНИЯ", Rect2(s.x * 0.5 - 190, s.y - 244, 380, 74), true)
	Snd.danger = 0.35


func ending(kind: String) -> void:
	var g = gen
	state = "ending"
	hud.set_mode("none")
	Snd.danger = 0.0
	Save.ending = kind
	Save.store()
	var l = boss
	var found = "Утром в новостях скажут: пропавших стало на %d больше." % Save.kills if Save.kills > 0 else "В ту ночь никто больше не пропал."
	if kind == "eat":
		player.humanity = 0.0
		cam_move(l.position + Vector3(0, 0.95, 0) + l.forward() * 0.35, l.position + Vector3(0, 0.85, 0), 0.45)
		await wait(0.45)
		if g != gen: return
		Snd.sfx("flesh", 10.0)
		Snd.sfx("bonecrack", 9.0)
		Snd.sfx("m_roar", 8.0, 0.65)
		Hap.scare()
		hud.fx.blood = 1.0
		hud.fx.glitch = 1.0
		hud.fx.hunger = 1.0
		hud.fade_to(1.0, 0.9)
		await wait(1.6)
		if g != gen: return
		Snd.finale(1.0)
		hud.card("КОНЦОВКА: КРУГ ДВЕНАДЦАТЫЙ", "Ты больше не голоден. И снова ничего не помнишь. Последний автобус уходит в два часа ночи. " + found, 9.0)
		await wait(9.5)
	elif kind == "human":
		await say("h_no", "Нет. Я не буду.", 0.6)
		if g != gen: return
		l.mood("ALL_Surprised", 0.7)
		l.red_eyes(false)
		await cam_move(player.cam.global_position + Vector3(0, 0.4, 0), l.position + Vector3(0, 2.5, -6), 2.4)
		if g != gen: return
		_dawn()
		await say("h_human", "Я человек. Я человек. Я человек.", 1.2)
		if g != gen: return
		hud.fade_to(1.0, 2.0)
		await wait(2.2)
		if g != gen: return
		hud.card("КОНЦОВКА: ЧЕЛОВЕК", "Рассвет. Ты сам выбрал, кем быть. Но правду ты так и не сказал, и в окне, которого нет, горит свет. " + found, 9.0)
		await wait(9.5)
	else:
		await say("h_sorry", "Прости меня, Лера. Это я виноват.", 0.8)
		if g != gen: return
		l.red_eyes(false)
		l.calm()
		l.mood("ALL_Joy", 0.5)
		create_tween().tween_property(l.arms, "grow", 0.0, 1.0)
		await say("l_forgive", "Наконец-то ты вспомнил, как меня зовут.", 1.0)
		if g != gen: return
		_dawn()
		await cam_move(player.cam.global_position + Vector3(0, 0.5, 0), l.position + Vector3(0, 3.0, -8), 3.5)
		if g != gen: return
		l.visible = false
		Hap.phone()
		await say("v_found", "Нашёл! Он здесь! Он живой!", 1.5)
		if g != gen: return
		hud.fade_to(1.0, 2.0)
		await wait(2.2)
		if g != gen: return
		hud.card("КОНЦОВКА: ПРАВДА", "Тебя нашли на крыше. Одного. Врач спросит, помнишь ли ты, что было первого ноября. Ты скажешь: да. " + found, 10.0)
		await wait(10.5)
	if g != gen: return
	if kind != "sorry":
		Snd.sfx("sting_high", 4.0)
		Snd.sfx("m_scream", 2.0, 1.2)
		Hap.scare()
	await wait(0.4)
	if g != gen: return
	state = "credits"
	hud.set_mode("credits")
	Snd.finale(1.0)


func _dawn() -> void:
	Snd.finale(2.0)
	Snd.rain(false)
	world.env.ambient_light_color = Color(0.9, 0.62, 0.45)
	create_tween().tween_property(world.env, "ambient_light_energy", 2.4, 3.5)
	create_tween().tween_property(world.env, "fog_light_color", Color(0.45, 0.25, 0.18), 3.5)


func die() -> void:
	if state == "dead":
		return
	var g = gen
	state = "dead"
	if chapter == 10:
		roof_deaths += 1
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
	if state == "geo":
		_geo_step(delta)
		return
	_find_focus()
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
					Save.kills += 1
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
	# в бою с боссом голод копится быстрее
	player.hunger_tick(delta, 2.2 if boss != null and is_instance_valid(boss) else 0.9)
	_hunger_warn -= delta
	if player.beast:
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
