extends "res://src/world.gd"
## Глава 9. «Пятый этаж»: лестница, которая не кончается, и коридоры этажа, которого нет.

const Boss = preload("res://src/boss.gd")
const Ghoul = preload("res://src/ghoul.gd")
const C := 2.4
const H := 3.0

# L — Лера, P — игрок, E — дверь на крышу
const MAP := [
	"###########",
	"#L...P....#",
	"#########.#",
	"#..#......#",
	"#.##.######",
	"#.........#",
	"#.###.#####",
	"#.#.......#",
	"###.#######",
	"#...#...#.#",
	"#.###.#.#.#",
	"#.....#...#",
	"#########E#",
	"###########",
]

# здесь надписи на стенах, двери не ставим
const WRITING := [Vector2i(6, 1), Vector2i(6, 3), Vector2i(9, 3), Vector2i(2, 5), Vector2i(5, 7), Vector2i(2, 11), Vector2i(9, 11)]

var main
var start_pos := Vector3.ZERO
var start_yaw := 0.0
var maze_pos := Vector3.ZERO
var floor_no := 1
var on_stairs := true
var floor_labels: Array = []
var loops := 0
var stair_lights: Array = []
var _y := 0.0
var exit_pos := Vector3.ZERO
var lera_pos := Vector3.ZERO
var bulbs: Array = []
var _marker_t := 0.0


static func at(col: float, row: float) -> Vector3:
	return Vector3((col + 0.5) * C, 0, (row + 0.5) * C)


func _open(col: int, row: int) -> bool:
	return row >= 0 and row < MAP.size() and col >= 0 and col < MAP[0].length() and MAP[row][col] != "#"


