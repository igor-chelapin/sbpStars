extends "res://src/world.gd"
## Внутренности торгового центра по текстовому плану.
## # стена, . пол, S стеллаж, g витрина (стекло), буквы — отметки (пол).

const Ghoul = preload("res://src/ghoul.gd")

var main
var MAP: Array = []
var C := 3.0
var H := 4.4
var start_pos := Vector3.ZERO
var start_yaw := 0.0
var marks := {}
var lamps: Array = []
var bot_goal = null            # подсказка автопрохождению, где цель
var tex := {"floor": "wtile", "floor_tint": Color(0.5, 0.52, 0.55), "floor_uv": 2.4, "wall": "plaster4", "wall_tint": Color(0.5, 0.52, 0.55), "ceil": "ceil", "ceil_tint": Color(0.35, 0.36, 0.38)}
var lamp_color := Color(0.85, 0.95, 1.0)
var lamp_every := 3
var lamp_dead := 0.35
var lamp_y := 0.0              # высота светильников, 0 — под потолком
var lamp_size := Vector3(1.3, 0.06, 0.28)
var atrium := Rect2i()         # клетки без потолка: над ними ещё два яруса и стеклянная крыша
var floors_up := 2
var shop_names := ["МОДА", "ОБУВЬ", "СУМКИ", "ЛЕДИ", "ДЖИНСЫ", "ЧАСЫ", "ОПТИКА", "ПОДАРКИ", "ДЕТЯМ", "БЕЛЬЁ", "ПАРФЮМ", "СПОРТ"]
var rng := RandomNumberGenerator.new()


func at(col: float, row: float) -> Vector3:
	return Vector3((col + 0.5) * C, 0, (row + 0.5) * C)


func cell_of(c: int, r: int) -> String:
	if r < 0 or r >= MAP.size() or c < 0 or c >= MAP[r].length():
		return "#"
	return MAP[r][c]


func is_floor(c: int, r: int) -> bool:
	return not cell_of(c, r) in ["#", "S", "g", "V", "X", "f", "k"]


func _solid_look(c: int, r: int) -> bool:
	return cell_of(c, r) in ["S", "g", "V", "X", "f", "k"]


func mark(ch: String) -> Vector3:
	return marks[ch][0] if marks.has(ch) else Vector3.ZERO


func build_mall(fog := 0.03, ambient := 0.8) -> void:
	rng.seed = hash(str(MAP))
	chunk = 30.0
	cell = 0.75
	bounds = Rect2(0, 0, MAP[0].length() * C, MAP.size() * C)
	add_environment(fog, ambient, false, Color(0.02, 0.025, 0.035))
	env.ambient_light_color = Color(0.42, 0.44, 0.5)
	var floor_m = pbr(tex.floor, tex.floor_tint, 0.55)
	var wall_m = pbr(tex.wall, tex.wall_tint)
	var ceil_m = pbr(tex.ceil, tex.ceil_tint)
	var skirt = color_mat(Color(0.05, 0.05, 0.06), 0.5)
	var h = C * 0.5
	var shelf_list = []
	for r in MAP.size():
		for c in MAP[r].length():
			var ch = cell_of(c, r)
			var p = at(c, r)
			if ch == "#":
				add_wall(p.x - h, p.z - h, p.x + h, p.z + h)
				if is_floor(c - 1, r) or is_floor(c + 1, r) or is_floor(c, r - 1) or is_floor(c, r + 1) or _solid_look(c - 1, r) or _solid_look(c + 1, r) or _solid_look(c, r - 1) or _solid_look(c, r + 1):
					box(p + Vector3(0, H * 0.5, 0), Vector3(C, H, C), wall_m, false, 2.6)
					box(p + Vector3(0, 0.1, 0), Vector3(C + 0.03, 0.2, C + 0.03), skirt)
				continue
			quad(p + Vector3(-h, 0, -h), p + Vector3(h, 0, -h), p + Vector3(h, 0, h), p + Vector3(-h, 0, h), floor_m, tex.floor_uv)
			var open_sky = atrium.has_point(Vector2i(c, r))
			if not open_sky:
				quad(p + Vector3(-h, H, h), p + Vector3(h, H, h), p + Vector3(h, H, -h), p + Vector3(-h, H, -h), ceil_m, 2.4)
			if ch == "V":
				_vitrine(c, r, p)
				continue
			if ch == "X":
				add_wall(p.x - h, p.z - h, p.x + h, p.z + h, false)
				continue
			if ch == "k":
				_rack(p)
				continue
			if ch == "f":
				_freezer(p, cell_of(c, r - 1) == "f" or cell_of(c, r + 1) == "f")
				continue
			if ch == "S":
				shelf_list.append([p, cell_of(c - 1, r) == "S" or cell_of(c + 1, r) == "S"])
			elif ch == "g":
				_shopfront(p, is_floor(c - 1, r) and is_floor(c + 1, r))
			elif ch != "." and ch != ",":
				if not marks.has(ch):
					marks[ch] = []
				marks[ch].append(p)
			if not open_sky and ch != "S" and ch != "g" and ch != "," and (c + r * 2) % lamp_every == 0 and (c * 7 + r * 3) % 2 == 0:
				_tube(p, rng.randf() > lamp_dead)
	_shelves(shelf_list)
	if atrium.size.x > 0:
		_atrium()


