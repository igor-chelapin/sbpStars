extends "res://src/home.gd"
## Глава 1. «Последний автобус»: остановка, сквер, подъезд. И фон главного меню.

var mode := "walk"
var lera: Node3D
var shadow: Node3D
var tape_node: Node3D
var step := 0
var digits := 0
const CODE := "4719"
const POSTERS := [
	[Vector3(80.6, 0, 8.05), 0.0, "ПРОПАЛ ЧЕЛОВЕК", "Если вы его видели, не заговаривайте с ним.\n\nОн может не узнать вас.\n\nВнизу ручкой обведена цифра: 7."],
	[Vector3(55.0, 0, 38.4), PI / 2, "МЫ ИЩЕМ ТЕБЯ", "Мама говорит, что ты звонил ей вчера ночью. Молчал в трубку и дышал.\n\nВозвращайся. Мы не сердимся.\n\nНа полях цифра: 1."],
	[Vector3(26.2, 0, 30.35), PI, "ОСТОРОЖНО", "Ночью по двору ходит мужчина в белой толстовке. К людям не подпускать.\n\nТретий подъезд закрыт на код.\n\nПоследняя цифра стёрта ногтем. Похоже на 9."],
]


func build() -> void:
	step_sound = "step_water"
	start_pos = Vector3(139.0, 0, 12.0)
	start_yaw = PI / 2
	street_sky(0.016, 1.5)
	home(205.0 if mode == "walk" else 120.0)
	home_done(140 if mode == "walk" else 60)
	for i in 6:
		fog_sheet(Vector3(120.0 - i * 24.0, 0.25 + (i % 3) * 0.3, 14.0 + (i % 2) * 22.0), Vector2(30, 24), 0.2)
	street_probe(Vector3(DOOR.x, 0, 16))
	_rain = make_rain()
	if mode == "menu":
		lera = actor("lera", cut + Vector3(0.1, 0, -37.9), {"red_eyes": true})
		lera.face(cut + Vector3(-1.5, 0, -33.2))
		omni(cut + Vector3(0.5, 2.6, -36.6), Color(1.0, 0.35, 0.3), 1.4, 5.0)
		return
	cell = 1.0
	build_astar()
	lera = actor("lera", cut + Vector3(2.9, 0.0, -38.05), {})
	lera.face(lera.position + Vector3(0, 0, 5))
	lera.play("Sitting_Idle", 0.0)
	lera.visible = false
	make_bus()
	tape_node = Node3D.new()
	tape_node.position = PARK + Vector3(0, 0.08, -1.6)
	add_child(tape_node)
	tape_recorder(tape_node)


func begin(_retry: bool) -> void:
	Snd.music("tension", 4.0)
	Snd.rain(true, -12.0)
	Snd.ambience("amb_belly", -20.0)
	main.play_mode()
	main.hud.fade_to(0.0, 2.0)
	match main.checkpoint:
		0:
			bus_on = true
			Snd.sfx("metal_heavy", -6.0, 0.5)
			main.line("h_bus", "Последний автобус. Дальше пешком.")
			main.hud.hint("Левый палец — идти, до упора — бег. Правый — смотреть.", 7.0)
			main.goal("Посмотри, что висит на остановке")
			objective = Vector3(140.3, 1.5, 9.9)
			add_spot("poster", Vector3(140.3, 0, 9.9), 2.2, "Сорвать объявление", _poster, "pull", {"dir": Vector2(0, 1), "y": 1.5})
			label3d("ПРОПАЛ\nЧЕЛОВЕК", Vector3(140.3, 1.55, 10.05), PI, 0.1, Color(0.5, 0.05, 0.05), "ui")
			label3d("ПРОПАЛ\nЧЕЛОВЕК", Vector3(140.3, 1.55, 9.95), 0.0, 0.1, Color(0.5, 0.05, 0.05), "ui")
		1:
			main.player.teleport(Vector3(118, 0, 11), PI / 2)
			_walk()
		2:
			main.player.teleport(Vector3(83, 0, 44), 0.0)
			_posters()
		_:
			main.player.teleport(Vector3(40, 0, 22), PI / 2)
			_home_stretch()


