extends "res://src/city.gd"
## Улица перед торговым центром. Дома и дороги с карты OpenStreetMap, фасад и вход собраны по фотографиям.

# p — точка входа на стене, yaw — куда смотрит фасад, from — откуда идём (вправо, вперёд от входа)
const PLACES := {
	"ashan": {"p": Vector3(-12, 0, 81.3), "yaw": 0.0, "from": Vector2(9, 52), "style": {"194": "greyp"}, "door": "pull"},
	"rio": {"p": Vector3(-108.5, 0, 3.0), "yaw": -1.412, "from": Vector2(30, 15), "style": {"99А": "stone"}, "door": "pull"},
	"akva": {"p": Vector3(72.2, 0, -2.0), "yaw": PI / 2, "from": Vector2(-34, 9), "style": {"20А": "whitep"}, "door": "turn"},
	"karusel": {"p": Vector3(29, 0, 56.2), "yaw": 0.0, "from": Vector2(-14, 46), "style": {"27/211": "whitep"}, "door": "pull"},
}

var place := "ashan"
var bot_goal = null
var o := Vector3.ZERO
var b := Basis.IDENTITY
var yaw := 0.0
var leaves: Array = []         # створки дверей
var sign_labels: Array = []
var ghost: Node3D
var cart: Node3D
var drum: Node3D
var _t := 0.0


func P(x: float, y: float, z: float) -> Vector3:
	return o + b * Vector3(x, y, z)


func bx(x: float, y: float, z: float, s: Vector3, m: Material, solid := false, uv := 2.0) -> void:
	box(P(x, y, z), s, m, false, uv, yaw)
	if solid:
		_solid(x, z, s.x, s.z)


func _solid(x: float, z: float, w: float, d: float) -> void:
	var pts = PackedVector2Array()
	for k in [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]]:
		var q = P(x + k[0] * w, 0, z + k[1] * d)
		pts.append(Vector2(q.x, q.z))
	add_poly(pts)


func build() -> void:
	var c = PLACES[place]
	o = c.p
	yaw = c.yaw
	b = Basis(Vector3.UP, yaw)
	step_sound = "step_water"
	var s = P(c.from.x, 0, c.from.y)
	start_pos = Vector3(s.x, 0, s.z)
	focus = Vector2(o.x, o.z)
	street_sky(0.012, 1.7)
	city(place, 150.0, {"styles": c.style, "no_signs": true, "private_fences": false, "lamp_step": 26.0, "lamp_dead": 0.2, "no_fences": true, "keep_clear": Vector2(o.x, o.z)})
	if place in ["ashan", "karusel"]:
		# стоянка вместо газона: асфальт и никаких деревьев
		bx(0, 0.02, 34, Vector3(112, 0.03, 60), pbr("asphalt", Color(0.5, 0.5, 0.52), 0.7), false, 4.0)
		if mask.is_compressed():
			mask.decompress()
		var k = mask.get_width() / (half * 2.0)
		mask.fill_rect(Rect2i(int((o.x - 56 + half) * k), int((o.z + half) * k), int(112 * k), int(66 * k)), Color(1, 0, 0))
	var d = P(0, 0, 6) - start_pos
	start_yaw = atan2(-d.x, -d.z)
	call("_" + place)
	_parking()
	finish_city(70)
	_letters()
	street_probe(P(0, 0, 14))
	_rain = make_rain()
	for i in 3:
		fog_sheet(P(-20 + i * 20, 0.4, 26), Vector2(30, 20), 0.16)
	cell = 1.0
	build_astar()


func _mat(c: Color, rough := 0.4, metal := 0.2) -> StandardMaterial3D:
	return color_mat(c, rough, metal)


func _glass() -> StandardMaterial3D:
	return color_mat(Color(0.03, 0.05, 0.08), 0.04, 0.85)


