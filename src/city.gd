extends "res://src/world.gd"
## Кусок настоящего Тамбова: дома, улицы и скверы по данным OpenStreetMap.

const Ghoul = preload("res://src/ghoul.gd")

var main
var map := {}
var mask: Image
var half := 200.0
var start_pos := Vector3.ZERO
var start_yaw := 0.0
var lamps: Array = []
var facades: Array = []        # материалы фасадов: можно погасить все окна разом
var focus := Vector2.ZERO      # вокруг этой точки детали подробнее
var rng := RandomNumberGenerator.new()
var _rain: GPUParticles3D
var _trees: Array = []


static func map_path(name_: String) -> String:
	for d in ["res://private/", "res://assets/maps/"]:
		if FileAccess.file_exists(d + name_ + ".json"):
			return d + name_
	return "res://assets/maps/bell"


func city(name_: String, radius := 190.0, opts := {}) -> void:
	rng.seed = hash(name_)
	chunk = 36.0
	var path = map_path(name_)
	map = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	half = map.half
	var tex: Texture2D = load(path + "_mask.png")
	mask = tex.get_image()
	bounds = Rect2(-radius, -radius, radius * 2.0, radius * 2.0)
	_city_ground(tex, opts.get("path_tex", "cobble"))
	for b in map.buildings:
		# киоски и пристройки прямо перед входом не нужны
		if opts.has("keep_clear") and b.a < 400 and _pt(b.p[0]).distance_to(opts.keep_clear) < 42.0:
			continue
		_building(b, opts)
	for f in map.fences:
		if opts.get("no_fences", false):
			break
		if opts.get("fence", "") == "iron":
			_iron_fence(f)
		else:
			_concrete_fence(f)
	_far_water()
	if opts.get("private_fences", true):
		_yard_fences()
	_lamps(opts.get("lamp_step", 34.0), opts.get("lamp_dead", 0.35))


func finish_city(trees := 90) -> void:
	commit()
	_plant(trees)
	_leaves()


func _pt(a) -> Vector2:
	return Vector2(a[0], a[1])


## Что под ногами: x — асфальт, y — дорожка, z — газон.
func ground_at(p: Vector2) -> Color:
	var s = mask.get_width()
	var q = Vector2i(((p / (half * 2.0)) + Vector2(0.5, 0.5)) * s)
	if q.x < 0 or q.y < 0 or q.x >= s or q.y >= s:
		return Color(0, 0, 1)
	return mask.get_pixelv(q)


func _city_ground(tex: Texture2D, path_tex: String) -> void:
	var m = ShaderMaterial.new()
	m.shader = load("res://shaders/city_ground.gdshader")
	m.set_shader_parameter("mask", tex)
	m.set_shader_parameter("half_size", half)
	for k in [["asphalt", "asphalt"], ["path", path_tex], ["grass", "leafground"]]:
		m.set_shader_parameter(k[0] + "_c", load("res://assets/tex/%s_c.jpg" % k[1]))
		m.set_shader_parameter(k[0] + "_n", load("res://assets/tex/%s_n.jpg" % k[1]))
	m.set_shader_parameter("noise_tex", noise_texture(21, 0.018))
	var s = 36.0
	var n = int(ceil(half / s))
	for ix in range(-n, n):
		for iz in range(-n, n):
			quad(Vector3(ix * s, 0, iz * s), Vector3(ix * s + s, 0, iz * s), Vector3(ix * s + s, 0, iz * s + s), Vector3(ix * s, 0, iz * s + s), m)


# ---------- дома ----------

const STYLES := {
	"silicate": ["brickold", Color(1.0, 0.93, 0.85), 2.2, 0.0],
	"red": ["brickred", Color(0.78, 0.68, 0.66), 2.0, 0.0],
	"panel": ["bunker", Color(0.72, 0.72, 0.75), 3.4, 1.0],
	"plaster": ["plaster4", Color(0.85, 0.74, 0.5), 3.0, 0.0],
	"old": ["plaster3", Color(0.8, 0.66, 0.5), 3.0, 0.0],
	"wood": ["planks2", Color(0.9, 0.85, 0.7), 1.8, 0.0],
	"woodgreen": ["planks2", Color(0.45, 0.75, 0.55), 1.8, 0.0],
	"woodblue": ["planks2", Color(0.45, 0.62, 0.9), 1.8, 0.0],
	"mall": ["metal", Color(0.75, 0.75, 0.8), 4.0, 0.0],
	"garage": ["brickred", Color(0.5, 0.45, 0.45), 2.0, 0.0],
	"stone": ["stonep", Color(0.95, 0.88, 0.74), 2.6, 0.0],
	"whitep": ["paintw", Color(1.05, 1.05, 1.05), 3.2, 1.0],
	"greyp": ["paintw", Color(0.62, 0.63, 0.66), 3.2, 1.0],
	"church": ["plaster4", Color(1.0, 0.98, 0.94), 3.0, 0.0],
}


func facade_mat(style: String, glass := false) -> ShaderMaterial:
	var key = "f_%s_%s" % [style, glass]
	if _mats.has(key):
		return _mats[key]
	var st = STYLES[style]
	var m = ShaderMaterial.new()
	m.shader = load("res://shaders/facade.gdshader")
	m.set_shader_parameter("wall_c", load("res://assets/tex/%s_c.jpg" % st[0]))
	m.set_shader_parameter("wall_n", load("res://assets/tex/%s_n.jpg" % st[0]))
	m.set_shader_parameter("noise_tex", noise_texture(5, 0.02))
	m.set_shader_parameter("tint", st[1])
	m.set_shader_parameter("tex_scale", st[2])
	m.set_shader_parameter("seams", st[3])
	var low = style.begins_with("wood")
	m.set_shader_parameter("plinth", 0.35 if low or glass else 0.9)
	m.set_shader_parameter("win", Vector2(0.95, 1.15) if low else Vector2(1.35, 1.45))
	m.set_shader_parameter("lit_p", 0.07 if low else 0.085)
	m.set_shader_parameter("glass_wall", 1.0 if glass else 0.0)
	if low:
		m.set_shader_parameter("frame_col", Color(0.75, 0.78, 0.85))
	_mats[key] = m
	facades.append(m)
	return m


