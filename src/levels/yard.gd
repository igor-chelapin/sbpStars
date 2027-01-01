extends "res://src/world.gd"
## Двор между хрущёвками. Режимы: menu (фон меню), walk (глава 1), hunt (глава 3).

const Ghoul = preload("res://src/ghoul.gd")

var main
var mode := "walk"
var start_pos := Vector3(0, 0, 36)
var start_yaw := 0.0
var lamps: Array = []
var swing: Node3D
var swing_on := false
var _swing_sound := 0.0
var lera: Node3D
var shadow: Node3D
var _shadow_from := Vector3(-14, 0, -8)
var _shadow_t := -1.0
var car_light: Array = []
var pills_left := 3
var _pill_nodes := {}
var _rain: GPUParticles3D


func build() -> void:
	step_sound = "step_water"
	bounds = Rect2(-15.2, -39.2, 30.4, 78.4)
	add_environment(0.018 if mode != "hunt" else 0.026, 1.5)
	if mode == "hunt":
		env.fog_light_color = Color(0.09, 0.035, 0.05)
		env.ambient_light_color = Color(0.42, 0.33, 0.55)
	moon(0.7)
	_ground()
	_buildings()
	_props()
	_street_lamps()
	commit()
	_labels()
	for i in 7:
		fog_sheet(Vector3(randf_range(-6, 6), 0.25 + (i % 3) * 0.3, 32.0 - i * 11.0), Vector2(22, 14), 0.2)
	var probe = ReflectionProbe.new()
	probe.size = Vector3(34, 20, 84)
	probe.position = Vector3(0, 4, 0)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.box_projection = true
	probe.intensity = 0.8
	add_child(probe)
	_rain = make_rain()
	build_astar()
	if mode == "walk":
		_setup_walk()
	elif mode == "hunt":
		_setup_hunt()
	else:
		lera = actor("lera", Vector3(-5.6, 0, 23.2), {"red_eyes": true})
		omni(Vector3(-5.2, 2.6, 24.6), Color(1.0, 0.35, 0.3), 1.4, 5.0)


func _ground() -> void:
	var m = ShaderMaterial.new()
	m.shader = load("res://shaders/ground.gdshader")
	m.set_shader_parameter("albedo_tex", load("res://assets/tex/cfloor_c.jpg"))
	m.set_shader_parameter("nr_tex", load("res://assets/tex/cfloor_n.jpg"))
	m.set_shader_parameter("noise_tex", noise_texture(21, 0.018))
	m.set_shader_parameter("tint", Color(1.05, 1.02, 1.08))
	for ix in 3:
		for iz in 8:
			var x0 = -16.5 + ix * 11.0
			var z0 = -40.0 + iz * 10.0
			quad(Vector3(x0, 0, z0), Vector3(x0 + 11, 0, z0), Vector3(x0 + 11, 0, z0 + 10), Vector3(x0, 0, z0 + 10), m)
	# бордюры и дорожка к подъезду
	var curb = pbr("bunker", Color(0.55, 0.55, 0.55))
	for z in range(-34, 36, 4):
		box(Vector3(-3.6, 0.07, z), Vector3(0.18, 0.14, 3.7), curb)
		box(Vector3(3.6, 0.07, z), Vector3(0.18, 0.14, 3.7), curb)