func build() -> void:
	step_sound = "step_tile"
	cell = 0.6
	bounds = Rect2(-2, -14, MAP[0].length() * C + 4, MAP.size() * C + 16)
	add_environment(0.035, 1.0, false, Color(0.02, 0.03, 0.028))
	env.ambient_light_color = Color(0.3, 0.42, 0.4)
	var green = pbr("paint", Color(0.5, 0.72, 0.6))
	var white = pbr("plaster3", Color(0.65, 0.65, 0.6))
	var brown = pbr("paint", Color(0.5, 0.25, 0.18))
	var floor_m = pbr("terrazzo", Color(0.55, 0.52, 0.5), 0.5)
	var ceil_m = pbr("plaster", Color(0.45, 0.45, 0.42))
	var pipe = pbr("rust", Color(0.65, 0.55, 0.45), 0.8, 0.4)
	var doors = [pbr("leather", Color(0.32, 0.17, 0.12)), pbr("pwoodb", Color(0.55, 0.35, 0.25)), pbr("metal", Color(0.35, 0.37, 0.4), 0.5, 0.6)]
	var number = 1
	var seed_ = RandomNumberGenerator.new()
	seed_.seed = 7
	for row in MAP.size():
		for col in MAP[0].length():
			var ch = MAP[row][col]
			var p = at(col, row)
			var h = C * 0.5
			if ch == "#":
				# стена нужна только рядом с проходом
				var near = _open(col - 1, row) or _open(col + 1, row) or _open(col, row - 1) or _open(col, row + 1)
				add_wall(p.x - h, p.z - h, p.x + h, p.z + h)
				if not near:
					continue
				box(p + Vector3(0, 0.7, 0), Vector3(C, 1.4, C), green, false, 2.0)
				box(p + Vector3(0, 1.43, 0), Vector3(C + 0.012, 0.06, C + 0.012), brown)
				box(p + Vector3(0, 2.23, 0), Vector3(C, 1.54, C), white, false, 2.4)
				continue
			quad(p + Vector3(-h, 0, -h), p + Vector3(h, 0, -h), p + Vector3(h, 0, h), p + Vector3(-h, 0, h), floor_m, 1.6)
			quad(p + Vector3(-h, H, h), p + Vector3(h, H, h), p + Vector3(h, H, -h), p + Vector3(-h, H, -h), ceil_m, 2.4)
			# трубы под потолком
			if _open(col - 1, row) or _open(col + 1, row):
				rod(p + Vector3(-h, 2.78, -h + 0.14), p + Vector3(h, 2.78, -h + 0.14), 0.06, 0.06, pipe, 6)
			if _open(col, row - 1) or _open(col, row + 1):
				rod(p + Vector3(-h + 0.14, 2.66, -h), p + Vector3(-h + 0.14, 2.66, h), 0.04, 0.04, pipe, 5)
			# двери квартир на стенах
			for side in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
				if _open(col + side.x, row + side.y) or ch != "." or Vector2i(col, row) in WRITING or seed_.randf() > 0.36:
					continue
				var n = Vector3(side.x, 0, side.y)
				var across = Vector3(absf(n.z), 0, absf(n.x))
				var face = p + n * (h - 0.03)
				box(face + Vector3(0, 1.05, 0), across * 0.96 + Vector3(0, 2.1, 0) + Vector3(absf(n.x), 0, absf(n.z)) * 0.07, doors[number % 3], false, 1.4)
				box(face + Vector3(0, 2.14, 0), across * 1.12 + Vector3(0, 0.09, 0) + Vector3(absf(n.x), 0, absf(n.z)) * 0.1, brown)
				for s in [-0.52, 0.52]:
					box(face + across * s + Vector3(0, 1.08, 0), across * 0.09 + Vector3(0, 2.18, 0) + Vector3(absf(n.x), 0, absf(n.z)) * 0.1, brown)
				box(face - n * 0.07 + across * 0.32 + Vector3(0, 1.0, 0), Vector3(0.05, 0.12, 0.05), color_mat(Color(0.75, 0.65, 0.35), 0.3, 0.9))
				var rot = atan2(-n.x, -n.z)
				label3d(str(number + 12), face - n * 0.045 + Vector3(0, 1.72, 0), rot, 0.13, Color(0.85, 0.8, 0.65), "ui")
				number += 1
	# дверь на крышу
	for row in MAP.size():
		for col in MAP[0].length():
			match MAP[row][col]:
				"P": maze_pos = at(col, row)
				"L": lera_pos = at(col, row)
				"E": exit_pos = at(col, row)
	var steel = pbr("plates", Color(0.5, 0.3, 0.25), 0.6, 0.5)
	box(exit_pos + Vector3(0, 1.1, C * 0.5 - 0.06), Vector3(1.3, 2.2, 0.1), steel)
	box(exit_pos + Vector3(0, 2.5, C * 0.5 - 0.1), Vector3(0.8, 0.22, 0.06), glow_mat(Color(0.1, 1.0, 0.35), 2.5))
	commit()
	label3d("КРЫША", exit_pos + Vector3(0, 2.5, C * 0.5 - 0.14), PI, 0.17, Color(0.02, 0.08, 0.03), "ui")
	omni(exit_pos + Vector3(0, 2.3, 0.3), Color(0.15, 1.0, 0.4), 1.8, 7.0)
	_writing()
	_lamps()
	_clutter()
	_stairwell()
	build_astar()


func _writing() -> void:
	var red = Color(0.6, 0.02, 0.02)
	label3d("НАВЕРХ →", at(6, 1) + Vector3(0, 1.9, -C * 0.5 + 0.02), 0.0, 0.34, red)
	label3d("НЕ ОГЛЯДЫВАЙСЯ", at(6, 3) + Vector3(0, 1.8, -C * 0.5 + 0.02), 0.0, 0.3, red)
	label3d("БЕГИ", at(9, 3) + Vector3(C * 0.5 - 0.02, 1.7, 0), -PI / 2, 0.6, red)
	label3d("ОНА СЛЫШИТ", at(2, 5) + Vector3(0, 1.8, -C * 0.5 + 0.02), 0.0, 0.32, red)
	label3d("ПЯТЫЙ ЭТАЖ", at(5, 7) + Vector3(-C * 0.5 + 0.02, 1.7, 0), PI / 2, 0.28, red)
	label3d("ЗДЕСЬ НЕТ ЛЮДЕЙ", at(2, 11) + Vector3(0, 1.75, C * 0.5 - 0.02), PI, 0.3, red)
	label3d("ПОСЛЕДНИЙ ПРОЛЁТ", at(9, 11) + Vector3(C * 0.5 - 0.02, 1.7, 0), -PI / 2, 0.3, red)