# ---------- витрины ----------

var _shop_lights := 0

## Магазин за стеклом: зайти нельзя, но видно товар.
func _vitrine(c: int, r: int, p: Vector3) -> void:
	var h = C * 0.5
	add_wall(p.x - h, p.z - h, p.x + h, p.z + h, false)
	var key = hash("%d_%d" % [floori(c / 3.0), floori(r / 3.0)])
	var kind = absi(key) % 5
	var tints = [Color(0.95, 0.9, 0.82), Color(0.7, 0.75, 0.85), Color(0.85, 0.7, 0.68), Color(0.35, 0.34, 0.36), Color(0.8, 0.85, 0.78)]
	var inner = pbr("paintw", tints[absi(key / 7) % 2] * 0.55)
	var glass = color_mat(Color(0.5, 0.62, 0.7, 0.12), 0.03, 0.8)
	var metal = color_mat(Color(0.35, 0.36, 0.38), 0.3, 0.8)
	var band = color_mat([Color(0.5, 0.03, 0.05), Color(0.08, 0.1, 0.25), Color(0.06, 0.06, 0.07), Color(0.25, 0.06, 0.3), Color(0.04, 0.25, 0.2)][absi(key / 11) % 5], 0.35)
	var top = minf(3.1, H - 0.7)
	# низкий потолок магазина со светом
	box(p + Vector3(0, top + 0.05, 0), Vector3(C, 0.1, C), inner, false, 2.6)
	var closed = absi(key / 3) % 4 == 0
	if not closed:
		box(p + Vector3(0, top - 0.02, 0), Vector3(C * 0.5, 0.03, 0.2), glow_mat(Color(1.0, 0.93, 0.8), 1.8))
	for k in 4:
		var d = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)][k]
		var nc = c + int(d.x)
		var nr = r + int(d.z)
		var yaw = atan2(d.x, d.z)
		var b = Basis(Vector3.UP, yaw)
		if is_floor(nc, nr):
			var q = p + d * (h - 0.06)
			if closed:
				box(q + Vector3(0, top * 0.5, 0), Vector3(C - 0.1, top, 0.06), pbr("corr", Color(0.62, 0.64, 0.68), 0.5, 0.6), false, 1.4, yaw)
			else:
				box(q + Vector3(0, top * 0.5, 0), Vector3(C, top, 0.04), glass, false, 2.0, yaw)
				box(q + Vector3(0, 0.06, 0), Vector3(C, 0.12, 0.1), metal, false, 2.0, yaw)
			for s in [-0.5, 0.5]:
				box(q + b * Vector3(s * C, top * 0.5, 0), Vector3(0.09, top, 0.11), metal, false, 2.0, yaw)
			# фриз с вывеской
			box(q + Vector3(0, top + 0.35, 0.0), Vector3(C + 0.02, 0.7, 0.16), band, false, 2.0, yaw)
			if top + 0.7 < H:
				box(q + Vector3(0, (top + 0.7 + H) * 0.5, 0), Vector3(C, H - top - 0.7, 0.12), pbr(tex.wall, tex.wall_tint), false, 2.6, yaw)
			# название один раз на магазин
			if (c if d.z != 0.0 else r) % 3 == 1:
				_labels.append([shop_names[absi(key / 5) % shop_names.size()], q + Vector3(0, top + 0.35, 0) + d * 0.1, yaw, closed])
				if not closed and _shop_lights < 16:
					_shop_lights += 1
					var l = omni(p + Vector3(0, top - 0.5, 0), Color(1.0, 0.9, 0.75), 1.6, 5.0)
					l.distance_fade_enabled = true
					l.distance_fade_begin = 20.0
					l.distance_fade_length = 6.0
			if not closed:
				_goods(p, b, kind, top)
		elif cell_of(nc, nr) != "V":
			box(p + d * (h - 0.03) + Vector3(0, top * 0.5, 0), Vector3(C, top, 0.06), inner, false, 2.6, yaw)