func _facade(start: Vector3, right: Vector3, n: Vector3, length: float, wall: Material, door_u := -1.0) -> void:
	var along = Vector3(absf(right.x), 0, absf(right.z))
	var deep = Vector3(absf(n.x), 0, absf(n.z))
	var at = func(u: float, v: float, d: float) -> Vector3: return start + right * u + Vector3.UP * v + n * d
	var sz = func(w: float, h: float, d: float) -> Vector3: return along * w + Vector3.UP * h + deep * d
	var floors = 5
	var fh = 2.8
	var top = floors * fh + 0.4
	var plinth = pbr("bunker", Color(0.33, 0.31, 0.3))
	var white = pbr("plaster4", Color(0.75, 0.75, 0.72))
	var wood = pbr("pwood", Color(0.9, 0.7, 0.5))
	var glass = color_mat(Color(0.015, 0.022, 0.04), 0.04, 0.7)
	var lits = [glow_mat(Color(1.0, 0.68, 0.32), 1.25), glow_mat(Color(0.95, 0.4, 0.18), 0.9), glow_mat(Color(0.35, 0.55, 1.0), 0.8)]
	var slab = pbr("bunker", Color(0.5, 0.48, 0.46))
	var rail = pbr("iron", Color(0.35, 0.33, 0.32), 0.7, 0.4)
	# стена кусками по 10 м, чтобы свет ламп не «выключался»
	var u = 0.0
	while u < length - 0.01:
		var w = minf(10.0, length - u)
		box(at.call(u + w * 0.5, top * 0.5, -0.5), sz.call(w, top, 1.0), wall, false, 3.4)
		box(at.call(u + w * 0.5, 0.3, 0.05), sz.call(w, 0.6, 0.14), plinth)
		box(at.call(u + w * 0.5, top + 0.12, 0.0), sz.call(w, 0.24, 0.35), slab)
		u += w
	var cols = int((length - 2.0) / 3.1)
	for k in cols:
		var cu = 2.3 + k * 3.1
		if door_u >= 0.0 and absf(cu - door_u) < 2.0:
			cu = door_u
		for f in floors:
			var v = 1.75 + f * fh
			if door_u >= 0.0 and f == 0 and absf(cu - door_u) < 0.1:
				continue
			var frame = white if (k * 7 + f * 3) % 5 != 0 else wood
			var r = randf()
			var pane: Material = glass
			if r < 0.085:
				pane = lits[randi() % 3]
			box(at.call(cu, v, 0.015), sz.call(1.3, 1.5, 0.03), pane, false)
			box(at.call(cu, v + 0.79, 0.05), sz.call(1.46, 0.09, 0.1), frame)
			box(at.call(cu, v - 0.79, 0.09), sz.call(1.52, 0.08, 0.2), slab)
			box(at.call(cu - 0.69, v, 0.05), sz.call(0.08, 1.52, 0.1), frame)
			box(at.call(cu + 0.69, v, 0.05), sz.call(0.08, 1.52, 0.1), frame)
			box(at.call(cu - 0.1, v, 0.05), sz.call(0.05, 1.5, 0.06), frame)
			box(at.call(cu + 0.28, v + 0.28, 0.05), sz.call(0.8, 0.045, 0.06), frame)
			if f >= 1 and k % 3 == 1:
				var by = f * fh + 0.35
				box(at.call(cu, by, 0.45), sz.call(2.2, 0.14, 0.9), slab)
				if (k + f) % 3 == 0:
					box(at.call(cu, by + 0.6, 0.86), sz.call(2.2, 1.0, 0.06), pbr("corr", Color(0.4, 0.45, 0.5), 0.8))
				else:
					box(at.call(cu, by + 1.0, 0.86), sz.call(2.2, 0.06, 0.06), rail)
					for b in 9:
						rod(at.call(cu - 1.05 + b * 0.26, by, 0.86), at.call(cu - 1.05 + b * 0.26, by + 1.0, 0.86), 0.015, 0.015, rail, 4)
			elif f >= 1 and randf() < 0.12:
				box(at.call(cu + 1.05, v - 0.4, 0.16), sz.call(0.55, 0.4, 0.28), white)
	var pipe = pbr("iron", Color(0.4, 0.4, 0.42), 0.6, 0.5)
	var pu = 0.8
	while pu < length:
		rod(at.call(pu, 0.2, 0.14), at.call(pu, top, 0.14), 0.09, 0.09, pipe, 6)
		pu += 18.6