func _lamps() -> void:
	var cells = [Vector2i(2, 1), Vector2i(6, 1), Vector2i(9, 2), Vector2i(7, 3), Vector2i(4, 4), Vector2i(2, 5), Vector2i(7, 5), Vector2i(5, 6), Vector2i(8, 7), Vector2i(3, 8), Vector2i(2, 9), Vector2i(1, 11), Vector2i(4, 11), Vector2i(6, 9), Vector2i(7, 11), Vector2i(9, 11)]
	var k = 0
	for c in cells:
		var p = at(c.x, c.y) + Vector3(0, H - 0.08, 0)
		var s = SphereMesh.new()
		s.radius = 0.08
		s.height = 0.18
		var bulb = mesh(s, p + Vector3(0, -0.08, 0), glow_mat(Color(1.0, 0.75, 0.4), 5.0))
		var l = omni(p + Vector3(0, -0.3, 0), Color(1.0, 0.72, 0.42), 2.2, 7.5, k % 3 == 0, k % 2 == 0)
		bulbs.append({"light": l, "mesh": bulb, "pos": p, "on": true})
		k += 1


func _clutter() -> void:
	var wood = pbr("pwood", Color(0.8, 0.6, 0.45))
	var card = pbr("cardboard", Color(0.75, 0.65, 0.5))
	var metal = pbr("rust", Color(0.7, 0.65, 0.6), 0.7, 0.4)
	# [клетка, смещение] — предметы у стены, мимо них можно протиснуться
	for d in [[7, 1, 0.0, 0.66], [9, 2, 0.66, 0.0], [6, 5, 0.0, -0.66], [3, 5, 0.0, 0.66], [5, 7, 0.0, 0.66], [3, 9, 0.66, 0.0], [3, 11, 0.0, -0.66], [7, 10, 0.66, 0.0]]:
		var p = at(d[0], d[1]) + Vector3(d[2], 0, d[3])
		var kind = int(d[0] + d[1]) % 3
		if kind == 0:
			box(p + Vector3(0, 0.3, 0), Vector3(0.75, 0.6, 0.7), card, true, 0.8, 0.2)
			box(p + Vector3(0.05, 0.78, 0), Vector3(0.55, 0.38, 0.5), card, false, 0.8, -0.3)
		elif kind == 1:
			box(p + Vector3(0, 0.55, 0), Vector3(0.8, 1.1, 0.55), wood, true, 1.0, 0.1)
		else:
			# санки и банки
			box(p + Vector3(0, 0.2, 0), Vector3(0.75, 0.08, 0.45), wood, true)
			for sz_ in [-0.18, 0.18]:
				rod(p + Vector3(-0.4, 0.03, sz_), p + Vector3(0.4, 0.03, sz_), 0.02, 0.02, metal, 5)
				rod(p + Vector3(-0.3, 0.03, sz_), p + Vector3(-0.3, 0.2, sz_), 0.02, 0.02, metal, 5)
				rod(p + Vector3(0.3, 0.03, sz_), p + Vector3(0.3, 0.2, sz_), 0.02, 0.02, metal, 5)
	# кровавые следы на полу
	var blood = color_mat(Color(0.14, 0.0, 0.0), 0.06, 0.2)
	var r = RandomNumberGenerator.new()
	r.seed = 3
	for i in 60:
		var col = r.randi_range(1, 9)
		var row = r.randi_range(1, 12)
		if not _open(col, row):
			continue
		var d = CylinderMesh.new()
		d.top_radius = r.randf_range(0.03, 0.18)
		d.bottom_radius = d.top_radius
		d.height = 0.002
		d.radial_segments = 8
		d.rings = 1
		mesh(d, at(col, row) + Vector3(r.randf_range(-0.8, 0.8), 0.008 + i * 0.0001, r.randf_range(-0.8, 0.8)), blood)


# ---------- лестница ----------
# два марша по 1.5 м в высоту: x 0..1.3 вверх от нас, x 1.5..2.8 обратно. Этаж — 3 м.

const SX := 12.0
const SZ := -11.0
const RUN := 3.6