## Погасить или зажечь окна всего района (1 — как обычно, 0 — темнота).
func windows(power: float) -> void:
	for m in facades:
		m.set_shader_parameter("power", power)


func wall_quad(a: Vector2, b: Vector2, h: float, m: Material, floors: int, fh: float, seed_: float, wins := true, y0 := 0.0) -> void:
	var length = a.distance_to(b)
	var bays = maxf(1.0, roundf((length - 0.6) / (3.1 if fh > 2.5 and fh < 3.5 else 4.0)))
	if fh <= 2.5:
		bays = maxf(1.0, roundf(length / 2.6))
	var bw = length / bays
	var has = wins and length > 2.4
	var c = Color(floors / 20.0, bw / 10.0, 1.0 if has else 0.0, fh / 5.0)
	var right = Vector3(b.x - a.x, 0, b.y - a.y) / length
	var n = Vector3(-right.z, 0, right.x)
	# длинные стены режем, чтобы лампы освещали их по частям
	var parts = maxi(1, int(ceil(length / 24.0)))
	for i in parts:
		var k0 = float(i) / parts
		var k1 = float(i + 1) / parts
		var p0 = a.lerp(b, k0)
		var p1 = a.lerp(b, k1)
		var st = _tool(m, Vector3((p0.x + p1.x) * 0.5, 0, (p0.y + p1.y) * 0.5))
		var v = [Vector3(p0.x, h, p0.y), Vector3(p1.x, h, p1.y), Vector3(p1.x, y0, p1.y), Vector3(p0.x, y0, p0.y)]
		var us = [k0, k1, k1, k0]
		for j in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_color(c)
			st.set_uv(Vector2(us[j] * bays, v[j].y))
			st.set_uv2(Vector2(us[j] * length, seed_))
			st.add_vertex(v[j])


func tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, m: Material, uv := 2.0) -> void:
	var st = _tool(m, a)
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t = b
		b = c
		c = t
	for p in [a, b, c]:
		_vert(st, p, n, Vector2(p.x, p.z) / uv)


func _ring(src: Array) -> PackedVector2Array:
	var pts = PackedVector2Array()
	var area = 0.0
	for i in src.size():
		var a = _pt(src[i])
		var b = _pt(src[(i + 1) % src.size()])
		if pts.is_empty() or pts[-1].distance_to(a) > 0.05:
			pts.append(a)
		area += a.x * b.y - b.x * a.y
	if area > 0.0:
		pts.reverse()
	return pts


func _style(b: Dictionary, small: bool) -> String:
	if b.k in ["garage", "garages", "service", "kiosk", "industrial", "construction", "roof"]:
		return "garage"
	if small:
		return ["wood", "woodgreen", "woodblue", "red", "wood"][rng.randi() % 5]
	if b.k in ["commercial", "retail", "mall"] or b.a > 5000:
		return "mall"
	if b.l >= 8:
		return "panel"
	if b.k == "apartments":
		return "silicate" if b.l <= 4 else "panel" if b.l > 5 else "red"
	return ["plaster", "old", "red", "plaster"][rng.randi() % 4]


func _building(b: Dictionary, opts: Dictionary) -> void:
	var pts = _ring(b.p)
	if pts.size() < 3:
		return
	var small: bool = b.l == 1 and b.a < 330
	var style: String = opts.get("styles", {}).get(b.h, _style(b, small))
	var mall: bool = style in ["mall", "stone", "whitep", "greyp"]
	var fh = 4.6 if mall else (2.4 if small else 2.8)
	var h = b.l * fh + (0.9 if not small else 0.55)
	if b.n == "Колокольня":
		_bell_tower(pts)
		add_poly(pts)
		return
	if b.k == "cathedral":
		_cathedral(pts)
		add_poly(pts)
		return
	var seed_ = rng.randf() * 50.0
	var m = facade_mat(style)
	var glass = facade_mat(style, true) if style == "mall" else m
	var wins = not style in ["garage", "stone", "whitep", "greyp"]
	var n = pts.size()
	for i in n:
		var a = pts[i]
		var c = pts[(i + 1) % n]
		if a.distance_to(c) < 0.1:
			continue
		wall_quad(a, c, h, glass if mall and a.distance_to(c) > 12.0 else m, b.l, fh, seed_, wins)
	add_poly(pts)
	var roof = pbr("corr", [Color(0.32, 0.2, 0.18), Color(0.3, 0.32, 0.34), Color(0.22, 0.3, 0.26)][rng.randi() % 3], 0.75, 0.3)
	if n == 4 and b.l <= 5 and b.a < 1600 and not mall and style != "garage":
		_gable(pts, h, 2.0 if not small else 2.3, roof, m, seed_)
	else:
		var cap = pbr("bunker", Color(0.2, 0.2, 0.22))
		var ids = Geometry2D.triangulate_polygon(pts)
		for i in range(0, ids.size(), 3):
			tri(Vector3(pts[ids[i]].x, h, pts[ids[i]].y), Vector3(pts[ids[i + 1]].x, h, pts[ids[i + 1]].y), Vector3(pts[ids[i + 2]].x, h, pts[ids[i + 2]].y), Vector3.UP, cap)
		for i in n:
			var a = pts[i]
			var c = pts[(i + 1) % n]
			if a.distance_to(c) > 0.5:
				var mid = (a + c) * 0.5
				box(Vector3(mid.x, h + 0.15, mid.y), Vector3(a.distance_to(c), 0.5, 0.3), cap, false, 2.0, -(c - a).angle())
	if mall and b.n != "" and not opts.get("no_signs", false):
		_sign(b.n, pts, h)