func _buildings() -> void:
	var panel = pbr("bunker", Color(0.62, 0.62, 0.66))
	var brick = pbr("brick2", Color(0.72, 0.62, 0.6))
	var brick_red = pbr("brick", Color(0.65, 0.55, 0.55))
	_facade(Vector3(-15.5, 0, 40), Vector3(0, 0, -1), Vector3(1, 0, 0), 80.0, panel)
	_facade(Vector3(15.5, 0, -40), Vector3(0, 0, 1), Vector3(-1, 0, 0), 80.0, brick)
	_facade(Vector3(-15.5, 0, -39.5), Vector3(1, 0, 0), Vector3(0, 0, 1), 31.0, brick_red, 15.5)
	_facade(Vector3(15.5, 0, 39.5), Vector3(-1, 0, 0), Vector3(0, 0, -1), 31.0, panel, 15.5)
	add_wall(-18, -41, -15.3, 41)
	add_wall(15.3, -41, 18, 41)
	add_wall(-16, -41, 16, -39.3)
	add_wall(-16, 39.3, 16, 41)
	# подъезд
	var steel = pbr("plates", Color(0.42, 0.3, 0.26), 0.7, 0.4)
	var slab = pbr("bunker", Color(0.45, 0.44, 0.43))
	box(Vector3(0, 1.2, -39.42), Vector3(1.5, 2.4, 0.12), steel)
	box(Vector3(-0.85, 1.25, -39.35), Vector3(0.18, 2.6, 0.2), slab)
	box(Vector3(0.85, 1.25, -39.35), Vector3(0.18, 2.6, 0.2), slab)
	box(Vector3(0, 2.75, -38.9), Vector3(3.2, 0.18, 1.4), slab)
	rod(Vector3(0.45, 1.0, -39.3), Vector3(0.45, 1.35, -39.3), 0.025, 0.025, color_mat(Color(0.6, 0.6, 0.6), 0.3, 0.9))
	box(Vector3(-1.15, 1.35, -39.32), Vector3(0.22, 0.3, 0.08), color_mat(Color(0.2, 0.2, 0.22), 0.4, 0.6))
	box(Vector3(0, 2.62, -38.7), Vector3(0.34, 0.09, 0.2), glow_mat(Color(0.75, 1.0, 0.8), 3.0))
	omni(Vector3(0, 2.4, -38.4), Color(0.7, 1.0, 0.8), 1.6, 7.0, true, true)
	# арка, откуда пришёл
	box(Vector3(0, 1.6, 39.45), Vector3(3.4, 3.2, 0.06), color_mat(Color(0.004, 0.004, 0.006), 1.0))


func _lamp_post(x: float, z: float, shadow_on: bool) -> void:
	var metal = pbr("iron", Color(0.25, 0.27, 0.28), 0.7, 0.5)
	var side = -1.0 if x > 0 else 1.0
	rod(Vector3(x, 0, z), Vector3(x, 4.3, z), 0.1, 0.06, metal, 8)
	rod(Vector3(x, 4.3, z), Vector3(x + side * 0.9, 4.55, z), 0.045, 0.035, metal, 6)
	var head = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = Vector3(0.5, 0.14, 0.24)
	head.mesh = bm
	head.material_override = glow_mat(Color(1.0, 0.62, 0.25), 4.0)
	head.position = Vector3(x + side * 1.05, 4.52, z)
	add_child(head)
	var l = omni(Vector3(x + side * 1.05, 4.25, z), Color(1.0, 0.6, 0.27), 6.5, 13.0, shadow_on, absf(z) < 3.0 or z < -20.0)
	add_wall(x - 0.14, z - 0.14, x + 0.14, z + 0.14, false)
	lamps.append({"light": l, "head": head, "pos": head.position})
	# объявление на столбе
	box(Vector3(x + side * 0.11, 1.55, z), Vector3(0.01, 0.42, 0.3), color_mat(Color(0.75, 0.73, 0.65), 0.9))


func _street_lamps() -> void:
	_lamp_post(-4.4, 27.0, true)
	_lamp_post(4.4, 13.0, false)
	_lamp_post(-4.4, 0.0, true)
	_lamp_post(4.4, -14.0, false)
	_lamp_post(-4.4, -27.0, true)