func _stairwell() -> void:
	var green = pbr("paint", Color(0.5, 0.72, 0.6))
	var white = pbr("plaster3", Color(0.65, 0.65, 0.6))
	var conc = pbr("terrazzo", Color(0.55, 0.52, 0.5), 0.6)
	var rail = pbr("iron", Color(0.3, 0.32, 0.34), 0.6, 0.6)
	var o = Vector3(SX, 0, SZ)
	for lvl in range(-1, 3):
		var y = lvl * 3.0
		for i in 9:
			var k = i / 9.0
			box(o + Vector3(0.65, y + 0.08 + k * 1.5, 1.2 + k * RUN), Vector3(1.3, 0.17, RUN / 9.0 + 0.03), conc, false, 1.4)
			box(o + Vector3(2.15, y + 1.58 + k * 1.5, 1.2 + RUN - k * RUN), Vector3(1.3, 0.17, RUN / 9.0 + 0.03), conc, false, 1.4)
		# площадки
		box(o + Vector3(1.4, y - 0.08, 0.5), Vector3(2.8, 0.18, 1.3), conc, false, 1.4)
		box(o + Vector3(1.4, y + 1.42, 1.2 + RUN + 0.6), Vector3(2.8, 0.18, 1.3), conc, false, 1.4)
		# стены
		for x in [-0.1, 2.9]:
			box(o + Vector3(x, y + 0.7, 3.0), Vector3(0.2, 1.5, 7.0), green, false, 2.0)
			box(o + Vector3(x, y + 2.2, 3.0), Vector3(0.2, 1.5, 7.0), white, false, 2.0)
		for z in [-0.2, 6.15]:
			box(o + Vector3(1.4, y + 0.7, z), Vector3(3.2, 1.5, 0.2), green, false, 2.0)
			box(o + Vector3(1.4, y + 2.2, z), Vector3(3.2, 1.5, 0.2), white, false, 2.0)
		box(o + Vector3(1.4, y + 1.0, 1.2 + RUN * 0.5), Vector3(0.1, 0.05, RUN), rail)
		# дверь на площадке
		box(o + Vector3(0.75, y + 1.05, -0.08), Vector3(0.95, 2.1, 0.06), pbr("leather", Color(0.32, 0.17, 0.12)), false, 1.4)
		box(o + Vector3(2.05, y + 1.05, -0.08), Vector3(0.95, 2.1, 0.06), pbr("metal", Color(0.35, 0.37, 0.4), 0.5, 0.6), false, 1.4)
	commit()
	for lvl in range(-1, 3):
		var l = label3d("", o + Vector3(1.4, lvl * 3.0 + 2.35, -0.09), 0.0, 0.42, Color(0.55, 0.05, 0.05), "ui")
		floor_labels.append([l, lvl])
		stair_lights.append(omni(o + Vector3(1.4, lvl * 3.0 + 2.6, 0.7), Color(1.0, 0.75, 0.45), 1.8, 6.0, false, lvl == 1))
		stair_lights.append(omni(o + Vector3(1.4, lvl * 3.0 + 4.0, 5.3), Color(0.8, 0.9, 1.0), 0.8, 5.0))
	label3d("ЕГО НЕТ, ПОКА ГОРИТ СВЕТ", o + Vector3(1.4, 2.6, 6.03), PI, 0.16, Color(0.55, 0.04, 0.04)).name = "hint"
	get_node("hint").visible = false
	# стенки для ходьбы
	add_wall(SX - 0.3, SZ - 0.4, SX, SZ + 6.5)
	add_wall(SX + 2.8, SZ - 0.4, SX + 3.1, SZ + 6.5)
	add_wall(SX - 0.3, SZ - 0.4, SX + 3.1, SZ - 0.1)
	add_wall(SX - 0.3, SZ + 6.05, SX + 3.1, SZ + 6.5)
	add_wall(SX + 1.33, SZ + 1.15, SX + 1.47, SZ + 1.25 + RUN)
	start_pos = Vector3(SX + 0.7, 0, SZ + 0.6)
	start_yaw = PI


func floor_y(p: Vector3) -> float:
	if not on_stairs:
		return 0.0
	var k = clampf((p.z - SZ - 1.2) / RUN, 0.0, 1.0)
	return k * 1.5 if p.x < SX + 1.4 else 3.0 - k * 1.5


func _labels_now() -> void:
	for f in floor_labels:
		var n = floor_no + f[1]
		f[0].text = "%d ЭТАЖ" % n if n >= 1 and n <= 4 else ("" if n < 1 else "4 ЭТАЖ")


var _side := 0                  # 0 — первый марш, 1 — второй