func _gable(pts: PackedVector2Array, h: float, rise: float, roof: Material, wall: Material, seed_: float) -> void:
	var p = pts
	if p[0].distance_to(p[1]) < p[1].distance_to(p[2]):
		p = PackedVector2Array([pts[1], pts[2], pts[3], pts[0]])
	# p0-p1 и p2-p3 — длинные стороны
	var ax = (p[1] - p[0]).normalized()
	var over = 0.45
	var r0 = (p[0] + p[3]) * 0.5
	var r1 = (p[1] + p[2]) * 0.5
	var out = (p[0] - p[3]).normalized() * over
	var V = func(q: Vector2, y: float) -> Vector3: return Vector3(q.x, y, q.y)
	var drop = rise * over / (p[0].distance_to(p[3]) * 0.5)
	var e0 = p[0] + out - ax * over
	var e1 = p[1] + out + ax * over
	var e2 = p[2] - out + ax * over
	var e3 = p[3] - out - ax * over
	var t0 = r0 - ax * over
	var t1 = r1 + ax * over
	quad(V.call(t0, h + rise), V.call(t1, h + rise), V.call(e1, h - drop), V.call(e0, h - drop), roof, 2.0)
	quad(V.call(t1, h + rise), V.call(t0, h + rise), V.call(e3, h - drop), V.call(e2, h - drop), roof, 2.0)
	quad(V.call(t1, h + rise - 0.02), V.call(t0, h + rise - 0.02), V.call(e0, h - drop - 0.02), V.call(e1, h - drop - 0.02), roof, 2.0)
	quad(V.call(t0, h + rise - 0.02), V.call(t1, h + rise - 0.02), V.call(e2, h - drop - 0.02), V.call(e3, h - drop - 0.02), roof, 2.0)
	var g = pbr("planks2", Color(0.5, 0.45, 0.4))
	tri(V.call(p[0], h), V.call(p[3], h), V.call(r0, h + rise), Vector3(-ax.x, 0, -ax.y), g)
	tri(V.call(p[1], h), V.call(p[2], h), V.call(r1, h + rise), Vector3(ax.x, 0, ax.y), g)
	if rng.randf() < 0.8:
		var c = r0.lerp(r1, 0.35)
		box(Vector3(c.x, h + rise + 0.3, c.y), Vector3(0.6, 1.4, 0.6), pbr("brickred", Color(0.6, 0.5, 0.5)), false, 1.2)


func _sign(text: String, pts: PackedVector2Array, h: float) -> void:
	# вывеска на самой близкой к центру стене
	var best = 0
	var bd = INF
	for i in pts.size():
		var a = pts[i]
		var b = pts[(i + 1) % pts.size()]
		if a.distance_to(b) < 14.0:
			continue
		var d = Geometry2D.get_closest_point_to_segment(focus, a, b).distance_to(focus)
		if d < bd:
			bd = d
			best = i
	var a = pts[best]
	var b = pts[(best + 1) % pts.size()]
	var c = Geometry2D.get_closest_point_to_segment(focus, a.lerp(b, 0.25), a.lerp(b, 0.75))
	var r = (b - a).normalized()
	var n = Vector3(-r.y, 0, r.x)
	_signs.append([text.to_upper(), Vector3(c.x, h - 1.6, c.y) + n * 0.12, atan2(n.x, n.z)])


var _signs: Array = []


func put_signs(color := Color(1.0, 0.16, 0.12), size := 2.2) -> void:
	for s in _signs:
		var l = label3d(s[0], s[1], s[2], size, color, "ui")
		l.shaded = false
		var n = Vector3(sin(s[2]), 0, cos(s[2]))
		omni(s[1] + n * 2.5, color, 3.0, 14.0, false, true)


## Подъезды: [[точка на стене, нормаль, номер, горит ли лампа], ...]
func porch(p: Vector3, yaw: float, number: String, light := true) -> void:
	var b = Basis(Vector3.UP, yaw)
	var steel = pbr("plates", Color(0.42, 0.3, 0.26), 0.7, 0.4)
	var slab = pbr("bunker", Color(0.45, 0.44, 0.43))
	box(p + b * Vector3(0, 1.2, 0.06), Vector3(1.5, 2.4, 0.12), steel, false, 2.0, yaw)
	for sx in [-0.85, 0.85]:
		box(p + b * Vector3(sx, 1.25, 0.12), Vector3(0.18, 2.6, 0.24), slab, false, 2.0, yaw)
	box(p + b * Vector3(0, 2.75, 0.6), Vector3(3.0, 0.16, 1.4), slab, false, 2.0, yaw)
	box(p + b * Vector3(0, 0.08, 0.8), Vector3(2.4, 0.16, 1.5), slab, false, 2.0, yaw)
	for sx in [-1.35, 1.35]:
		rod(p + b * Vector3(sx, 0, 1.15), p + b * Vector3(sx, 2.7, 1.15), 0.045, 0.045, pbr("iron", Color(0.3, 0.3, 0.32), 0.7, 0.5))
	rod(p + b * Vector3(0.45, 1.0, 0.18), p + b * Vector3(0.45, 1.35, 0.18), 0.025, 0.025, color_mat(Color(0.6, 0.6, 0.6), 0.3, 0.9))
	if light:
		box(p + b * Vector3(0, 2.62, 0.8), Vector3(0.34, 0.09, 0.2), glow_mat(Color(0.75, 1.0, 0.8), 3.0), false, 1.0, yaw)
		fade_light(omni(p + b * Vector3(0, 2.4, 1.1), Color(0.7, 1.0, 0.8), 1.7, 7.0, false, rng.randf() < 0.4))
	_porch_labels.append(["Подъезд № " + number, p + b * Vector3(0, 3.02, 1.32), yaw])


var _porch_labels: Array = []


func put_porch_labels() -> void:
	for s in _porch_labels:
		label3d(s[0], s[1], s[2], 0.24, Color(0.9, 0.9, 0.85), "ui")


