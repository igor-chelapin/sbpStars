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
var rng := RandomNumberGenerator.new()


func at(col: float, row: float) -> Vector3:
	return Vector3((col + 0.5) * C, 0, (row + 0.5) * C)


func cell_of(c: int, r: int) -> String:
	if r < 0 or r >= MAP.size() or c < 0 or c >= MAP[r].length():
		return "#"
	return MAP[r][c]


func is_floor(c: int, r: int) -> bool:
	return not cell_of(c, r) in ["#", "S", "g"]


func mark(ch: String) -> Vector3:
	return marks[ch][0] if marks.has(ch) else Vector3.ZERO


func build_mall(fog := 0.03, ambient := 0.8) -> void:
	rng.seed = hash(str(MAP))
	chunk = 18.0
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
				if is_floor(c - 1, r) or is_floor(c + 1, r) or is_floor(c, r - 1) or is_floor(c, r + 1) or cell_of(c - 1, r) in ["S", "g"] or cell_of(c + 1, r) in ["S", "g"] or cell_of(c, r - 1) in ["S", "g"] or cell_of(c, r + 1) in ["S", "g"]:
					box(p + Vector3(0, H * 0.5, 0), Vector3(C, H, C), wall_m, false, 2.6)
					box(p + Vector3(0, 0.1, 0), Vector3(C + 0.03, 0.2, C + 0.03), skirt)
				continue
			quad(p + Vector3(-h, 0, -h), p + Vector3(h, 0, -h), p + Vector3(h, 0, h), p + Vector3(-h, 0, h), floor_m, tex.floor_uv)
			quad(p + Vector3(-h, H, h), p + Vector3(h, H, h), p + Vector3(h, H, -h), p + Vector3(-h, H, -h), ceil_m, 2.4)
			if ch == "S":
				shelf_list.append([p, cell_of(c - 1, r) == "S" or cell_of(c + 1, r) == "S"])
			elif ch == "g":
				_shopfront(p, is_floor(c - 1, r) and is_floor(c + 1, r))
			elif ch != "." and ch != ",":
				if not marks.has(ch):
					marks[ch] = []
				marks[ch].append(p)
			if ch != "S" and ch != "g" and ch != "," and (c + r * 2) % lamp_every == 0 and (c * 7 + r * 3) % 2 == 0:
				_tube(p, rng.randf() > lamp_dead)
	_shelves(shelf_list)


func _tube(p: Vector3, on: bool) -> void:
	var q = p + Vector3(0, H - 0.06, 0)
	var b = BoxMesh.new()
	b.size = Vector3(1.3, 0.06, 0.28)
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
		var w = Vector2(C * 0.5, 0.58) if x else Vector2(0.58, C * 0.5)
		add_wall(p.x - w.x, p.z - w.y, p.x + w.x, p.z + w.y)
		for y in [0.14, 0.67, 1.2, 1.73]:
			for side in [-1.0, 1.0]:
				var u = -C * 0.5 + 0.1
				while u < C * 0.5 - 0.15:
					var bw = rng.randf_range(0.12, 0.3)
					var bh = rng.randf_range(0.14, 0.42)
					if rng.randf() < 0.72:
						var k = rng.randi() % GOODS.size()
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
		m.material = pbr("cardboard", GOODS[int(key.split("_")[2])] * 1.5, 0.8)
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