func _tree(base: Vector3, h: float) -> void:
	var bark = pbr("pwood", Color(0.45, 0.38, 0.34))
	var top = base + Vector3(randf_range(-0.3, 0.3), h, randf_range(-0.3, 0.3))
	rod(base, top, 0.22, 0.11, bark, 7)
	for i in 6:
		var from = base.lerp(top, randf_range(0.5, 1.0))
		var dir = Vector3(randf_range(-1, 1), randf_range(0.3, 1.1), randf_range(-1, 1)).normalized()
		var to = from + dir * randf_range(0.9, 1.9)
		rod(from, to, 0.07, 0.035, bark, 5)
		for j in 3:
			var f2 = from.lerp(to, randf_range(0.35, 1.0))
			var d2 = Vector3(randf_range(-1, 1), randf_range(-0.1, 1), randf_range(-1, 1)).normalized()
			var t2 = f2 + d2 * randf_range(0.4, 1.0)
			rod(f2, t2, 0.028, 0.008, bark, 4)
			rod(t2, t2 + Vector3(randf_range(-0.4, 0.4), randf_range(-0.1, 0.4), randf_range(-0.4, 0.4)), 0.009, 0.004, bark, 3)
	add_wall(base.x - 0.25, base.z - 0.25, base.x + 0.25, base.z + 0.25, false)


func _bench(p: Vector3, rot: float) -> void:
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


func _car(p: Vector3, rot: float, paint: Color, lights_on := false) -> void:
	var b = Basis(Vector3.UP, rot)
	var body = color_mat(paint, 0.22, 0.55)
	var glass = color_mat(Color(0.01, 0.015, 0.025), 0.03, 0.8)
	var tyre = pbr("rubber", Color(0.4, 0.4, 0.4))
	var chrome = color_mat(Color(0.55, 0.55, 0.58), 0.25, 0.9)
	var P = func(x: float, y: float, z: float) -> Vector3: return p + b * Vector3(x, y, z)
	box(P.call(0, 0.62, 0), Vector3(1.66, 0.5, 4.0), body, false, 2.0, rot)
	box(P.call(0, 0.4, 0), Vector3(1.6, 0.16, 3.7), tyre, false, 1.0, rot)
	# кабина: скошенные стёкла и крыша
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
	box(P.call(0, 0.45, -2.04), Vector3(1.7, 0.12, 0.12), chrome, false, 1.0, rot)
	box(P.call(0, 0.45, 2.04), Vector3(1.7, 0.12, 0.12), chrome, false, 1.0, rot)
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
			car_light.append([s, head])
	var wx = absf(b.z.x) * 2.05 + absf(b.x.x) * 0.9
	var wz = absf(b.z.z) * 2.05 + absf(b.x.z) * 0.9
	add_wall(p.x - wx, p.z - wz, p.x + wx, p.z + wz, false)