## Балконы на стене a-b.
func balconies(a: Vector2, b: Vector2, floors: int, every := 3) -> void:
	var length = a.distance_to(b)
	var r = (b - a) / length
	var n = Vector2(-r.y, r.x)
	var yaw = atan2(n.x, n.y)
	var bays = int(roundf((length - 0.6) / 3.1))
	var bw = length / bays
	var slab = pbr("bunker", Color(0.5, 0.48, 0.46))
	var rail = pbr("iron", Color(0.35, 0.33, 0.32), 0.7, 0.4)
	for k in bays:
		if k % every != 1:
			continue
		for f in range(1, floors):
			var c = a + r * ((k + 0.5) * bw) + n * 0.5
			var y = 0.9 + f * 2.8 + 0.3
			box(Vector3(c.x, y, c.y), Vector3(2.4, 0.14, 1.0), slab, false, 2.0, yaw)
			var e = c + n * 0.46
			if rng.randf() < 0.45:
				box(Vector3(e.x, y + 0.55, e.y), Vector3(2.4, 1.0, 0.06), pbr("corr", [Color(0.4, 0.45, 0.5), Color(0.5, 0.35, 0.25), Color(0.3, 0.45, 0.35)][rng.randi() % 3], 0.8), false, 2.0, yaw)
			else:
				box(Vector3(e.x, y + 1.0, e.y), Vector3(2.4, 0.05, 0.05), rail, false, 1.0, yaw)
				for j in 9:
					var q = e + r * (-1.15 + j * 0.287)
					rod(Vector3(q.x, y, q.y), Vector3(q.x, y + 1.0, q.y), 0.014, 0.014, rail, 4)


# ---------- улица ----------

func _concrete_fence(line: Array) -> void:
	var m = pbr("bunker", Color(0.55, 0.55, 0.55))
	for i in line.size() - 1:
		var a = _pt(line[i])
		var b = _pt(line[i + 1])
		var length = a.distance_to(b)
		if length < 0.5 or maxf(absf(a.x), absf(a.y)) > half + 20.0:
			continue
		var r = (b - a) / length
		var n = int(ceil(length / 2.6))
		var yaw = -(b - a).angle()
		for k in n:
			var c = a + r * ((k + 0.5) * length / n)
			if absf(c.x) > half or absf(c.y) > half:
				continue
			box(Vector3(c.x, 1.05, c.y), Vector3(length / n - 0.05, 2.1, 0.12), m, false, 2.4, yaw)
			# тот самый забор «ромбиками»
			for iy in 3:
				for ix in 4:
					var q = c + r * (-0.9 + ix * 0.6)
					for side in [-1.0, 1.0]:
						var nn = Vector2(-r.y, r.x) * side
						var o = Vector3(q.x + nn.x * 0.06, 0.45 + iy * 0.6, q.y + nn.y * 0.06)
						var top = o + Vector3(nn.x * 0.09, 0, nn.y * 0.09)
						var ex = Vector3(r.x, 0, r.y) * 0.27
						var ey = Vector3(0, 0.27, 0)
						if c.distance_to(focus) < 60.0:
							for d in [[ey, ex], [ex, -ey], [-ey, -ex], [-ex, ey]]:
								var nrm = (d[0] + d[1]).normalized() * 0.5 + Vector3(nn.x, 0, nn.y)
								tri(o + d[0], o + d[1], top, nrm.normalized(), m)
			var x = Vector2(length / n * 0.5, 0.09)
			var t = Transform2D(-yaw, c)
			add_poly(PackedVector2Array([t * Vector2(-x.x, -x.y), t * Vector2(x.x, -x.y), t * Vector2(x.x, x.y), t * Vector2(-x.x, x.y)]))


## Кованая ограда.
func _iron_fence(line: Array) -> void:
	var m = pbr("iron", Color(0.14, 0.15, 0.17), 0.55, 0.6)
	var stone = pbr("bunker", Color(0.62, 0.6, 0.57))
	for i in line.size() - 1:
		var a = _pt(line[i])
		var b = _pt(line[i + 1])
		var length = a.distance_to(b)
		if length < 0.3 or maxf(absf(a.x), absf(a.y)) > half:
			continue
		var r = (b - a) / length
		var yaw = -(b - a).angle()
		var n = int(ceil(length / 3.0))
		for k in n:
			var c = a + r * ((k + 0.5) * length / n)
			var w = length / n
			var e = a + r * (k * w)
			box(Vector3(c.x, 0.2, c.y), Vector3(w, 0.4, 0.3), stone, false, 2.0, yaw)
			box(Vector3(e.x, 0.95, e.y), Vector3(0.3, 1.9, 0.3), stone, false, 2.0, yaw)
			for y in [0.55, 1.55]:
				box(Vector3(c.x, y, c.y), Vector3(w, 0.05, 0.05), m, false, 2.0, yaw)
			if c.distance_to(focus) < 95.0:
				for j in int(w / 0.3):
					var q = e + r * (0.25 + j * 0.3)
					rod(Vector3(q.x, 0.4, q.y), Vector3(q.x, 1.8, q.y), 0.014, 0.008, m, 4)
		var t = Transform2D(-yaw, (a + b) * 0.5)
		add_poly(PackedVector2Array([t * Vector2(-length * 0.5, -0.12), t * Vector2(length * 0.5, -0.12), t * Vector2(length * 0.5, 0.12), t * Vector2(-length * 0.5, 0.12)]), false)