## Прошёл круг по лестнице: незаметно опускаем на этаж ниже.
func _climb() -> void:
	var p = main.player
	var up = p.position.x > SX + 1.4
	if up and p.position.z < SZ + 1.15 and _side == 1:
		# дошёл до верхней площадки
		_side = 0
		p.position.x -= 0.0
		_y = 0.0
		_new_floor()
	elif p.position.z > SZ + 1.2 + RUN:
		_side = 1


func _new_floor() -> void:
	# верхняя площадка совпадает с нижней: высота сбрасывается
	_landing = true
	if floor_no < 4:
		floor_no += 1
		_labels_now()
		Hap.tap()
		match floor_no:
			2: main.hud.phone("Мама", "Они говорят, ты зашёл в подъезд. Сынок, спустись.")
			3:
				Snd.sfx3d("knock", self, Vector3(SX + 0.7, 1.2, SZ), 12.0, 20.0)
				main.thought("За дверью кто-то стучит изнутри.")
			4:
				main.line("h_count", "Первый. Второй. Третий. Четвёртый. И ещё один.")
				main.goal("Поднимись выше")
		return
	loops += 1
	if not main.player.torch.visible and loops > 1:
		_fifth()
		return
	match loops:
		1:
			main.thought("Опять четвёртый.")
			Snd.sfx("sting_low", -6.0)
		2:
			main.thought("И снова четвёртый. Лестница не кончается.")
			get_node("hint").visible = true
			Snd.sfx3d("m_breath", self, Vector3(SX + 1.4, 4.0, SZ + 5.0), 12.0, 20.0, 0.7)
		3:
			main.hud.phone("Лера", "Ты слишком ярко светишь.")
			main.hud.hint("Прочитай, что написано на стене между этажами", 6.0)
		_:
			main.hud.hint("Погаси фонарь и поднимись ещё раз", 5.0)


var _landing := false


func _fifth() -> void:
	var g = main.gen
	main.cutscene()
	on_stairs = false
	for l in stair_lights:
		l.visible = false
	Snd.sfx("sting_high", 2.0)
	Hap.scare()
	await main.say("h_five", "Его не было. Клянусь, его здесь не было.", 0.6)
	if g != main.gen: return
	main.hud.fade_to(1.0, 0.6)
	await main.wait(1.0)
	if g != main.gen: return
	main.save_point(1)
	main.hud.fade_to(0.0, 0.8)
	_maze()


func begin(_retry: bool) -> void:
	main.can_dodge = true
	Snd.ambience("amb_hell", -16.0)
	main.hud.fade_to(0.0, 1.2)
	if main.checkpoint >= 1:
		_maze()
		return
	Snd.music("lera", 2.0)
	_labels_now()
	main.play_mode()
	main.player.walk_speed = 2.4
	main.player.sprint_speed = 3.6
	main.goal("Поднимись на пятый этаж")
	bot_goal = Vector3(SX + 2.15, 0, SZ + 0.6)


var bot_goal = null


func _maze() -> void:
	on_stairs = false
	var g = main.gen
	main.bars = true
	main.player.hunger = 55.0
	main.player.walk_speed = 4.0
	main.player.sprint_speed = 5.8
	main.player.teleport(maze_pos, -PI / 2)
	main.player.set_flash(true)
	main.play_mode()
	bot_goal = exit_pos
	main.goal("Найди её дверь")
	var boss = Boss.new()
	add_child(boss)
	boss.init(self, main, lera_pos, true)
	boss.face(maze_pos)
	main.boss = boss
	await main.say("l_came", "Ты сам пришёл ко мне.", 0.4)
	if g != main.gen: return
	Snd.music("chase", 0.5)
	main.goal("БЕГИ. НА КРЫШУ")
	_release(boss)
	add_trigger("scare1", Rect2(at(3, 5).x - C * 0.5, at(3, 5).z - C * 0.5, C, C), _scare.bind(Vector2i(2, 3), Vector2i(3, 5)))
	add_trigger("l3", Rect2(at(5, 7).x - C * 0.5, at(5, 7).z - C * 0.5, C, C), func(): main.line("l_run", "Куда же ты?"))
	add_trigger("scare2", Rect2(at(3, 9).x - C * 0.5, at(3, 9).z - C * 0.5, C, C), _scare.bind(Vector2i(2, 9), Vector2i(3, 9)))
	# двери, которые надо выламывать на бегу
	for d in [[8, 3, Vector2(-1, 0)], [5, 6, Vector2(0, 1)], [4, 11, Vector2(1, 0)]]:
		_barrier(at(d[0], d[1]), d[2])