## Стеклянная стена с переплётом.
func _curtain(x0: float, x1: float, y0: float, y1: float, z: float, nx: int, ny: int, glow := 0.0) -> void:
	var m = glow_mat(Color(1.0, 0.85, 0.6), glow) if glow > 0.0 else _glass()
	bx((x0 + x1) * 0.5, (y0 + y1) * 0.5, z, Vector3(x1 - x0, y1 - y0, 0.06), m)
	var f = _mat(Color(0.5, 0.52, 0.55), 0.3, 0.8)
	for i in nx + 1:
		bx(lerpf(x0, x1, float(i) / nx), (y0 + y1) * 0.5, z + 0.05, Vector3(0.09, y1 - y0, 0.1), f)
	for i in ny + 1:
		bx((x0 + x1) * 0.5, lerpf(y0, y1, float(i) / ny), z + 0.05, Vector3(x1 - x0, 0.09, 0.1), f)


## Тамбур с раздвижными дверями: светлый проём и две створки.
func _doors(w: float, h: float, z: float) -> void:
	bx(0, h * 0.5, z, Vector3(w, h, 0.05), glow_mat(Color(1.0, 0.9, 0.72), 0.13))
	bx(0, h + 0.2, z + 0.15, Vector3(w + 0.5, 0.4, 0.4), _mat(Color(0.35, 0.36, 0.38), 0.3, 0.8))
	var f = _mat(Color(0.45, 0.47, 0.5), 0.25, 0.85)
	for s in [-1.0, 1.0]:
		bx(s * (w * 0.5 + 0.1), h * 0.5, z + 0.15, Vector3(0.2, h, 0.4), f)
		var n = Node3D.new()
		n.transform = Transform3D(b, P(s * w * 0.25, 0, z + 0.25))
		add_child(n)
		var g = BoxMesh.new()
		g.size = Vector3(w * 0.5 - 0.06, h - 0.08, 0.03)
		mesh(g, Vector3(0, h * 0.5, 0), color_mat(Color(0.35, 0.45, 0.5, 0.35), 0.03, 0.7), n)
		for k in [[-0.5, 0.06, h], [0.5, 0.06, h]]:
			var e = BoxMesh.new()
			e.size = Vector3(k[1], k[2], 0.07)
			mesh(e, Vector3(k[0] * (w * 0.5 - 0.06), h * 0.5, 0), f, n)
		n.set_meta("dir", s)
		leaves.append(n)
	_lamps3.append([P(0, h - 0.3, z + 2.2), Color(1.0, 0.88, 0.66), 3.2, 12.0])


var _lamps3: Array = []
var _text: Array = []          # [текст, точка, размер, цвет]


func _letters() -> void:
	for t in _text:
		var l = label3d(t[0], t[1], yaw, t[2], t[3], "ui")
		l.shaded = false
		l.outline_size = 0
		sign_labels.append(l)
	for l in _lamps3:
		fade_light(omni(l[0], l[1], l[2], l[3]), 70.0)


# ---------- Ашан: серый портал с мозаикой, буквы на крыше, красный пояс ----------