## Штакетник у частных домов вдоль улицы.
func _yard_fences() -> void:
	var m = [pbr("planks2", Color(0.5, 0.45, 0.4)), pbr("planks2", Color(0.3, 0.45, 0.36)), pbr("corr", Color(0.35, 0.28, 0.24), 0.8, 0.2)]
	for b in map.buildings:
		if b.l != 1 or b.a > 330 or b.k in ["service", "garage", "garages", "kiosk"]:
			continue
		var c = Vector2.ZERO
		for p in b.p:
			c += _pt(p)
		c /= b.p.size()
		if c.distance_to(focus) > 125.0:
			continue
		var bd = 26.0
		var q = Vector2.ZERO
		var dir = Vector2.ZERO
		var w = 0.0
		for r in map.roads:
			if r.w < 4:
				continue
			for i in r.p.size() - 1:
				var a = _pt(r.p[i])
				var e = _pt(r.p[i + 1])
				var z = Geometry2D.get_closest_point_to_segment(c, a, e)
				if z.distance_to(c) < bd:
					bd = z.distance_to(c)
					q = z
					dir = (e - a).normalized()
					w = r.w
		if bd >= 26.0:
			continue
		var at_ = q + (c - q).normalized() * (w * 0.5 + 2.0)
		if at_.distance_to(c) < 7.0:
			continue
		var mat = m[rng.randi() % 3]
		var yaw = -dir.angle()
		for k in 3:
			var s = at_ + dir * (k - 1) * 5.2
			if ground_at(s).r > 0.3:
				continue
			box(Vector3(s.x, 0.85, s.y), Vector3(5.0, 1.7, 0.07), mat, false, 1.7, yaw)
			var t = Transform2D(-yaw, s)
			add_poly(PackedVector2Array([t * Vector2(-2.5, -0.08), t * Vector2(2.5, -0.08), t * Vector2(2.5, 0.08), t * Vector2(-2.5, 0.08)]))


func fade_light(l: Light3D, from := 38.0) -> Light3D:
	l.distance_fade_enabled = true
	l.distance_fade_begin = from
	l.distance_fade_length = 14.0
	return l


func _lamps(step: float, dead: float) -> void:
	var metal = pbr("iron", Color(0.25, 0.27, 0.28), 0.7, 0.5)
	var placed: Array = []
	for r in map.roads:
		if r.w < 2 or r.k in ["steps", "path"]:
			continue
		var carry = step * 0.5
		for i in r.p.size() - 1:
			var a = _pt(r.p[i])
			var b = _pt(r.p[i + 1])
			var length = a.distance_to(b)
			if length < 0.1:
				continue
			var dir = (b - a) / length
			while carry < length:
				var c = a + dir * carry
				carry += step
				var side = Vector2(-dir.y, dir.x)
				var p = c + side * (r.w * 0.5 + 0.9)
				if absf(p.x) > bounds.end.x - 2.0 or absf(p.y) > bounds.end.y - 2.0 or blocked(p.x, p.y, 0.6):
					continue
				var close = false
				for o in placed:
					if o.distance_to(p) < step * 0.62:
						close = true
						break
				if close:
					continue
				placed.append(p)
				var on = rng.randf() > dead
				_lamp(p, -side, on, metal)
			carry -= length


func _lamp(p: Vector2, arm: Vector2, on: bool, metal: Material) -> void:
	var base = Vector3(p.x, 0, p.y)
	var a = Vector3(arm.x, 0, arm.y)
	rod(base, base + Vector3(0, 5.4, 0), 0.1, 0.06, metal, 7)
	rod(base + Vector3(0, 5.4, 0), base + a * 1.1 + Vector3(0, 5.7, 0), 0.045, 0.035, metal, 5)
	add_wall(p.x - 0.12, p.y - 0.12, p.x + 0.12, p.y + 0.12, false)
	var head = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = Vector3(0.28, 0.13, 0.55)
	head.mesh = bm
	head.material_override = glow_mat(Color(1.0, 0.62, 0.25), 4.0) if on else color_mat(Color(0.1, 0.1, 0.1), 0.5)
	head.position = base + a * 1.3 + Vector3(0, 5.68, 0)
	head.rotation.y = atan2(a.x, a.z)
	add_child(head)
	if on:
		var l = omni(head.position - Vector3(0, 0.3, 0), Color(1.0, 0.6, 0.27), 7.5, 15.0, false, rng.randf() < 0.14)
		fade_light(l, 62.0)
		lamps.append({"light": l, "head": head, "pos": head.position})


func _far_water() -> void:
	if map.water.is_empty():
		return
	# Цна: тёмная гладь чуть ниже берега, между двумя линиями берегов
	var m = ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("noise_tex", noise_texture(9, 0.02))
	if not map.has("river"):
		return
	var ring = _ring(map.river)
	var ids = Geometry2D.triangulate_polygon(ring)
	var V = func(i: int) -> Vector3: return Vector3(ring[ids[i]].x, 0.03, ring[ids[i]].y)
	for i in range(0, ids.size(), 3):
		tri(V.call(i), V.call(i + 1), V.call(i + 2), Vector3.UP, m)
	add_poly(ring, false)
	# парапет набережной
	var stone = pbr("bunker", Color(0.6, 0.6, 0.62))
	var rail = pbr("iron", Color(0.2, 0.22, 0.24), 0.6, 0.6)
	for i in ring.size():
		var a = ring[i]
		var b = ring[(i + 1) % ring.size()]
		var length = a.distance_to(b)
		if length < 0.3 or length > 90.0:
			continue
		var n = int(ceil(length / 3.0))
		for j in n:
			var c = a.lerp(b, (j + 0.5) / n)
			if absf(c.x) > half or absf(c.y) > half:
				continue
			var yaw = -(b - a).angle()
			box(Vector3(c.x, 0.2, c.y), Vector3(length / n, 0.4, 0.4), stone, false, 2.0, yaw)
			box(Vector3(c.x, 1.0, c.y), Vector3(length / n, 0.06, 0.06), rail, false, 2.0, yaw)
			rod(Vector3(c.x, 0.3, c.y), Vector3(c.x, 1.0, c.y), 0.03, 0.03, rail, 5)


# ---------- деревья и листья ----------

## Собрать набор геометрии в один меш, чтобы потом размножить.
func capture(build: Callable) -> ArrayMesh:
	var keep = _tools
	var ck = chunk
	_tools = {}
	chunk = 1000.0
	build.call()
	var out = ArrayMesh.new()
	for key in _tools:
		var st: SurfaceTool = _tools[key][0]
		st.generate_tangents()
		st.set_material(_tools[key][1])
		st.commit(out)
	_tools = keep
	chunk = ck
	return out