func _props() -> void:
	# деревья
	for p in [Vector3(-11, 0, 30), Vector3(10.5, 0, 31), Vector3(-12, 0, 18), Vector3(9, 0, 7), Vector3(-9.5, 0, -11), Vector3(10, 0, -24), Vector3(-11.5, 0, -31), Vector3(7.5, 0, -33)]:
		_tree(p, randf_range(3.6, 4.8))
	for d in [[Vector3(6.2, 0, 27), -PI / 2], [Vector3(-6.4, 0, -6), PI / 2], [Vector3(6.2, 0, -8), -PI / 2], [Vector3(2.9, 0, -38.2), 0.0]]:
		_bench(d[0], d[1])
		add_wall(d[0].x - 0.4, d[0].z - 0.4, d[0].x + 0.4, d[0].z + 0.4, false)
	_car(Vector3(8.0, 0, 20.5), 0.12, Color(0.16, 0.02, 0.025), true)
	_car(Vector3(-10.0, 0, -20.0), PI - 0.2, Color(0.5, 0.52, 0.5))
	_car(Vector3(-11.5, 0, 3.5), 0.05, Color(0.03, 0.08, 0.16))
	# гаражи
	var corr = pbr("corr", Color(0.45, 0.35, 0.3), 0.75, 0.3)
	var rust = pbr("rust", Color(0.6, 0.55, 0.5), 0.85, 0.3)
	for i in 4:
		var z = -1.5 - i * 3.1
		box(Vector3(12.9, 1.25, z), Vector3(4.2, 2.5, 3.0), corr, true, 2.0)
		box(Vector3(10.76, 1.1, z), Vector3(0.08, 2.1, 2.5), rust, false, 2.0)
		box(Vector3(12.8, 2.55, z), Vector3(4.6, 0.1, 3.1), rust, false, 2.0)
		box(Vector3(10.7, 1.1, z + 0.08), Vector3(0.06, 0.06, 0.3), color_mat(Color(0.5, 0.5, 0.5), 0.3, 0.9))
	# мусорные баки
	var bin = pbr("paint", Color(0.5, 0.7, 0.6), 0.6, 0.3)
	for i in 3:
		var x = 8.4 + i * 1.5
		box(Vector3(x, 0.6, 33.0), Vector3(1.2, 1.1, 1.0), bin, true, 1.4)
		box(Vector3(x, 1.22, 33.0), Vector3(1.28, 0.1, 1.08), pbr("iron", Color(0.3, 0.3, 0.3)), false)
		for k in 6:
			box(Vector3(x + randf_range(-0.6, 0.6), 0.1, 31.9 + randf_range(-0.4, 0.3)), Vector3(0.3, 0.2, 0.26), color_mat(Color(0.02, 0.02, 0.025), 0.3), false, 1.0, randf() * 3.0)
	_playground()
	# турник для ковров и бельё
	var metal = pbr("iron", Color(0.35, 0.36, 0.38), 0.6, 0.6)
	for x in [7.0, 11.0]:
		rod(Vector3(x, 0, -19), Vector3(x, 2.1, -19), 0.05, 0.05, metal)
		add_wall(x - 0.1, -19.1, x + 0.1, -18.9, false)
	rod(Vector3(7, 2.1, -19), Vector3(11, 2.1, -19), 0.04, 0.04, metal)
	box(Vector3(8.4, 1.55, -19), Vector3(1.4, 1.05, 0.04), pbr("sovcarpet", Color(0.6, 0.5, 0.5)) , false, 1.4)
	box(Vector3(10.1, 1.7, -19), Vector3(0.8, 0.75, 0.02), color_mat(Color(0.55, 0.55, 0.58), 0.9))
	# палая листва и мусор
	var leaf = [color_mat(Color(0.12, 0.07, 0.015), 0.7), color_mat(Color(0.09, 0.035, 0.01), 0.7), color_mat(Color(0.14, 0.11, 0.03), 0.7)]
	for i in 650:
		var x = randf_range(-14.5, 14.5)
		var z = randf_range(-38, 38)
		var s = randf_range(0.04, 0.11)
		var a = randf() * TAU
		var e = Vector3(cos(a), 0, sin(a)) * s
		var f = Vector3(-sin(a), 0, cos(a)) * s * 0.6
		var c = Vector3(x, 0.006 + randf() * 0.006, z)
		quad(c - e, c - f, c + e, c + f, leaf[i % 3])