func _ashan() -> void:
	var grey = pbr("paintw", Color(0.5, 0.51, 0.54))
	var red = _mat(Color(0.5, 0.015, 0.025), 0.45)
	bx(0, 9.2, 1.6, Vector3(25, 5.4, 3.4), grey, false, 3.0)
	for s in [-1.0, 1.0]:
		bx(s * 11.0, 3.3, 1.6, Vector3(3.0, 6.6, 3.4), grey, true, 3.0)
		bx(s * 30.0, 9.5, 0.2, Vector3(35.0, 2.0, 0.5), red)
		for k in 3:
			bx(s * (19.0 + k * 9.0), 6.2, 0.25, Vector3(6.5, 2.2, 0.25), _mat([Color(0.5, 0.25, 0.02), Color(0.05, 0.12, 0.3), Color(0.35, 0.03, 0.1)][k], 0.5))
	# мозаика
	for i in 18:
		for j in 5:
			var q = rng.randf()
			if q < 0.55:
				bx(-11.6 + i * 1.365, 7.1 + j * 1.05, 3.34, Vector3(1.3, 1.0, 0.06), _mat([Color(0.55, 0.02, 0.03), Color(0.3, 0.02, 0.05), Color(0.34, 0.35, 0.38)][rng.randi() % 3], 0.35))
	_curtain(-9.4, -2.6, 0.1, 6.3, 0.6, 5, 3, 0.045)
	_curtain(2.6, 9.4, 0.1, 6.3, 0.6, 5, 3, 0.045)
	_curtain(-2.6, 2.6, 3.5, 6.3, 0.6, 4, 2, 0.045)
	_solid(-6, 0.6, 7, 0.4)
	_solid(6, 0.6, 7, 0.4)
	_doors(5.0, 3.1, 0.5)
	_text.append(["АШАН", P(0, 14.2, 2.6), 4.2, Color(1.0, 0.1, 0.1)])
	for s in [-4.0, 4.0]:
		rod(P(s, 11.9, 2.2), P(s, 13.0, 2.2), 0.08, 0.08, _mat(Color(0.3, 0.3, 0.3)))
	_lamps3.append([P(0, 13.5, 6.5), Color(1.0, 0.12, 0.1), 5.0, 20.0])
	# кадки и ряд тележек
	for s in [-7.5, 7.5]:
		bx(s, 0.4, 5.0, Vector3(1.6, 0.8, 0.8), pbr("pwood", Color(1.0, 0.7, 0.4)), true)
		for k in 8:
			rod(P(s - 0.5 + k * 0.14, 0.8, 5.0), P(s - 0.6 + k * 0.17, 1.7, 5.0 + 0.2 * sin(k * 2.0)), 0.16, 0.02, _mat(Color(0.03, 0.09, 0.04), 0.9, 0.0), 5)
	cart = Node3D.new()
	cart.transform = Transform3D(Basis(Vector3.UP, yaw), P(-3.0, 0, 9.0))
	add_child(cart)
	var wire = _mat(Color(0.5, 0.52, 0.55), 0.3, 0.9)
	for q in [[Vector3(0.5, 0.02, 0.85), Vector3(0, 0.45, 0)], [Vector3(0.5, 0.02, 0.85), Vector3(0, 0.95, 0)]]:
		for e in 4:
			var m = BoxMesh.new()
			m.size = Vector3(0.52, 0.018, 0.018) if e < 2 else Vector3(0.018, 0.018, 0.87)
			mesh(m, q[1] + (Vector3(0, 0, 0.43 if e else -0.43) if e < 2 else Vector3(0.26 if e == 2 else -0.26, 0, 0)), wire, cart)
	for i in 7:
		for s in [-0.26, 0.26]:
			var m = BoxMesh.new()
			m.size = Vector3(0.01, 0.5, 0.01)
			mesh(m, Vector3(s, 0.7, -0.42 + i * 0.14), wire, cart)
			if i < 5:
				mesh(m, Vector3(-0.2 + i * 0.1, 0.7, 0.43 if s > 0 else -0.43), wire, cart)
	for s in [-0.24, 0.24]:
		for z in [-0.35, 0.35]:
			var w = CylinderMesh.new()
			w.top_radius = 0.06
			w.bottom_radius = 0.06
			w.height = 0.03
			mesh(w, Vector3(s, 0.06, z), _mat(Color(0.03, 0.03, 0.03)), cart).rotation.z = PI / 2


# ---------- РИО: бежевый камень, тёмный карниз, стеклянный угол ----------

