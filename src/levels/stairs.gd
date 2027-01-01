extends "res://src/world.gd"
## Глава 4: бесконечный подъезд. Погоня.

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
var start_yaw := -PI / 2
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
	bounds = Rect2(0, 0, MAP[0].length() * C, MAP.size() * C)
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
				"P": start_pos = at(col, row)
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


func begin() -> void:
	var boss = Boss.new()
	add_child(boss)
	boss.init(self, main, lera_pos, true)
	boss.face(start_pos)
	main.boss = boss
	_release(boss)
	add_trigger("l2", Rect2(at(8, 3).x - C, at(8, 3).z - C * 0.5, C * 2, C), func(): main.line("l_came", "Ты сам пришёл ко мне. Значит, хочешь."))
	add_trigger("scare1", Rect2(at(3, 5).x - C * 0.5, at(3, 5).z - C * 0.5, C, C), _scare.bind(Vector2i(2, 3), Vector2i(3, 5)))
	add_trigger("l3", Rect2(at(5, 7).x - C * 0.5, at(5, 7).z - C * 0.5, C, C), func(): main.line("l_run", "Куда же ты?"))
	add_trigger("scare2", Rect2(at(3, 9).x - C * 0.5, at(3, 9).z - C * 0.5, C, C), _scare.bind(Vector2i(2, 9), Vector2i(3, 9)))
	add_trigger("l4", Rect2(at(5, 11).x - C * 0.5, at(5, 11).z - C * 0.5, C, C), func(): main.line("l_same", "Ты такой же, как я!"))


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
	if _marker_t <= 0.0 and astar != null:
		_marker_t = 0.25
		var path = astar.get_point_path(_free_cell(p.position), _free_cell(exit_pos), true)
		if path.size() > 0:
			var k = mini(path.size() - 1, 7)
			objective = Vector3(path[k].x, 1.2, path[k].y)
	if main.playing() and Vector2(p.position.x - exit_pos.x, p.position.z - exit_pos.z - 0.6).length() < 1.4:
		main.start_chapter(5)