var _labels: Array = []

func _goods(p: Vector3, b: Basis, kind: int, top: float) -> void:
	var metal = color_mat(Color(0.5, 0.5, 0.52), 0.3, 0.8)
	var yaw = b.get_euler().y
	var skin = color_mat(Color(0.62, 0.58, 0.52), 0.35)
	match kind:
		0, 1, 3:
			# манекены и вешалка
			for s in [-0.9, 0.6]:
				var o = p + b * Vector3(s, 0.12, C * 0.5 - 0.75)
				var cloth = color_mat(GOODS[rng.randi() % GOODS.size()], 0.5)
				rod(o + b * Vector3(-0.09, 0, 0), o + b * Vector3(-0.1, 0.85, 0), 0.05, 0.085, skin, 7)
				rod(o + b * Vector3(0.09, 0, 0), o + b * Vector3(0.1, 0.85, 0), 0.05, 0.085, skin, 7)
				rod(o + Vector3(0, 0.62, 0), o + Vector3(0, 1.08, 0), 0.25, 0.14, cloth, 9)
				rod(o + Vector3(0, 1.05, 0), o + Vector3(0, 1.48, 0), 0.14, 0.2, cloth, 9)
				rod(o + Vector3(0, 1.46, 0), o + Vector3(0, 1.56, 0), 0.2, 0.05, cloth, 9)
				rod(o + b * Vector3(-0.2, 1.46, 0), o + b * Vector3(-0.29, 0.86, 0.08), 0.045, 0.035, skin, 6)
				rod(o + b * Vector3(0.2, 1.46, 0), o + b * Vector3(0.27, 0.88, -0.05), 0.045, 0.035, skin, 6)
				rod(o + Vector3(0, 1.55, 0), o + Vector3(0, 1.64, 0), 0.045, 0.05, skin, 7)
				rod(o + Vector3(0, 1.62, 0), o + Vector3(0, 1.75, 0), 0.07, 0.1, skin, 8)
				rod(o + Vector3(0, 1.75, 0), o + Vector3(0, 1.87, 0), 0.1, 0.045, skin, 8)
				box(o - Vector3(0, 0.06, 0), Vector3(0.6, 0.1, 0.6), color_mat(Color(0.1, 0.1, 0.1), 0.3), false, 2.0, yaw)
			_hangers(p + b * Vector3(0, 0, -C * 0.5 + 0.7), b, C * 0.8)
		2:
			# обувь и сумки на полках
			for y in [0.5, 1.0, 1.5, 2.0]:
				box(p + b * Vector3(0, y, -C * 0.5 + 0.35), Vector3(C * 0.9, 0.04, 0.4), color_mat(Color(0.75, 0.72, 0.68), 0.4), false, 2.0, yaw)
				var x = -C * 0.4
				while x < C * 0.4:
					var w = rng.randf_range(0.16, 0.34)
					box(p + b * Vector3(x, y + 0.11, -C * 0.5 + 0.38), Vector3(w, rng.randf_range(0.1, 0.24), 0.24), color_mat(GOODS[rng.randi() % GOODS.size()], 0.5), false, 2.0, yaw)
					x += w + rng.randf_range(0.06, 0.2)
			box(p + b * Vector3(0, 0.3, C * 0.5 - 0.8), Vector3(C * 0.5, 0.6, 0.6), color_mat(Color(0.7, 0.68, 0.64), 0.4), false, 2.0, yaw)
			box(p + b * Vector3(0.2, 0.72, C * 0.5 - 0.8), Vector3(0.36, 0.25, 0.18), color_mat(Color(0.35, 0.12, 0.06), 0.4), false, 2.0, yaw)
		4:
			# прилавок с подсветкой
			box(p + b * Vector3(0, 0.5, C * 0.5 - 0.9), Vector3(C * 0.8, 1.0, 0.5), color_mat(Color(0.12, 0.12, 0.14), 0.3, 0.3), false, 2.0, yaw)
			box(p + b * Vector3(0, 1.02, C * 0.5 - 0.9), Vector3(C * 0.78, 0.04, 0.46), glow_mat(Color(0.8, 0.9, 1.0), 0.9), false, 2.0, yaw)
			for k in 9:
				box(p + b * Vector3(-C * 0.35 + k * C * 0.088, 1.08, C * 0.5 - 0.9), Vector3(0.08, 0.07, 0.12), metal, false, 2.0, yaw)