func _rio() -> void:
	var stone = pbr("stonep", Color(0.95, 0.88, 0.74))
	var dark = _mat(Color(0.13, 0.08, 0.05), 0.5)
	for s in [-1.0, 1.0]:
		bx(s * 9.0, 6.6, 0.5, Vector3(5.0, 13.2, 1.2), stone, true, 2.6)
		bx(s * 9.0, 9.2, 1.15, Vector3(3.4, 2.6, 0.12), _glass())
	bx(0, 12.2, 0.5, Vector3(13.0, 2.4, 1.2), stone, false, 2.6)
	_curtain(-6.5, 6.5, 4.0, 11.0, 0.5, 8, 4, 0.05)
	_curtain(-6.5, -2.4, 0.1, 4.0, 0.5, 3, 2, 0.05)
	_curtain(2.4, 6.5, 0.1, 4.0, 0.5, 3, 2, 0.05)
	_solid(-4.5, 0.5, 4.2, 0.4)
	_solid(4.5, 0.5, 4.2, 0.4)
	# карниз на кронштейнах
	bx(0, 13.7, 1.5, Vector3(25.0, 0.5, 3.6), dark)
	for k in 13:
		bx(-11.4 + k * 1.9, 13.2, 1.6, Vector3(0.22, 0.6, 2.6), dark)
	bx(0, 4.3, 2.2, Vector3(9.0, 0.25, 3.4), dark)
	for s in [-4.1, 4.1]:
		rod(P(s, 0, 3.6), P(s, 4.2, 3.6), 0.12, 0.12, _mat(Color(0.5, 0.5, 0.52), 0.3, 0.9), 10)
	_doors(4.6, 3.2, 0.5)
	_text.append(["Р", P(-3.0, 17.4, 1.6), 4.4, Color(1.0, 0.95, 0.9)])
	_text.append(["И", P(0.2, 17.4, 1.6), 4.4, Color(1.0, 0.75, 0.15)])
	_text.append(["О", P(3.4, 17.4, 1.6), 4.4, Color(0.25, 0.75, 1.0)])
	_lamps3.append([P(0, 15.5, 5.0), Color(1.0, 0.85, 0.6), 4.0, 18.0])
	for s in [-9.0, 9.0]:
		_lamps3.append([P(s, 2.0, 3.0), Color(1.0, 0.8, 0.5), 2.2, 9.0])


# ---------- Акварель: белые панели, выпуклое стекло, вращающаяся дверь ----------