func _poster() -> void:
	remove_spot("poster")
	objective = null
	await main.note("ПРОПАЛ ЧЕЛОВЕК", "1 ноября вышел с ночной смены и не вернулся домой.\n\nРост 178. Белая толстовка, тёмные джинсы.\n\nФото размыло дождём. Телефон внизу оторван.\n\nКто-то дописал ручкой: «Он рядом. Не зовите его по имени». И обвёл цифру 4.")
	main.line("h_poster", "Опять кто-то пропал. Лицо совсем размыло.")
	await main.wait(3.6)
	main.hud.phone("Лера", "Ты где? Я тебя вижу из окна.")
	await main.wait(1.5)
	main.line("h_nolera", "Какая ещё Лера? У меня нет такого номера.")
	_walk()


func _walk() -> void:
	main.save_point(1)
	main.goal("Иди домой, подъезд № 3")
	objective = DOOR + Vector3(0, 1.4, 0)
	searcher([Vector3(46, 0, 10), Vector3(98, 0, 11), Vector3(62, 0, 14)])
	add_trigger("quiet", Rect2(100, -5, 14, 40), func(): main.line("h_quiet", "Тихо. Слишком тихо."))
	add_trigger("sms", Rect2(84, -5, 22, 30), _sms)
	add_trigger("swing", Rect2(60, 16, 50, 48), _swing_start)


func _sms() -> void:
	main.hud.phone("Лера", "Впереди человек с фонарём. Погаси свет. Он не друг.")
	main.hud.hint("Кнопка СВЕТ гасит фонарь. В темноте тебя труднее заметить.", 6.0)
	await main.wait(4.0)
	swing_on = true
	Snd.sfx3d("creak", self, swing.position, 8.0, 60.0)
	main.hud.phone("Неизвестный номер", "Сначала сквер. Качели. Там твой голос.")
	main.goal("Кто-то качает качели в сквере")
	objective = PARK + Vector3(0, 1.2, -1.6)


func _swing_start() -> void:
	swing_on = true
	main.goal("Подойди к качелям")
	objective = PARK + Vector3(0, 1.2, -1.6)
	main.line("h_swing", "Ветра нет. Тогда кто качает?")
	Snd.sfx("sting_low", -10.0)
	add_spot("swing", PARK + Vector3(0, 0, -2.5), 2.4, "Остановить качели", _swing_stop, "hold", {"need": 1.8, "y": 1.0})


func _swing_stop() -> void:
	remove_spot("swing")
	swing_on = false
	Snd.sfx("creak", 0.0, 0.6)
	main.thought("Под сиденьем что-то лежит. Старый диктофон.")
	add_spot("tape", PARK + Vector3(0, 0, -1.6), 2.4, "Перемотать кассету", _tape, "turn", {"need": 2.5, "y": 0.5})


func _tape() -> void:
	remove_spot("tape")
	objective = null
	main.cutscene()
	main.tape(1, "Если ты это слышишь, значит, ты опять всё забыл. Домой не ходи. И не верь ей.")
	await main.wait(7.6)
	await main.say("h_myvoice", "Это мой голос. Но я такого не записывал.", 0.3)
	main.play_mode()
	await main.blackout()
	main.save_point(2)
	_posters()


func _posters() -> void:
	digits = 1
	main.goal("Домофон просит код. Ищи цифры на объявлениях: 1 из 4")
	main.hud.counter = "4 _ _ _"
	_near_poster()
	for i in POSTERS.size():
		var d = POSTERS[i]
		label3d("ПРОПАЛ\nЧЕЛОВЕК", d[0] + Vector3(0, 1.55, 0), d[1], 0.13, Color(0.75, 0.1, 0.1), "ui")
		var n = Vector3(sin(d[1]), 0, cos(d[1]))
		fade_light(omni(d[0] + n * 0.8 + Vector3(0, 1.8, 0), Color(1.0, 0.9, 0.7), 0.7, 3.5))
		add_spot("p%d" % i, d[0] + n * 0.5, 2.0, "Сорвать объявление", _digit.bind(i), "pull", {"dir": Vector2(0, 1), "y": 1.5})
	searcher([Vector3(38, 0, 26), Vector3(62, 0, 22), Vector3(64, 0, 44)])