func _hangers(o: Vector3, b: Basis, length: float) -> void:
	var metal = color_mat(Color(0.5, 0.5, 0.52), 0.3, 0.8)
	var yaw = b.get_euler().y
	rod(o + b * Vector3(-length * 0.5, 1.5, 0), o + b * Vector3(length * 0.5, 1.5, 0), 0.018, 0.018, metal, 6)
	for s in [-0.5, 0.5]:
		rod(o + b * Vector3(length * s, 0, 0), o + b * Vector3(length * s, 1.5, 0), 0.018, 0.018, metal, 6)
	var x = -length * 0.5 + 0.1
	while x < length * 0.5 - 0.05:
		box(o + b * Vector3(x, 1.05 + rng.randf_range(-0.05, 0.05), 0), Vector3(0.05, rng.randf_range(0.6, 0.95), 0.42), color_mat(GOODS[rng.randi() % GOODS.size()], 0.5), false, 2.0, yaw + rng.randf_range(-0.12, 0.12))
		x += rng.randf_range(0.08, 0.17)


## Вешалка с одеждой посреди магазина.
func _rack(p: Vector3) -> void:
	_hangers(p, Basis.IDENTITY, 1.8)
	add_wall(p.x - 0.95, p.z - 0.25, p.x + 0.95, p.z + 0.25, false)


## Морозильный ларь со стеклянной крышкой.
func _freezer(p: Vector3, along_z: bool) -> void:
	var s = Vector3(1.3, 0.85, C) if along_z else Vector3(C, 0.85, 1.3)
	box(p + Vector3(0, 0.43, 0), s, color_mat(Color(0.78, 0.8, 0.82), 0.3, 0.1))
	box(p + Vector3(0, 0.1, 0), s + Vector3(0.02, -0.65, 0.02), color_mat(Color(0.1, 0.1, 0.12), 0.5))
	box(p + Vector3(0, 0.87, 0), s - Vector3(0.2, 0.83, 0.1), color_mat(Color(0.6, 0.8, 0.9, 0.35), 0.04, 0.5))
	for i in 9:
		box(p + Vector3((rng.randf() - 0.5) * (s.x - 0.5), 0.84, (rng.randf() - 0.5) * (s.z - 0.4)), Vector3(0.24, 0.05, 0.16), color_mat(GOODS[rng.randi() % GOODS.size()], 0.5), false, 2.0, rng.randf() * 3.0)
	add_wall(p.x - s.x * 0.5, p.z - s.z * 0.5, p.x + s.x * 0.5, p.z + s.z * 0.5, false)


## Надписи ставятся после commit().
func put_labels() -> void:
	for l in _labels:
		var t = label3d(l[0], l[1], l[2], 0.42, Color(0.25, 0.25, 0.25) if l[3] else Color(1.0, 0.95, 0.85), "ui")
		t.shaded = false
		t.visibility_range_end = 40.0


# ---------- атриум ----------