func _akva() -> void:
	var white = pbr("paintw", Color(1.1, 1.1, 1.1))
	var R = 8.0
	var n = 12
	# выпуклый стеклянный фасад дугой
	for i in n:
		var a0 = lerpf(-1.15, 1.15, float(i) / n)
		var a1 = lerpf(-1.15, 1.15, float(i + 1) / n)
		var q0 = Vector3(sin(a0) * R, 0, cos(a0) * R - R * 0.62)
		var q1 = Vector3(sin(a1) * R, 0, cos(a1) * R - R * 0.62)
		var lo = 4.3
		quad(P(q0.x, 12.2, q0.z), P(q1.x, 12.2, q1.z), P(q1.x, lo, q1.z), P(q0.x, lo, q0.z), _glass(), 3.0)
		rod(P(q0.x, lo, q0.z), P(q0.x, 12.2, q0.z), 0.07, 0.07, _mat(Color(0.55, 0.57, 0.6), 0.3, 0.8), 5)
		for y in [4.3, 6.9, 9.5, 12.2]:
			rod(P(q0.x, y, q0.z), P(q1.x, y, q1.z), 0.06, 0.06, _mat(Color(0.55, 0.57, 0.6), 0.3, 0.8), 5)
		quad(P(q0.x, 14.0, q0.z), P(q1.x, 14.0, q1.z), P(q1.x, 12.2, q1.z), P(q0.x, 12.2, q0.z), white, 3.0)
		quad(P(q0.x, 4.3, q0.z), P(q1.x, 4.3, q1.z), P(q1.x, 3.3, q1.z), P(q0.x, 3.3, q0.z), white, 3.0)
		if absf(a0 + a1) > 0.5:
			quad(P(q0.x, 3.3, q0.z), P(q1.x, 3.3, q1.z), P(q1.x, 0, q1.z), P(q0.x, 0, q0.z), glow_mat(Color(1.0, 0.88, 0.66), 0.05), 3.0)
			var m = (q0 + q1) * 0.5
			_solid(m.x, m.z, 1.5, 1.0)
	for s in [-1.0, 1.0]:
		bx(s * 11.5, 7.2, 0.4, Vector3(8.0, 14.4, 0.8), white, true, 3.0)
		for k in 4:
			bx(s * 11.5, 5.2 + k * 2.1, 0.9, Vector3(5.4, 1.7, 0.16), _mat([Color(0.5, 0.02, 0.03), Color(0.08, 0.1, 0.3), Color(0.55, 0.25, 0.03), Color(0.3, 0.03, 0.3)][(k + int(s > 0)) % 4], 0.4))
			_text.append([["КИНО", "ОБУВЬ", "МОДА", "ДЕТЯМ"][(k + int(s > 0)) % 4], P(s * 11.5, 5.2 + k * 2.1, 1.02), 1.1, Color(1.0, 0.95, 0.9)])
	# вращающаяся дверь
	drum = Node3D.new()
	drum.transform = Transform3D(b, P(0, 0, 3.0))
	add_child(drum)
	for k in 4:
		var g = BoxMesh.new()
		g.size = Vector3(1.55, 2.7, 0.04)
		var w = Node3D.new()
		w.rotation.y = k * PI / 2
		drum.add_child(w)
		mesh(g, Vector3(0.8, 1.38, 0), color_mat(Color(0.4, 0.5, 0.55, 0.3), 0.03, 0.7), w)
		for y in [0.05, 2.72]:
			var e = BoxMesh.new()
			e.size = Vector3(1.6, 0.08, 0.07)
			mesh(e, Vector3(0.8, y, 0), _mat(Color(0.5, 0.52, 0.55), 0.25, 0.9), w)
	rod(P(0, 0, 3.0), P(0, 2.9, 3.0), 0.06, 0.06, _mat(Color(0.5, 0.52, 0.55), 0.25, 0.9), 8)
	rod(P(0, 2.85, 3.0), P(0, 3.35, 3.0), 1.9, 1.9, _mat(Color(0.3, 0.31, 0.33), 0.3, 0.8), 20)
	for k in 10:
		var g2 = 0.55 + k * 0.23
		for s in [-1.0, 1.0]:
			rod(P(s * sin(g2) * 1.75, 0, 3.0 + cos(g2) * 1.75), P(s * sin(g2) * 1.75, 2.85, 3.0 + cos(g2) * 1.75), 0.03, 0.03, _mat(Color(0.5, 0.52, 0.55), 0.25, 0.9), 5)
	bx(0, 1.4, 1.2, Vector3(3.4, 2.8, 0.05), glow_mat(Color(1.0, 0.9, 0.72), 0.13))
	_lamps3.append([P(0, 2.5, 5.6), Color(1.0, 0.88, 0.66), 3.2, 11.0])
	_text.append(["АКВАРЕЛЬ", P(0, 13.1, 3.25), 1.5, Color(0.4, 0.75, 1.0)])
	_lamps3.append([P(0, 12.5, 7.0), Color(0.4, 0.7, 1.0), 4.0, 16.0])


# ---------- Браво Сити: красная башня со стеклом, синие крылья ----------