func _playground() -> void:
	var red = pbr("paint", Color(1.0, 0.35, 0.3), 0.6, 0.3)
	var blue = pbr("metal", Color(0.4, 0.55, 0.9), 0.5, 0.5)
	var yellow = pbr("metal", Color(1.0, 0.8, 0.2), 0.5, 0.5)
	var c = Vector3(-8.0, 0, 15.0)
	for sx in [-1.4, 1.4]:
		rod(c + Vector3(sx, 0, -0.9), c + Vector3(sx, 2.5, 0), 0.06, 0.06, red)
		rod(c + Vector3(sx, 0, 0.9), c + Vector3(sx, 2.5, 0), 0.06, 0.06, red)
		add_wall(c.x + sx - 0.12, c.z - 0.9, c.x + sx + 0.12, c.z + 0.9, false)
	rod(c + Vector3(-1.5, 2.5, 0), c + Vector3(1.5, 2.5, 0), 0.07, 0.07, red)
	swing = Node3D.new()
	swing.position = c + Vector3(0, 2.5, 0)
	add_child(swing)
	var chain = color_mat(Color(0.35, 0.33, 0.3), 0.4, 0.9)
	for sx in [-0.35, 0.35]:
		var m = CylinderMesh.new()
		m.top_radius = 0.015
		m.bottom_radius = 0.015
		m.height = 1.9
		mesh(m, Vector3(sx, -0.95, 0), chain, swing)
	var seat = BoxMesh.new()
	seat.size = Vector3(0.85, 0.07, 0.32)
	mesh(seat, Vector3(0, -1.92, 0), pbr("pwood", Color(1.0, 0.6, 0.4)), swing)
	# горка
	var h = Vector3(-10.0, 0, 9.5)
	for sx in [-0.3, 0.3]:
		rod(h + Vector3(sx, 0, 1.2), h + Vector3(sx, 1.5, 0.5), 0.04, 0.04, blue)
		rod(h + Vector3(sx, 0, 0.0), h + Vector3(sx, 1.5, 0.0), 0.04, 0.04, blue)
	for i in 4:
		var t = (i + 1) / 5.0
		rod(h + Vector3(-0.3, 1.5 * t, 1.2 - 0.7 * t), h + Vector3(0.3, 1.5 * t, 1.2 - 0.7 * t), 0.025, 0.025, blue)
	box(h + Vector3(0, 1.5, 0.25), Vector3(0.75, 0.05, 0.6), yellow)
	var tl = h + Vector3(-0.32, 1.5, 0.0)
	var tr = h + Vector3(0.32, 1.5, 0.0)
	var bl = h + Vector3(-0.32, 0.25, -2.0)
	var br = h + Vector3(0.32, 0.25, -2.0)
	quad(bl, br, tr, tl, yellow)
	quad(br, bl, tl, tr, yellow)
	add_wall(h.x - 0.4, h.z - 2.0, h.x + 0.4, h.z + 1.2, false)
	# карусель
	var k = Vector3(-7.0, 0, 5.5)
	rod(k, k + Vector3(0, 0.35, 0), 1.1, 1.1, blue, 14)
	rod(k + Vector3(0, 0.35, 0), k + Vector3(0, 1.15, 0), 0.06, 0.06, red)
	for i in 6:
		var a = TAU * i / 6.0
		var e = k + Vector3(cos(a), 0, sin(a)) * 0.95
		rod(e + Vector3(0, 0.35, 0), e + Vector3(0, 0.95, 0), 0.025, 0.025, red)
		rod(e + Vector3(0, 0.95, 0), k + Vector3(0, 1.0, 0), 0.025, 0.025, red)
	add_wall(k.x - 0.9, k.z - 0.9, k.x + 0.9, k.z + 0.9, false)
	# песочница
	var wood = pbr("pwood", Color(0.9, 0.65, 0.45))
	var s = Vector3(-6.5, 0, -1.5 + 24.0)
	for d in [[Vector3(0, 0.15, -1), Vector3(2, 0.3, 0.12)], [Vector3(0, 0.15, 1), Vector3(2, 0.3, 0.12)], [Vector3(-1, 0.15, 0), Vector3(0.12, 0.3, 2)], [Vector3(1, 0.15, 0), Vector3(0.12, 0.3, 2)]]:
		box(s + d[0], d[1], wood)


func _labels() -> void:
	label3d("НЕ ХОДИ НОЧЬЮ", Vector3(15.43, 1.6, 9.0), -PI / 2, 0.75, Color(0.65, 0.02, 0.02))
	label3d("ОНИ ГОЛОДНЫЕ", Vector3(-15.43, 1.5, -15.0), PI / 2, 0.8, Color(0.6, 0.03, 0.03))
	label3d("ОНА ЖДЁТ", Vector3(-4.6, 1.7, -39.38), 0.0, 0.6, Color(0.6, 0.02, 0.02))
	label3d("Подъезд № 3", Vector3(0, 3.05, -38.18), 0.0, 0.26, Color(0.9, 0.9, 0.85), "ui")
	label3d("ул. Советская, 31", Vector3(5.8, 3.1, -39.38), 0.0, 0.3, Color(0.85, 0.85, 0.8), "ui")
	var neon = label3d("АПТЕКА 24", Vector3(-15.35, 3.4, 22.0), PI / 2, 0.7, Color(0.1, 1.0, 0.45), "ui")
	neon.shaded = false
	omni(Vector3(-14.4, 3.0, 22.0), Color(0.15, 1.0, 0.45), 1.6, 8.0, false, true)
	for l in lamps:
		var side = -1.0 if l.pos.x > 0 else 1.0
		var px = l.pos.x - side * 1.05 + side * 0.125
		label3d("ПРОПАЛ\nЧЕЛОВЕК", Vector3(px, 1.6, l.pos.z), side * PI / 2, 0.065, Color(0.1, 0.02, 0.02), "ui")