## Решётка поперёк коридора: сдёрнуть жестом, пока она не догнала.
func _barrier(p: Vector3, along: Vector2) -> void:
	var n = Node3D.new()
	n.position = p
	add_child(n)
	var horizontal = along.x != 0.0
	var b = BoxMesh.new()
	b.size = Vector3(0.1, 2.3, C) if horizontal else Vector3(C, 2.3, 0.1)
	mesh(b, Vector3(0, 1.15, 0), pbr("plates", Color(0.5, 0.35, 0.3), 0.6, 0.5), n)
	var w = add_wall(p.x - (0.1 if horizontal else C * 0.5), p.z - (C * 0.5 if horizontal else 0.1), p.x + (0.1 if horizontal else C * 0.5), p.z + (C * 0.5 if horizontal else 0.1))
	var id = "bar%d_%d" % [int(p.x), int(p.z)]
	bars.append(p)
	add_spot(id, p, 1.9, "Рвани дверь", func():
		remove_spot(id)
		drop_wall(w)
		bars.erase(p)
		Snd.sfx("slam", 6.0)
		main.player.shake(0.5)
		create_tween().tween_property(n, "rotation:y", 1.5, 0.25), "pull", {"dir": Vector2(1, 0), "need": 1.3, "y": 1.2, "step": func(k): n.rotation.y = k * 0.25})


var bars: Array = []


## Даём пару секунд форы, потом она срывается с места.
func _release(boss) -> void:
	var g = main.gen
	boss.play("Idle_FoldArms", 0.2)
	await main.wait(2.2)
	if g != main.gen or not is_instance_valid(boss):
		return
	Snd.sfx("m_scream", 5.0, 1.15)
	boss.start()


## Из бокового тупика вываливается охотник.
func _scare(cell_: Vector2i, towards: Vector2i) -> void:
	var g = Ghoul.new()
	add_child(g)
	var p = at(cell_.x, cell_.y)
	g.init(self, main, [p, p])
	g.face(at(towards.x, towards.y))
	ghouls.append(g)
	g.enrage()
	Snd.sfx("sting_high", 2.0)
	main.player.shake(0.6)
	main.hud.fx.glitch = 0.5


func update(delta: float) -> void:
	var p = main.player
	if p == null:
		return
	if on_stairs:
		if main.playing():
			_climb()
			bot_goal = Vector3(SX + 0.65, 0, SZ + 5.3) if _side == 0 and p.position.z < SZ + 5.0 and p.position.x < SX + 1.4 else (Vector3(SX + 2.15, 0, SZ + 5.3) if p.position.x < SX + 1.5 and _side == 1 else (Vector3(SX + 2.15, 0, SZ + 0.6) if _side == 1 else Vector3(SX + 0.65, 0, SZ + 0.6)))
		return
	# лампы лопаются, когда она проходит
	if main.boss and is_instance_valid(main.boss) and main.playing():
		for b in bulbs:
			if b.on and Vector2(b.pos.x - main.boss.position.x, b.pos.z - main.boss.position.z).length() < 1.6:
				b.on = false
				b.light.light_energy = 0.0
				_flicker = _flicker.filter(func(f): return f.light != b.light)
				b.mesh.material_override = color_mat(Color(0.04, 0.04, 0.04), 0.5)
				burst(b.pos, Color(1.0, 0.75, 0.4), 30, 3.0, 5.0)
				Snd.sfx3d("glass_crunch", self, b.pos, 4.0, 25.0)
	_marker_t -= delta
	if not bars.is_empty() and main.playing():
		for q in bars:
			if p.position.distance_to(q) < 4.0:
				bot_goal = q
				break
			bot_goal = exit_pos
	else:
		bot_goal = exit_pos
	if _marker_t <= 0.0 and astar != null:
		_marker_t = 0.25
		var path = astar.get_point_path(_free_cell(p.position), _free_cell(exit_pos), true)
		if path.size() > 0:
			var k = mini(path.size() - 1, 7)
			objective = Vector3(path[k].x, 1.2, path[k].y)
	if main.playing() and Vector2(p.position.x - exit_pos.x, p.position.z - exit_pos.z - 0.6).length() < 1.4:
		main.next_chapter()