func _karusel() -> void:
	var white = pbr("paintw", Color(1.05, 1.05, 1.05))
	var red = _mat(Color(0.55, 0.02, 0.025), 0.35)
	var blue = _mat(Color(0.02, 0.06, 0.28), 0.3, 0.3)
	for s in [-1.0, 1.0]:
		bx(s * 4.2, 8.0, 0.9, Vector3(2.6, 16.0, 2.4), red, true)
		bx(s * 4.2, 15.0, 1.0, Vector3(3.0, 1.2, 2.8), white, false, 3.0)
		# боковые крылья: белые панели, синее остекление
		bx(s * 17.0, 9.2, 0.3, Vector3(22.0, 2.6, 0.5), white, false, 3.0)
		_curtain(s * 17.0 - 10.5, s * 17.0 + 10.5, 1.0, 7.8, 0.3, 12, 4)
		bx(s * 17.0, 0.5, 0.35, Vector3(22.0, 1.0, 0.5), blue)
		bx(s * 17.0, 8.1, 0.6, Vector3(22.0, 0.35, 1.0), blue)
		_solid(s * 17.0, 0.3, 22.0, 0.6)
	_curtain(-2.9, 2.9, 3.9, 14.4, 0.9, 4, 7, 0.045)
	bx(0, 15.0, 1.0, Vector3(6.4, 1.2, 2.8), white, false, 3.0)
	bx(0, 16.3, 1.0, Vector3(13.0, 0.5, 4.0), white, false, 3.0)
	bx(0, 3.65, 2.0, Vector3(6.6, 0.3, 3.6), blue)
	_doors(4.8, 3.1, 0.7)
	_text.append(["BRAVO", P(0, 20.6, 1.4), 3.0, Color(1.0, 0.1, 0.08)])
	_text.append(["CITY", P(2.2, 18.2, 1.4), 1.6, Color(1.0, 0.1, 0.08)])
	_text.append(["ТОРГОВЫЙ ЦЕНТР", P(-17, 9.2, 0.6), 1.5, Color(1.0, 0.2, 0.15)])
	_lamps3.append([P(0, 17.5, 6.0), Color(1.0, 0.12, 0.1), 5.0, 20.0])


# ---------- стоянка ----------

func _parking() -> void:
	var colors = [Color(0.5, 0.52, 0.5), Color(0.03, 0.08, 0.16), Color(0.16, 0.02, 0.025), Color(0.03, 0.03, 0.035), Color(0.2, 0.22, 0.2), Color(0.6, 0.6, 0.58)]
	var line = _mat(Color(0.55, 0.55, 0.52), 0.8, 0.0)
	var rows = {"ashan": [[-34, 34, 20.0], [-34, 34, 31.0]], "karusel": [[-30, 26, 20.0], [-30, 26, 33.0]], "rio": [[14, 40, 9.0]], "akva": [[12, 34, 9.0]]}[place]
	for r in rows:
		var x: float = r[0]
		while x < r[1]:
			bx(x - 1.35, 0.045, r[2], Vector3(0.1, 0.01, 4.6), line)
			var q = P(x, 0, r[2])
			var near = absf(x) < 4.5 or q.distance_to(start_pos) < 6.0
			if not near and rng.randf() < 0.42 and not blocked(q.x, q.z, 2.4):
				car(q, yaw + (PI if rng.randf() < 0.5 else 0.0), colors[rng.randi() % colors.size()])
			x += 2.7
	# фонари стоянки
	for x in [-15.0, 15.0]:
		for z in ([14.0, 37.0] if place in ["ashan", "karusel"] else [13.0]):
			var q = P(x, 0, z)
			if blocked(q.x, q.z, 0.5):
				continue
			rod(q, q + Vector3(0, 7.0, 0), 0.09, 0.06, _mat(Color(0.25, 0.26, 0.28), 0.4, 0.7))
			box(q + Vector3(0, 7.0, 0), Vector3(1.2, 0.1, 0.3), glow_mat(Color(1.0, 0.8, 0.5), 2.0), false, 1.0, yaw)
			_lamps3.append([q + Vector3(0, 6.2, 0), Color(1.0, 0.76, 0.45), 4.0, 17.0])


# ---------- ход сцены ----------

const TALK := {
	"ashan": ["Дойди до входа", "Стоянка полная. А людей нет."],
	"rio": ["Дойди до входа", "Музыка играет. Ночью. В закрытом центре."],
	"akva": ["Дойди до входа", "Окна тёмные. Но кто-то смотрит."],
	"karusel": ["Дойди до входа", "Вывеска другая. Место то же."],
}