# ---------- глава 1 ----------

func _setup_walk() -> void:
	start_pos = Vector3(0, 0, 36)
	lera = actor("lera", Vector3(2.9, 0.0, -38.05), {})
	lera.face(lera.position + Vector3(0, 0, 5))
	lera.play("Sitting_Idle", 0.0)
	objective = Vector3(0, 1.4, -39.2)
	add_trigger("intro", Rect2(-16, 28, 32, 4), _ev_intro)
	add_trigger("swing", Rect2(-16, 20, 32, 3), _ev_swing)
	add_trigger("lamp", Rect2(-16, 3, 32, 3), _ev_lamp)
	add_trigger("shadow", Rect2(-16, -11, 32, 3), _ev_shadow)
	add_trigger("dark", Rect2(-16, -23, 32, 3), _ev_dark)
	add_trigger("meet", Rect2(-16, -40, 32, 9), _ev_meet)


func _ev_intro() -> void:
	main.line("h_quiet", "Тихо. Слишком тихо.")


func _ev_swing() -> void:
	swing_on = true
	Snd.sfx3d("creak", self, swing.position, 6.0)
	Snd.sfx("sting_low", -10.0)
	main.line("h_swing", "Ветра нет. Тогда кто качает?")


func _ev_lamp() -> void:
	var l = lamps[2]
	l.light.light_energy = 0.0
	l.head.material_override = color_mat(Color(0.05, 0.05, 0.05), 0.5)
	_flicker = _flicker.filter(func(f): return f.light != l.light)
	burst(l.pos, Color(1.0, 0.7, 0.3), 60, 4.5, 5.0)
	Snd.sfx("glass_crunch", 4.0)
	Snd.sfx("metal_heavy", 2.0, 0.6)
	main.player.shake(0.45)
	main.flash_light()


func _ev_shadow() -> void:
	shadow = actor("lera", _shadow_from, {"cloth": Color(0.03, 0.03, 0.04), "skin": Color(0.05, 0.04, 0.05), "hair": Color(0.04, 0.0, 0.0), "glow": 0.0, "red_eyes": true})
	shadow.face(Vector3(14, 0, -8))
	shadow.play("Sprint", 0.0, 1.3)
	_shadow_t = 0.0
	Snd.sfx("sting_mid", -4.0)
	Snd.sfx("whoosh", 4.0, 0.7)
	main.line("h_whothere", "Кто здесь?")


func _ev_dark() -> void:
	main.blackout()


func _ev_meet() -> void:
	main.meet_cutscene()


# ---------- глава 3 ----------

func _setup_hunt() -> void:
	start_pos = Vector3(0, 0, -36)
	start_yaw = PI
	pills_left = 3
	var spots_ = [Vector3(-12.2, 0, 12.0), Vector3(9.0, 0, -21.0), Vector3(8.0, 0, 27.5)]
	for i in spots_.size():
		_add_pill("pill%d" % i, spots_[i])
	_spawn_ghoul([Vector3(0, 0, -6), Vector3(9, 0, -12), Vector3(1, 0, -18)])
	_spawn_ghoul([Vector3(-9, 0, 9), Vector3(-2, 0, 18), Vector3(-10, 0, 25)])
	_spawn_ghoul([Vector3(6, 0, 16), Vector3(2, 0, 30), Vector3(10, 0, 12)])
	for p in [Vector3(-3, 0, -10), Vector3(5, 0, 2), Vector3(-9, 0, 24)]:
		_blood_stain(p)
	_update_goal()


func _blood_stain(p: Vector3) -> void:
	var m = color_mat(Color(0.12, 0.0, 0.0), 0.08, 0.2)
	for i in 14:
		var c = p + Vector3(randf_range(-0.9, 0.9), 0.012 + i * 0.0003, randf_range(-0.9, 0.9))
		var d = CylinderMesh.new()
		d.top_radius = randf_range(0.04, 0.3)
		d.bottom_radius = d.top_radius
		d.height = 0.002
		d.radial_segments = 9
		d.rings = 1
		mesh(d, c, m)