func _tree_shape() -> void:
	var bark = pbr("pwood", Color(0.42, 0.36, 0.33))
	var h = rng.randf_range(5.0, 7.5)
	var top = Vector3(rng.randf_range(-0.5, 0.5), h, rng.randf_range(-0.5, 0.5))
	rod(Vector3.ZERO, top * 0.5, 0.2, 0.14, bark, 7)
	rod(top * 0.5, top, 0.14, 0.05, bark, 6)
	for i in 9:
		var from = top * rng.randf_range(0.35, 0.95)
		var dir = Vector3(rng.randf_range(-1, 1), rng.randf_range(0.25, 1.0), rng.randf_range(-1, 1)).normalized()
		var to = from + dir * rng.randf_range(1.2, 2.6)
		rod(from, to, 0.065, 0.03, bark, 4)
		for j in 3:
			var f2 = from.lerp(to, rng.randf_range(0.35, 1.0))
			var d2 = Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.1, 1), rng.randf_range(-1, 1)).normalized()
			var t2 = f2 + d2 * rng.randf_range(0.5, 1.3)
			rod(f2, t2, 0.025, 0.008, bark, 3)


func _plant(count: int) -> void:
	if count <= 0:
		return
	var shapes = []
	for i in 3:
		shapes.append(capture(_tree_shape))
	var groups := {}
	var tries = 0
	var done = 0
	while done < count and tries < count * 30:
		tries += 1
		var near = rng.randf() < 0.55
		var p = focus + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * (60.0 if near else bounds.end.x - 6.0)
		if not bounds.grow(-3.0).has_point(p):
			continue
		var g = ground_at(p)
		if g.b < 0.9 or blocked(p.x, p.y, 2.2) or p.distance_to(Vector2(start_pos.x, start_pos.z)) < 4.0:
			continue
		var bad = false
		for t in _trees:
			if t.distance_to(p) < 4.2:
				bad = true
				break
		if bad:
			continue
		_trees.append(p)
		add_wall(p.x - 0.22, p.y - 0.22, p.x + 0.22, p.y + 0.22, false)
		var key = "%d_%d_%d" % [floori(p.x / 50.0), floori(p.y / 50.0), done % 3]
		if not groups.has(key):
			groups[key] = []
		var s = rng.randf_range(0.8, 1.35)
		groups[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, 0, p.y)))
		done += 1
	for key in groups:
		scatter(shapes[int(key.split("_")[2])], groups[key], 95.0)


func scatter(shape: Mesh, list: Array, far := 60.0, shadow := true) -> MultiMeshInstance3D:
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = shape
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var mi = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = far + 40.0
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _leaves() -> void:
	var q = QuadMesh.new()
	q.size = Vector2(0.11, 0.09)
	q.orientation = PlaneMesh.FACE_Y
	for c in [Color(0.14, 0.075, 0.015), Color(0.1, 0.035, 0.01)]:
		var m = q.duplicate()
		m.material = color_mat(c, 0.7)
		var list = []
		for i in 900:
			var p = focus + Vector2(rng.randfn(0.0, 30.0), rng.randfn(0.0, 30.0))
			list.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25)), Vector3(p.x, 0.018, p.y)))
		scatter(m, list, 40.0, false)


# ---------- предметы ----------

func bench(p: Vector3, rot: float) -> void:
	var wood = pbr("pwood", Color(1.0, 0.75, 0.55))
	var metal = pbr("iron", Color(0.3, 0.3, 0.32), 0.7, 0.5)
	var b = Basis(Vector3.UP, rot)
	for i in 3:
		box(p + b * Vector3(0, 0.45, -0.14 + i * 0.14), Vector3(1.7, 0.05, 0.11), wood, false, 1.0, rot)
	box(p + b * Vector3(0, 0.78, -0.27), Vector3(1.7, 0.14, 0.04), wood, false, 1.0, rot)
	box(p + b * Vector3(0, 0.96, -0.29), Vector3(1.7, 0.14, 0.04), wood, false, 1.0, rot)
	for sx in [-0.75, 0.75]:
		rod(p + b * Vector3(sx, 0, 0.12), p + b * Vector3(sx, 0.45, 0.12), 0.03, 0.03, metal)
		rod(p + b * Vector3(sx, 0, -0.2), p + b * Vector3(sx, 1.02, -0.3), 0.03, 0.03, metal)
	add_wall(p.x - 0.5, p.z - 0.5, p.x + 0.5, p.z + 0.5, false)