func begin(_retry: bool) -> void:
	main.player.walk_speed = 3.4
	Snd.ambience("amb_belly", -18.0)
	Snd.music("tension", 3.0)
	Snd.rain(true, -12.0)
	main.play_mode()
	main.hud.fade_to(0.0, 1.8)
	main.goal(TALK[place][0])
	objective = P(0, 1.6, 3.0)
	bot_goal = P(0, 0, 3.0 if place != "akva" else 5.6)
	get_tree().create_timer(2.5, false).timeout.connect(func(): if is_inside_tree() and main.playing(): main.thought(TALK[place][1]))
	var z = 5.6 if place == "akva" else 3.0
	if place == "akva":
		add_spot("door", P(0, 0, z), 2.6, "Толкнуть дверь", _enter, "turn", {"need": 2.4, "y": 1.3, "step": func(k): drum.rotation.y = yaw + k * 5.0})
	else:
		add_spot("door", P(0, 0, z), 2.6, "Раздвинуть двери", _enter, "pull", {"dir": Vector2(1, 0), "need": 1.8, "y": 1.3, "step": _slide})


func _slide(k: float) -> void:
	for l in leaves:
		var w = 1.05
		l.position = P(l.get_meta("dir") * (w + 0.15 + k * 1.0), 0, 0.75 if place != "karusel" else 0.95)


var _scared := false

## На полпути город подаёт знак: у каждого места свой.
func _scare() -> void:
	_scared = true
	var g = main.gen
	match place:
		"ashan":
			# тележка едет сама
			Snd.sfx3d("metal_heavy", self, cart.position, 6.0, 40.0, 1.7)
			var to = main.player.position + (cart.position - main.player.position).normalized() * 1.4
			create_tween().tween_property(cart, "position", Vector3(to.x, 0, to.z), 2.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			main.thought("Она катится сама. В горку.")
			await main.wait(2.6)
			if g != main.gen: return
			Snd.sfx("sting_mid", 0.0)
			main.player.shake(0.35)
		"rio":
			ghost = actor("lera", P(3.6, 4.35, 1.5), {"red_eyes": true})
			ghost.face(main.player.position)
			Snd.sfx("sting_high", -2.0)
			Hap.scare()
			main.hud.fx.glitch = 0.4
			await main.wait(1.4)
			if g != main.gen: return
			ghost.queue_free()
			main.thought("Над входом кто-то стоял.")
		"akva":
			windows(0.0)
			for l in lamps:
				if l is Dictionary and l.has("light"):
					l.light.visible = false
			for l in sign_labels:
				l.modulate = Color(0.3, 0.3, 0.3)
			Snd.sfx("metal_heavy", 4.0, 0.6)
			Hap.heavy()
			main.thought("Весь цвет ушёл.")
		"karusel":
			main.hud.fx.glitch = 0.6
			Snd.sfx("sting_low", 2.0)
			Hap.pattern([[60, 0.7, 60], [60, 0.7, 60], [200, 1.0, 0]])
			for k in 6:
				for l in sign_labels:
					l.visible = k % 2 == 1
				await main.wait(0.12)
				if g != main.gen: return
			sign_labels[0].text = "КАРУСЕЛЬ"
			sign_labels[0].font_size = int(sign_labels[0].font_size * 0.8)
			sign_labels[1].visible = false
			main.line("h_again", "Я здесь уже был. Сколько раз я здесь уже был?")


func _enter() -> void:
	var g = main.gen
	remove_spot("door")
	objective = null
	main.cutscene()
	Snd.sfx("door", 2.0, 0.8)
	Hap.heavy()
	main.player.cam_free = true
	main.cam_move(P(0, 1.6, 1.2), P(0, 1.55, -4.0), 1.5)
	main.hud.fade_to(1.0, 1.3)
	await main.wait(1.6)
	if g != main.gen: return
	Snd.rain(false)
	Snd.sfx("slam", 0.0, 0.7)
	main.go_inside()


func update(delta: float) -> void:
	super.update(delta)
	_t += delta
	if not _scared and main.playing() and main.player.position.distance_to(o) < (26.0 if place in ["ashan", "karusel"] else 17.0):
		_scare()