func _digit(i: int) -> void:
	remove_spot("p%d" % i)
	digits += 1
	_got[i] = true
	var t = "4 "
	for k in 3:
		t += (CODE[k + 1] if _got.has(k) else "_") + " "
	await main.note(POSTERS[i][2], POSTERS[i][3])
	main.hud.counter = t
	_near_poster()
	if digits == 2:
		main.hud.phone("Мама", "Сынок, это ты? Ответь хоть что-нибудь.")
	elif digits == 3:
		main.hud.phone("Лера", "Не читай. Они врут. Иди ко мне.")
	if digits >= 4:
		main.goal("Код собран. К подъезду № 3")
		_home_stretch()
	else:
		main.goal("Ищи цифры на объявлениях: %d из 4" % digits)


var _got := {}

## Подсказка ведёт к ближайшему объявлению, но только примерно.
func _near_poster() -> void:
	objective = null
	var best = INF
	for i in POSTERS.size():
		if _got.has(i):
			continue
		var d = main.player.position.distance_to(POSTERS[i][0])
		if d < best:
			best = d
			objective = POSTERS[i][0] + Vector3(0, 1.5, 0)


func _home_stretch() -> void:
	main.save_point(3)
	main.goal("К подъезду № 3")
	main.hud.counter = "4 7 1 9"
	objective = DOOR + Vector3(0, 1.4, 0)
	add_trigger("dark", Rect2(28, 0, 14, 40), _lights_out)
	add_trigger("dark2", Rect2(-40, 0, 66, 12), _lights_out)


func _lights_out() -> void:
	if step > 0:
		return
	step = 1
	Snd.music("", 2.0)
	for i in 8:
		windows(1.0 - (i + 1) / 8.0)
		Snd.sfx("click", 2.0, 0.6)
		Hap.tap()
		await main.wait(0.22)
	for l in lamps:
		if l.pos.distance_to(DOOR) > 26.0:
			l.light.visible = false
	sky_window.visible = true
	Snd.sfx("sting_mid", -2.0)
	await main.wait(0.8)
	main.hud.phone("Лера", "Видишь свет? Это моё окно. Поднимайся.")
	lera.visible = true
	_run_shadow()
	add_spot("intercom", DOOR + Vector3(-1.15, 0, 0.6), 2.3, "Звонить в домофон", _intercom, "hold", {"need": 2.2, "y": 1.35})


func _run_shadow() -> void:
	shadow = actor("lera", Vector3(-30, 0, 20), {"cloth": Color(0.03, 0.03, 0.04), "skin": Color(0.05, 0.04, 0.05), "hair": Color(0.04, 0.0, 0.0), "glow": 0.0, "red_eyes": true})
	shadow.face(Vector3(40, 0, 20))
	shadow.play("Sprint", 0.0, 1.3)
	Snd.sfx("whoosh", 4.0, 0.7)
	main.player.shake(0.3)


func _intercom() -> void:
	remove_spot("intercom")
	objective = null
	var g = main.gen
	while not await main.keypad("КОД ДОМОФОНА", CODE, func(): main.hud.fx.glitch = 0.5):
		if g != main.gen: return
		await main.wait(1.0)
	if g != main.gen: return
	main.hud.counter = ""
	Snd.sfx("click", 6.0, 0.5)
	await main.say("l_intercom", "Открыто. Я жду.", 0.4)
	main.thought("Голос был не из домофона. Он был за спиной.")
	await main.wait(1.6)
	main.meet_cutscene()


func update(delta: float) -> void:
	super(delta)
	if is_instance_valid(shadow):
		shadow.position.x += delta * 9.5
		if shadow.position.x > 34.0:
			shadow.queue_free()
			shadow = null