func _atrium() -> void:
	var a = Vector2(atrium.position) * C
	var e = Vector2(atrium.end) * C
	var cream = pbr("paintw", Color(1.2, 1.05, 0.8))
	var under = pbr("oceil", Color(0.8, 0.72, 0.6))
	var chrome = color_mat(Color(0.7, 0.72, 0.75), 0.18, 0.95)
	var pane = color_mat(Color(0.6, 0.72, 0.78, 0.14), 0.03, 0.8)
	var teal = color_mat(Color(0.02, 0.3, 0.42), 0.5)
	var deep = 3.6
	var sides = [[Vector3(a.x, 0, a.y), Vector3(e.x, 0, a.y), Vector3(0, 0, -1)], [Vector3(e.x, 0, a.y), Vector3(e.x, 0, e.y), Vector3(1, 0, 0)], [Vector3(e.x, 0, e.y), Vector3(a.x, 0, e.y), Vector3(0, 0, 1)], [Vector3(a.x, 0, e.y), Vector3(a.x, 0, a.y), Vector3(-1, 0, 0)]]
	var top = H * (floors_up + 1)
	for s in sides:
		var along: Vector3 = s[1] - s[0]
		var length = along.length()
		along = along.normalized()
		var back: Vector3 = s[2]
		var yaw = atan2(-back.x, -back.z)
		var mid: Vector3 = (s[0] + s[1]) * 0.5
		for f in range(1, floors_up + 1):
			var y = H * f
			# край перекрытия, пол и потолок галереи
			box(mid + back * 0.15 + Vector3(0, y - 0.1, 0), Vector3(length + 0.3, 1.0, 0.3), cream, false, 2.6, yaw)
			box(mid + back * (deep * 0.5) + Vector3(0, y + 0.3, 0), Vector3(length, 0.12, deep), cream, false, 2.6, yaw)
			box(mid + back * (deep * 0.5) + Vector3(0, y + H - 0.65, 0), Vector3(length, 0.1, deep), under, false, 2.6, yaw)
			# перила: стекло и хром
			box(mid + back * 0.12 + Vector3(0, y + 0.85, 0), Vector3(length, 0.85, 0.02), pane, false, 2.0, yaw)
			rod(s[0] + back * 0.12 + Vector3(0, y + 1.32, 0), s[1] + back * 0.12 + Vector3(0, y + 1.32, 0), 0.035, 0.035, chrome, 7)
			var n = int(length / 2.0)
			for i in n + 1:
				var q: Vector3 = s[0] + along * (length * i / n) + back * 0.12 + Vector3(0, y + 0.4, 0)
				rod(q, q + Vector3(0, 0.92, 0), 0.02, 0.02, chrome, 5)
			# магазины в глубине яруса
			var m = int(length / 5.0)
			for i in m:
				var q2: Vector3 = s[0] + along * (length * (i + 0.5) / m) + back * (deep - 0.05) + Vector3(0, y, 0)
				var w = length / m
				var lit = rng.randf() < 0.45
				box(q2 + Vector3(0, 1.7, 0), Vector3(w - 0.4, 2.6, 0.08), glow_mat(Color(1.0, 0.86, 0.62), 0.28) if lit else color_mat(Color(0.03, 0.035, 0.045), 0.08, 0.6), false, 2.0, yaw)
				box(q2 + Vector3(0, 3.3, 0) - back * 0.05, Vector3(w - 0.3, 0.6, 0.12), color_mat([Color(0.4, 0.03, 0.05), Color(0.06, 0.08, 0.2), Color(0.05, 0.05, 0.06)][rng.randi() % 3], 0.4), false, 2.0, yaw)
				if lit:
					_labels.append([shop_names[rng.randi() % shop_names.size()], q2 + Vector3(0, 3.3, 0) - back * 0.13, yaw, false])
				rod(s[0] + along * (length * i / m) + back * 0.9 + Vector3(0, y + 0.3, 0), s[0] + along * (length * i / m) + back * 0.9 + Vector3(0, y + H - 0.6, 0), 0.25, 0.25, cream, 10)
		# бирюзовый пояс под крышей
		box(mid + back * 0.1 + Vector3(0, top + 0.1, 0), Vector3(length + 0.2, 1.3, 0.2), teal, false, 2.0, yaw)
	# стеклянная крыша шатром
	var c0 = Vector3((a.x + e.x) * 0.5, top + 5.0, (a.y + e.y) * 0.5)
	var white = color_mat(Color(0.75, 0.77, 0.8), 0.4, 0.3)
	var night = color_mat(Color(0.03, 0.045, 0.09), 0.12, 0.4, Color(0.08, 0.12, 0.25), 0.5)
	var ridge = (e.x - a.x - (e.y - a.y)) * 0.5
	var r0 = c0 - Vector3(maxf(ridge, 0.0), 0, 0)
	var r1 = c0 + Vector3(maxf(ridge, 0.0), 0, 0)
	var k0 = Vector3(a.x, top + 0.7, a.y)
	var k1 = Vector3(e.x, top + 0.7, a.y)
	var k2 = Vector3(e.x, top + 0.7, e.y)
	var k3 = Vector3(a.x, top + 0.7, e.y)
	for q in [[r1, r0, k0, k1], [r0, r1, k2, k3], [r0, r0, k3, k0], [r1, r1, k1, k2]]:
		quad(q[0], q[1], q[2], q[3], night, 4.0)
		for i in 9:
			var t = i / 8.0
			rod(q[2].lerp(q[3], t), q[1].lerp(q[0], t), 0.06, 0.06, white, 5)
		for i in range(1, 4):
			var t = i / 4.0
			rod(q[2].lerp(q[1], t), q[3].lerp(q[0], t), 0.045, 0.045, white, 5)
	rod(r0, r1, 0.12, 0.12, white, 6)