## Машина. Возвращает фары, если они нужны.
func car(p: Vector3, rot: float, paint: Color, lights_on := false) -> Array:
	var out := []
	var b = Basis(Vector3.UP, rot)
	var body = color_mat(paint, 0.22, 0.55)
	var glass = color_mat(Color(0.01, 0.015, 0.025), 0.03, 0.8)
	var tyre = pbr("rubber", Color(0.4, 0.4, 0.4))
	var chrome = color_mat(Color(0.55, 0.55, 0.58), 0.25, 0.9)
	var P = func(x: float, y: float, z: float) -> Vector3: return p + b * Vector3(x, y, z)
	box(P.call(0, 0.62, 0), Vector3(1.66, 0.5, 4.0), body, false, 2.0, rot)
	box(P.call(0, 0.4, 0), Vector3(1.6, 0.16, 3.7), tyre, false, 1.0, rot)
	var lo = [P.call(-0.8, 0.87, -0.75), P.call(0.8, 0.87, -0.75), P.call(0.8, 0.87, 1.15), P.call(-0.8, 0.87, 1.15)]
	var hi = [P.call(-0.68, 1.42, -0.3), P.call(0.68, 1.42, -0.3), P.call(0.68, 1.42, 0.85), P.call(-0.68, 1.42, 0.85)]
	quad(hi[1], hi[0], lo[0], lo[1], glass)
	quad(hi[3], hi[2], lo[2], lo[3], glass)
	quad(hi[0], hi[3], lo[3], lo[0], glass)
	quad(hi[2], hi[1], lo[1], lo[2], glass)
	box(P.call(0, 1.45, 0.275), Vector3(1.4, 0.07, 1.2), body, false, 2.0, rot)
	for i in 4:
		rod(lo[i], hi[i], 0.035, 0.035, body, 5)
	for sx in [-0.84, 0.84]:
		for sz_ in [-1.35, 1.35]:
			rod(P.call(sx - 0.11, 0.33, sz_), P.call(sx + 0.11, 0.33, sz_), 0.33, 0.33, tyre, 10)
			rod(P.call(sx - 0.125, 0.33, sz_), P.call(sx + 0.125, 0.33, sz_), 0.17, 0.17, chrome, 8)
	for z in [-2.04, 2.04]:
		box(P.call(0, 0.45, z), Vector3(1.7, 0.12, 0.12), chrome, false, 1.0, rot)
	for sx in [-0.55, 0.55]:
		box(P.call(sx, 0.68, 2.01), Vector3(0.32, 0.14, 0.03), glow_mat(Color(1, 0.05, 0.02), 0.5), false, 1.0, rot)
		var head = MeshInstance3D.new()
		var bm = BoxMesh.new()
		bm.size = Vector3(0.3, 0.16, 0.03)
		head.mesh = bm
		head.material_override = color_mat(Color(0.35, 0.35, 0.3), 0.15, 0.7)
		head.position = P.call(sx, 0.68, -2.01)
		head.rotation.y = rot
		add_child(head)
		if lights_on:
			var s = SpotLight3D.new()
			s.light_color = Color(1.0, 0.95, 0.8)
			s.light_energy = 0.0
			s.spot_range = 16.0
			s.spot_angle = 24.0
			s.position = P.call(sx, 0.7, -2.1)
			s.rotation.y = rot
			add_child(s)
			out.append([s, head])
	var t = Transform2D(-rot, Vector2(p.x, p.z))
	add_poly(PackedVector2Array([t * Vector2(-0.85, -2.05), t * Vector2(0.85, -2.05), t * Vector2(0.85, 2.05), t * Vector2(-0.85, 2.05)]))
	return out


## Припарковать несколько машин вдоль дорог рядом с точкой.
func park_cars(count: int, around: Vector2, radius: float) -> void:
	var colors = [Color(0.5, 0.52, 0.5), Color(0.03, 0.08, 0.16), Color(0.16, 0.02, 0.025), Color(0.03, 0.03, 0.035), Color(0.2, 0.22, 0.2)]
	var done = 0
	for k in 400:
		if done >= count:
			return
		var r = map.roads[rng.randi() % map.roads.size()]
		if r.w < 4 or r.w > 7:
			continue
		var i = rng.randi() % (r.p.size() - 1)
		var a = _pt(r.p[i])
		var b = _pt(r.p[i + 1])
		var dir = (b - a).normalized()
		var p = a.lerp(b, rng.randf()) + Vector2(-dir.y, dir.x) * (r.w * 0.5 + 0.3)
		if p.distance_to(around) > radius or p.distance_to(Vector2(start_pos.x, start_pos.z)) < 6.0 or blocked(p.x, p.y, 2.6):
			continue
		car(Vector3(p.x, 0, p.y), -dir.angle() + PI / 2.0, colors[rng.randi() % 5])
		done += 1


## Телемачта: настоящая, 360 метров, на оттяжках.
func tv_mast(p: Vector3) -> void:
	var red = color_mat(Color(0.42, 0.05, 0.04), 0.55, 0.3)
	var white = color_mat(Color(0.62, 0.62, 0.62), 0.55, 0.3)
	var w = 1.25
	for s in 60:
		var y0 = s * 6.0
		var y1 = y0 + 6.0
		var m = red if (s / 5) % 2 == 0 else white
		var c = [Vector3(-w, 0, -w), Vector3(w, 0, -w), Vector3(w, 0, w), Vector3(-w, 0, w)]
		for i in 4:
			rod(p + c[i] + Vector3(0, y0, 0), p + c[i] + Vector3(0, y1, 0), 0.11, 0.11, m, 5)
			if s < 26:
				var d = c[(i + 1) % 4]
				rod(p + c[i] + Vector3(0, y0, 0), p + d + Vector3(0, y0 + 3.0, 0), 0.05, 0.05, m, 3)
				rod(p + d + Vector3(0, y0 + 3.0, 0), p + c[i] + Vector3(0, y1, 0), 0.05, 0.05, m, 3)
				rod(p + c[i] + Vector3(0, y1, 0), p + d + Vector3(0, y1, 0), 0.05, 0.05, m, 3)
	var wire = color_mat(Color(0.06, 0.06, 0.07), 0.5, 0.6)
	for k in 4:
		var a = PI / 4.0 + k * PI / 2.0
		var far = Vector3(cos(a), 0, sin(a))
		for y in [60.0, 130.0, 210.0]:
			rod(p + Vector3(0, y, 0), p + far * (34.0 if y < 100.0 else 62.0), 0.05, 0.05, wire, 3)
		for d in [34.0, 62.0]:
			var q = p + far * d
			box(q + Vector3(0, 0.4, 0), Vector3(1.4, 0.8, 1.4), pbr("bunker", Color(0.5, 0.5, 0.5)))
			add_wall(q.x - 0.7, q.z - 0.7, q.x + 0.7, q.z + 0.7, false)
	box(p + Vector3(0, 0.5, 0), Vector3(4.2, 1.0, 4.2), pbr("bunker", Color(0.5, 0.5, 0.5)))
	add_wall(p.x - 2.1, p.z - 2.1, p.x + 2.1, p.z + 2.1, false)


var mast_lamps: Array = []