func _add_pill(id: String, p: Vector3) -> void:
	var n = Node3D.new()
	n.position = p + Vector3(0, 0.35, 0)
	add_child(n)
	var b = BoxMesh.new()
	b.size = Vector3(0.26, 0.16, 0.12)
	mesh(b, Vector3.ZERO, glow_mat(Color(0.35, 1.0, 0.85), 2.5), n)
	var l = OmniLight3D.new()
	l.light_color = Color(0.35, 1.0, 0.85)
	l.light_energy = 1.2
	l.omni_range = 3.5
	n.add_child(l)
	_pill_nodes[id] = n
	add_spot(id, p, 1.5, "Взять таблетки", func(): _take_pill(id))


func _take_pill(id: String) -> void:
	_pill_nodes[id].queue_free()
	_pill_nodes.erase(id)
	remove_spot(id)
	pills_left -= 1
	Snd.sfx("pickup", 3.0)
	var p = main.player
	p.hunger = maxf(0.0, p.hunger - 15.0)
	p.health = minf(100.0, p.health + 30.0)
	if pills_left == 2:
		main.line("h_pills", "Таблетки. Таблетки всё исправят.")
		_spawn_ghoul([Vector3(0, 0, -30), Vector3(-6, 0, -24)], true)
	elif pills_left == 1:
		main.thought("Не помогает. Почему не помогает?")
		_spawn_ghoul([Vector3(0, 0, 36), Vector3(-6, 0, 30)], true)
		_spawn_ghoul([Vector3(-12, 0, -8), Vector3(-6, 0, -12)], true)
	else:
		main.line("h_run", "Бежать. Наверх. Быстрее!")
		Snd.music("chase", 1.0)
		for g in ghouls:
			if is_instance_valid(g):
				g.enrage()
		add_spot("door", Vector3(0, 0, -38.6), 2.0, "Войти в подъезд", func(): main.start_chapter(4))
	_update_goal()


func _update_goal() -> void:
	if pills_left > 0:
		main.goal("Собери таблетки: %d из 3" % (3 - pills_left))
		var best = null
		for k in _pill_nodes:
			var pos: Vector3 = _pill_nodes[k].position
			if best == null or main.player_pos().distance_to(pos) < main.player_pos().distance_to(best):
				best = pos
		objective = best
	else:
		main.goal("В подъезд! Они идут!")
		objective = Vector3(0, 1.4, -39.2)


func _spawn_ghoul(points: Array, angry := false) -> void:
	var g = Ghoul.new()
	add_child(g)
	g.init(self, main, points)
	ghouls.append(g)
	if angry:
		g.enrage()


# ---------- кадр ----------

func update(delta: float) -> void:
	if swing:
		var amp = 0.75 if swing_on else 0.03
		swing.rotation.x = sin(time * 2.4) * amp
		if swing_on:
			_swing_sound -= delta
			if _swing_sound <= 0.0:
				_swing_sound = 1.31
				Snd.sfx3d("creak", self, swing.position, 2.0, 22.0, randf_range(0.8, 1.1))
	if _rain and main.player:
		_rain.global_position = main.get_camera_position() + Vector3(0, 6.5, 0)
	if _shadow_t >= 0.0 and is_instance_valid(shadow):
		_shadow_t += delta
		shadow.position.x += delta * 9.5
		if shadow.position.x > 10.0:
			shadow.queue_free()
			_shadow_t = -1.0
	if mode == "walk" and not car_light.is_empty() and main.player:
		var d = main.player_pos().distance_to(Vector3(8, 0, 20.5))
		if d < 9.0 and car_light[0][0].light_energy == 0.0:
			for c in car_light:
				c[0].light_energy = 6.0
				c[1].material_override = glow_mat(Color(1.0, 0.95, 0.8), 5.0)
			Snd.sfx("metal_heavy", 3.0, 1.4)
			Snd.sfx("sting_mid2", -8.0)