## Стеклянная башня панорамного лифта.
func lift_tower(p: Vector3, height: float, cab_y: float) -> void:
	var steel = color_mat(Color(0.78, 0.8, 0.83), 0.25, 0.8)
	var pane = color_mat(Color(0.6, 0.72, 0.78, 0.16), 0.03, 0.8)
	var n = 8
	for i in n:
		var g = TAU * i / n
		var o = Vector3(cos(g), 0, sin(g)) * 1.25
		rod(p + o, p + o + Vector3(0, height, 0), 0.06, 0.06, steel, 6)
		var g2 = TAU * (i + 1) / n
		var o2 = Vector3(cos(g2), 0, sin(g2)) * 1.25
		var y = 0.1
		while y <= height:
			rod(p + o + Vector3(0, y, 0), p + o2 + Vector3(0, y, 0), 0.035, 0.035, steel, 5)
			y += 2.3
		# остекление нижнего яруса
		quad(p + o + Vector3(0, 2.4, 0), p + o2 + Vector3(0, 2.4, 0), p + o2, p + o, pane)
	rod(p + Vector3(0, cab_y, 0), p + Vector3(0, cab_y + 0.15, 0), 1.05, 1.05, steel, 16)
	rod(p + Vector3(0, cab_y + 2.35, 0), p + Vector3(0, cab_y + 2.6, 0), 1.05, 0.8, steel, 16)
	rod(p + Vector3(0, cab_y + 0.15, 0), p + Vector3(0, cab_y + 2.35, 0), 1.0, 1.0, pane, 16)
	box(p + Vector3(0, cab_y + 2.32, 0), Vector3(0.5, 0.04, 0.5), glow_mat(Color(1.0, 0.9, 0.7), 2.5))


## Эскалатор от пола до яруса: from — нижняя ступень, to — верхняя.
func escalator(from: Vector3, to: Vector3, width := 1.1) -> void:
	var d = to - from
	var flat = Vector3(d.x, 0, d.z)
	var yaw = atan2(flat.x, flat.z)
	var b = Basis(Vector3.UP, yaw)
	var dark = color_mat(Color(0.09, 0.09, 0.1), 0.45, 0.6)
	var steel = color_mat(Color(0.62, 0.64, 0.67), 0.22, 0.9)
	var rubber = color_mat(Color(0.02, 0.02, 0.02), 0.5)
	var yellow = color_mat(Color(0.7, 0.55, 0.05), 0.6)
	var n = int(flat.length() / 0.42)
	for i in n:
		var q = from + d * ((i + 0.5) / n)
		box(q - Vector3(0, 0.1, 0), Vector3(width, d.y / n + 0.02, flat.length() / n + 0.02), dark, false, 1.0, yaw)
		box(q + Vector3(0, d.y / n * 0.5 - 0.1, 0) - b * Vector3(0, 0, flat.length() / n * 0.5 - 0.03), Vector3(width, 0.012, 0.05), yellow, false, 1.0, yaw)
	for s in [-1.0, 1.0]:
		var o = b * Vector3(s * (width * 0.5 + 0.12), 0, 0)
		var a0 = from + o
		var a1 = to + o
		quad(a1 + Vector3(0, 0.95, 0), a0 + Vector3(0, 0.95, 0), a0 - Vector3(0, 0.45, 0), a1 - Vector3(0, 0.45, 0), steel, 2.0)
		quad(a0 + Vector3(0, 0.95, 0), a1 + Vector3(0, 0.95, 0), a1 - Vector3(0, 0.45, 0), a0 - Vector3(0, 0.45, 0), steel, 2.0)
		rod(a0 + Vector3(0, 1.0, 0), a1 + Vector3(0, 1.0, 0), 0.055, 0.055, rubber, 6)
		rod(a0 + Vector3(0, 1.0, 0), a0 + Vector3(0, 1.0, 0) - b * Vector3(0, 0, 0.9), 0.055, 0.055, rubber, 6)
		box(a0 + Vector3(0, 0.45, 0) - b * Vector3(0, 0, 0.45), Vector3(0.06, 0.95, 0.9), steel, false, 2.0, yaw)
	# низ закрыт лентой
	for y in [0.55, 0.85]:
		box(from + Vector3(0, y, 0) - b * Vector3(0, 0, 0.5), Vector3(width + 0.2, 0.09, 0.02), yellow, false, 1.0, yaw)