## Красные огни мачты видно сквозь туман.
func mast_lights(p: Vector3) -> void:
	for y in [58.0, 118.0, 178.0, 238.0, 298.0, 359.0]:
		var q = QuadMesh.new()
		q.size = Vector2(5.0, 5.0)
		var m = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.disable_fog = true
		m.albedo_texture = _glow_dot()
		m.albedo_color = Color(1.0, 0.1, 0.06)
		q.material = m
		var mi = mesh(q, p + Vector3(0, y, 0), m)
		mast_lamps.append(mi)


static var _dot: GradientTexture2D

static func _glow_dot() -> GradientTexture2D:
	if _dot == null:
		_dot = GradientTexture2D.new()
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		var g = Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.12, 0.4, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
		_dot.gradient = g
	return _dot


func _onion(o: Vector3, r: float, m: Material) -> void:
	var prof = [[0.0, 0.72], [0.25, 0.98], [0.5, 1.0], [0.8, 0.8], [1.1, 0.48], [1.4, 0.2], [1.75, 0.03]]
	for i in prof.size() - 1:
		rod(o + Vector3(0, prof[i][0] * r, 0), o + Vector3(0, prof[i + 1][0] * r, 0), prof[i][1] * r, prof[i + 1][1] * r, m, 14)
	rod(o + Vector3(0, 1.7 * r, 0), o + Vector3(0, 2.5 * r, 0), 0.06, 0.04, m, 5)
	box(o + Vector3(0, 2.2 * r, 0), Vector3(r * 0.5, 0.08, 0.08), m)


## Собор: белые стены и пять глав.
func _cathedral(pts: PackedVector2Array) -> void:
	var white = facade_mat("church")
	var n = pts.size()
	var c = Vector2.ZERO
	for i in n:
		c += pts[i] / n
		if pts[i].distance_to(pts[(i + 1) % n]) > 0.1:
			wall_quad(pts[i], pts[(i + 1) % n], 13.0, white, 2, 5.6, 7.0, true)
	var ids = Geometry2D.triangulate_polygon(pts)
	var roof = pbr("corr", Color(0.2, 0.38, 0.32), 0.6, 0.4)
	for i in range(0, ids.size(), 3):
		tri(Vector3(pts[ids[i]].x, 13.0, pts[ids[i]].y), Vector3(pts[ids[i + 1]].x, 13.0, pts[ids[i + 1]].y), Vector3(pts[ids[i + 2]].x, 13.0, pts[ids[i + 2]].y), Vector3.UP, roof)
	var plaster = pbr("plaster4", Color(0.95, 0.94, 0.9))
	var dome = color_mat(Color(0.1, 0.3, 0.26), 0.35, 0.6)
	for d in [[0.0, 0.0, 3.6, 7.0], [7.0, 7.0, 1.7, 4.5], [-7.0, 7.0, 1.7, 4.5], [7.0, -7.0, 1.7, 4.5], [-7.0, -7.0, 1.7, 4.5]]:
		var o = Vector3(c.x + d[0], 12.8, c.y + d[1])
		rod(o, o + Vector3(0, d[3], 0), d[2] * 0.85, d[2] * 0.85, plaster, 14)
		_onion(o + Vector3(0, d[3], 0), d[2], dome)


## Колокольня: ярусы, арки и купол.
func _bell_tower(pts: PackedVector2Array) -> void:
	var c = Vector2.ZERO
	for p in pts:
		c += p
	c /= pts.size()
	var o = Vector3(c.x, 0, c.y)
	var white = pbr("plaster4", Color(0.95, 0.94, 0.9))
	var trim = pbr("plaster4", Color(0.55, 0.62, 0.75))
	var gold = color_mat(Color(0.85, 0.6, 0.2), 0.25, 0.95)
	var y = 0.0
	var w = 9.0
	for lvl in [[9.0, 10.0], [7.6, 8.5], [6.2, 7.5], [4.8, 6.0]]:
		w = lvl[0]
		var h: float = lvl[1]
		var open = y > 1.0
		for sx in [-1.0, 1.0]:
			for sz_ in [-1.0, 1.0]:
				box(o + Vector3(sx * w * 0.38, y + h * 0.5, sz_ * w * 0.38), Vector3(w * 0.24, h, w * 0.24), white, false, 2.4)
		if not open:
			box(o + Vector3(0, y + h * 0.5, 0), Vector3(w * 0.9, h, w * 0.9), white, false, 2.4)
		for s in 4:
			var b = Basis(Vector3.UP, s * PI / 2.0)
			box(o + b * Vector3(0, y + h - 0.9, w * 0.44), Vector3(w * 0.6, 1.8, 0.5) if s % 2 == 0 else Vector3(0.5, 1.8, w * 0.6), white, false, 2.4)
		box(o + Vector3(0, y + h, 0), Vector3(w * 1.06, 0.5, w * 1.06), trim, false, 2.4)
		y += h
	for i in 7:
		var t0 = i / 7.0
		var t1 = (i + 1) / 7.0
		rod(o + Vector3(0, y + t0 * 5.0, 0), o + Vector3(0, y + t1 * 5.0, 0), 2.3 * sqrt(1.0 - t0 * t0 * 0.9), 2.3 * sqrt(maxf(0.0, 1.0 - t1 * t1 * 0.97)), gold, 14)
	rod(o + Vector3(0, y + 5.0, 0), o + Vector3(0, y + 8.2, 0), 0.09, 0.05, gold, 6)
	box(o + Vector3(0, y + 7.1, 0), Vector3(1.3, 0.1, 0.1), gold)


# ---------- общее для уличных уровней ----------

func street_sky(fog := 0.02, ambient := 1.5) -> void:
	add_environment(fog, ambient)
	moon(0.7)


func street_probe(p: Vector3) -> void:
	var probe = ReflectionProbe.new()
	probe.size = Vector3(90, 30, 90)
	probe.position = p + Vector3(0, 5, 0)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.8
	add_child(probe)


func update(_delta: float) -> void:
	if _rain:
		_rain.global_position = main.get_camera_position() + Vector3(0, 6.5, 0)
	for i in mast_lamps.size():
		mast_lamps[i].visible = fmod(time + i * 0.07, 2.2) < 1.3