## Открытые белые фермы под потолком гипермаркета.
func trusses(y: float, every: float) -> void:
	var white = color_mat(Color(0.5, 0.52, 0.54), 0.5, 0.3)
	var w = bounds.size.x
	var z = every
	while z < bounds.size.y:
		rod(Vector3(0, y, z), Vector3(w, y, z), 0.06, 0.06, white, 5)
		rod(Vector3(0, y + 1.0, z), Vector3(w, y + 1.0, z), 0.07, 0.07, white, 5)
		var x = 0.0
		var up = true
		while x < w - 0.1:
			rod(Vector3(x, y if up else y + 1.0, z), Vector3(x + 1.6, y + 1.0 if up else y, z), 0.03, 0.03, white, 4)
			up = not up
			x += 1.6
		z += every


func _tube(p: Vector3, on: bool) -> void:
	var q = p + Vector3(0, (lamp_y if lamp_y > 0.0 else H) - 0.06, 0)
	var b = BoxMesh.new()
	b.size = lamp_size
	var mi = mesh(b, q, glow_mat(lamp_color, 2.6) if on else color_mat(Color(0.12, 0.12, 0.13), 0.5))
	if not on:
		return
	var l = omni(q - Vector3(0, 1.3, 0), lamp_color, 4.5, 11.5, false, rng.randf() < 0.3)
	l.distance_fade_enabled = true
	l.distance_fade_begin = 24.0
	l.distance_fade_length = 8.0
	lamps.append({"light": l, "mesh": mi, "pos": q, "on": glow_mat(lamp_color, 2.6), "off": color_mat(Color(0.12, 0.12, 0.13), 0.5)})


func power(on: bool) -> void:
	for l in lamps:
		l.light.visible = on
		l.mesh.material_override = l.on if on else l.off


func _shopfront(p: Vector3, along_z: bool) -> void:
	var glass = color_mat(Color(0.45, 0.6, 0.7, 0.13), 0.03, 0.8)
	var metal = color_mat(Color(0.3, 0.32, 0.35), 0.35, 0.8)
	var s = Vector3(0.05, H - 0.9, C) if along_z else Vector3(C, H - 0.9, 0.05)
	box(p + Vector3(0, (H - 0.9) * 0.5, 0), s, glass)
	box(p + Vector3(0, H - 0.45, 0), Vector3(0.3, 0.9, C) if along_z else Vector3(C, 0.9, 0.3), pbr(tex.wall, tex.wall_tint), false, 2.6)
	for k in [-0.5, 0.5]:
		box(p + Vector3(0 if along_z else k * C, (H - 0.9) * 0.5, k * C if along_z else 0), Vector3(0.08, H - 0.9, 0.08), metal)
	var w = Vector2(0.12, C * 0.5) if along_z else Vector2(C * 0.5, 0.12)
	add_wall(p.x - w.x, p.z - w.y, p.x + w.x, p.z + w.y, false)


const GOODS = [Color(0.42, 0.16, 0.13), Color(0.2, 0.27, 0.38), Color(0.5, 0.4, 0.22), Color(0.22, 0.33, 0.23), Color(0.5, 0.47, 0.42), Color(0.33, 0.24, 0.2)]

func _shelves(list: Array) -> void:
	var steel = color_mat(Color(0.42, 0.44, 0.46), 0.45, 0.6)
	var groups := {}
	for s in list:
		var p: Vector3 = s[0]
		var x: bool = s[1]
		var b = Basis.IDENTITY if x else Basis(Vector3.UP, PI / 2.0)
		box(p + Vector3(0, 1.1, 0), Vector3(C, 2.2, 0.06) if x else Vector3(0.06, 2.2, C), steel)
		for y in [0.12, 0.65, 1.18, 1.71]:
			box(p + Vector3(0, y, 0), Vector3(C, 0.04, 1.1) if x else Vector3(1.1, 0.04, C), steel)
		for y in [0.14, 0.67, 1.2, 1.73]:
			for side in [-1.0, 1.0]:
				box(p + b * Vector3(0, y - 0.01, side * 0.56), Vector3(C, 0.045, 0.012) if x else Vector3(0.012, 0.045, C), color_mat(Color(0.75, 0.72, 0.6), 0.6))
		var w = Vector2(C * 0.5, 0.58) if x else Vector2(0.58, C * 0.5)
		add_wall(p.x - w.x, p.z - w.y, p.x + w.x, p.z + w.y)
		for y in [0.14, 0.67, 1.2, 1.73]:
			for side in [-1.0, 1.0]:
				var u = -C * 0.5 + 0.1
				while u < C * 0.5 - 0.15:
					var bw = rng.randf_range(0.12, 0.3)
					var bh = rng.randf_range(0.14, 0.42)
					if rng.randf() < 0.72:
						var k = (int(p.x / C) * 3 + int(y * 2.0) + (1 if side > 0.0 else 0) + (rng.randi() % 2)) % 8
						var key = "%d_%d_%d" % [floori(p.x / 18.0), floori(p.z / 18.0), k]
						if not groups.has(key):
							groups[key] = []
						var o = p + b * Vector3(u + bw * 0.5, y + bh * 0.5, side * 0.3)
						groups[key].append(Transform3D(b.scaled_local(Vector3(bw * 0.9, bh, rng.randf_range(0.2, 0.42))), o))
					u += bw + 0.02
	var unit = BoxMesh.new()
	unit.size = Vector3.ONE
	for key in groups:
		var m = unit.duplicate()
		var pack = StandardMaterial3D.new()
		pack.albedo_texture = load("res://assets/tex/pack%d_c.jpg" % int(key.split("_")[2]))
		pack.albedo_color = Color(0.72, 0.72, 0.72)
		pack.roughness = 0.55
		m.material = pack
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = groups[key].size()
		for i in groups[key].size():
			mm.set_instance_transform(i, groups[key][i])
		var mi = MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 45.0
		add_child(mi)


## Вывеска отдела под потолком: видно с двух сторон.
func hang_sign(text: String, p: Vector3, yaw := 0.0, color := Color(0.9, 0.9, 0.85)) -> void:
	for k in 2:
		var l = label3d(text, p + Vector3(0, 3.3, 0) + Basis(Vector3.UP, yaw + PI * k) * Vector3(0, 0, 0.05), yaw + PI * k, 0.55, color, "ui")
		l.shaded = false
	box(p + Vector3(0, 3.3, 0), Vector3(text.length() * 0.42 + 0.5, 0.85, 0.06), color_mat(Color(0.25, 0.02, 0.03), 0.4), false, 2.0, yaw)


func say_note(id: String, p: Vector3, title: String, text: String, after := Callable()) -> void:
	var n = Node3D.new()
	n.position = p + Vector3(0, 0.03, 0)
	add_child(n)
	var b = BoxMesh.new()
	b.size = Vector3(0.24, 0.01, 0.32)
	mesh(b, Vector3.ZERO, color_mat(Color(0.8, 0.77, 0.68), 0.9), n)
	var l = OmniLight3D.new()
	l.light_color = Color(1.0, 0.9, 0.7)
	l.light_energy = 0.6
	l.omni_range = 2.0
	l.position.y = 0.6
	n.add_child(l)
	add_spot(id, p, 1.7, "Поднять записку", func():
		remove_spot(id)
		n.queue_free()
		await main.note(title, text)
		if after.is_valid():
			after.call(), "pull", {"dir": Vector2(0, -1), "need": 0.8, "y": 0.3})


func update(_delta: float) -> void:
	pass
