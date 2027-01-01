extends "res://src/city.gd"
## Родной двор по настоящей карте: дом, сквер, частный сектор и телевышка.

const DOOR := Vector3(8.5, 0, 6.42)
const MAST := Vector3(49.5, 0, 176.4)
const PARK := Vector3(83.0, 0, 42.0)

var cut := DOOR + Vector3(0, 0, 39.42)
var swing: Node3D
var swing_on := false
var searchers := true
var sky_window: MeshInstance3D
var _swing_t := 0.0
var bus: Node3D
var bus_on := false


func home(radius := 205.0) -> void:
	focus = Vector2(30, 24)
	clear_zone(Rect2(DOOR.x - 5, DOOR.z - 1, 12, 9))
	clear_zone(Rect2(PARK.x - 9, PARK.z - 7, 18, 14))
	clear_zone(Rect2(120, 2, 34, 22))
	city("home", radius, {"lamp_dead": 0.38})
	for i in 4:
		porch(Vector3(-25.5 + i * 17.0, 0, 6.42), 0.0, str(i + 1), i == 2 or i == 0)
	balconies(Vector2(-33.88, 6.38), Vector2(33.96, 6.38), 4)
	balconies(Vector2(46.68, 7.86), Vector2(114.51, 7.86), 4)
	balconies(Vector2(54.4, 31.0), Vector2(0.65, 30.5), 5, 2)
	bench(DOOR + Vector3(2.9, 0, 1.28), 0.0)
	bench(DOOR + Vector3(-14.0, 0, 1.3), 0.0)
	for b in [[Vector3(96.5, 0, 46.5), -2.4], [Vector3(89.5, 0, 54.5), 0.7], [Vector3(60, 0, 24.2), PI]]:
		bench(b[0], b[1])
	park_cars(11, Vector2(30, 10), 110.0)
	_playground()
	_bus_stop()
	_gate()
	tv_mast(MAST)


func home_done(trees := 130) -> void:
	finish_city(trees)
	put_porch_labels()
	mast_lights(MAST)
	label3d("ОНА ЖДЁТ", DOOR + Vector3(-4.6, 1.7, 0.03), 0.0, 0.6, Color(0.6, 0.02, 0.02))
	label3d("НЕ ХОДИ НОЧЬЮ", Vector3(70, 1.6, 7.92), 0.0, 0.8, Color(0.6, 0.02, 0.02))
	label3d("ОНИ ГОЛОДНЫЕ", Vector3(30, 1.6, 30.9), PI, 0.8, Color(0.55, 0.02, 0.02))
	# окно там, где этажа нет
	var q = QuadMesh.new()
	q.size = Vector2(1.35, 1.45)
	var m = glow_mat(Color(1.0, 0.25, 0.14), 2.2)
	sky_window = mesh(q, DOOR + Vector3(0.9, 14.0, 0.02), m)
	sky_window.visible = false


## Место, где нельзя ставить деревья, фонари и машины.
var _clear: Array = []

func clear_zone(r: Rect2) -> void:
	_clear.append(r)


func blocked(x: float, z: float, r: float) -> bool:
	# во время постройки (r > 0.5) запретные зоны считаются занятыми
	if r >= 0.55 and astar == null:
		for c in _clear:
			if c.has_point(Vector2(x, z)):
				return true
	return super(x, z, r)


func _bus_stop() -> void:
	var p = Vector3(141.0, 0, 12.0)
	var metal = pbr("iron", Color(0.3, 0.35, 0.4), 0.6, 0.5)
	var glass = color_mat(Color(0.3, 0.4, 0.45, 0.22), 0.05, 0.6)
	box(p + Vector3(0, 2.5, 0), Vector3(1.7, 0.1, 4.2), pbr("corr", Color(0.3, 0.4, 0.5), 0.7, 0.3))
	for z in [-2.0, 2.0]:
		for x in [-0.7, 0.7]:
			rod(p + Vector3(x, 0, z), p + Vector3(x, 2.5, z), 0.04, 0.04, metal)
	box(p + Vector3(-0.72, 1.3, 0), Vector3(0.03, 1.9, 3.9), glass)
	add_wall(p.x - 0.8, p.z - 2.0, p.x - 0.64, p.z + 2.0, false)
	box(p + Vector3(-0.35, 0.45, 0), Vector3(0.4, 0.06, 3.0), pbr("pwood", Color(1.0, 0.7, 0.5)))
	fade_light(omni(p + Vector3(0.2, 2.3, 0), Color(0.8, 0.95, 1.0), 1.6, 7.0, false, true))


func make_bus() -> void:
	bus = Node3D.new()
	add_child(bus)
	bus.position = Vector3(150.5, 0, 14.0)
	var body = BoxMesh.new()
	body.size = Vector3(2.5, 2.5, 10.5)
	mesh(body, Vector3(0, 1.65, 0), color_mat(Color(0.5, 0.45, 0.1), 0.35, 0.3), bus)
	var win = BoxMesh.new()
	win.size = Vector3(2.54, 0.9, 9.6)
	mesh(win, Vector3(0, 2.1, 0), glow_mat(Color(1.0, 0.85, 0.55), 1.1), bus)
	for i in 7:
		var bar = BoxMesh.new()
		bar.size = Vector3(2.58, 0.95, 0.12)
		mesh(bar, Vector3(0, 2.1, -4.2 + i * 1.4), color_mat(Color(0.45, 0.4, 0.1), 0.4), bus)
	for x in [-0.9, 0.9]:
		var l = BoxMesh.new()
		l.size = Vector3(0.3, 0.2, 0.05)
		mesh(l, Vector3(x, 0.9, 5.28), glow_mat(Color(1, 0.05, 0.02), 4.0), bus)
	var o = OmniLight3D.new()
	o.light_color = Color(1.0, 0.8, 0.5)
	o.light_energy = 2.5
	o.omni_range = 9.0
	o.position = Vector3(-2.0, 2.0, 0)
	bus.add_child(o)


func _playground() -> void:
	var red = pbr("paint", Color(1.0, 0.35, 0.3), 0.6, 0.3)
	var blue = pbr("metal", Color(0.4, 0.55, 0.9), 0.5, 0.5)
	var yellow = pbr("metal", Color(1.0, 0.8, 0.2), 0.5, 0.5)
	var c = PARK + Vector3(0, 0, -2.5)
	for sx in [-1.4, 1.4]:
		rod(c + Vector3(sx, 0, -0.9), c + Vector3(sx, 2.5, 0), 0.06, 0.06, red)
		rod(c + Vector3(sx, 0, 0.9), c + Vector3(sx, 2.5, 0), 0.06, 0.06, red)
		add_wall(c.x + sx - 0.12, c.z - 0.9, c.x + sx + 0.12, c.z + 0.9, false)
	rod(c + Vector3(-1.5, 2.5, 0), c + Vector3(1.5, 2.5, 0), 0.07, 0.07, red)
	swing = Node3D.new()
	swing.position = c + Vector3(0, 2.5, 0)
	add_child(swing)
	for sx in [-0.35, 0.35]:
		var m = CylinderMesh.new()
		m.top_radius = 0.015
		m.bottom_radius = 0.015
		m.height = 1.9
		mesh(m, Vector3(sx, -0.95, 0), color_mat(Color(0.35, 0.33, 0.3), 0.4, 0.9), swing)
	var seat = BoxMesh.new()
	seat.size = Vector3(0.85, 0.07, 0.32)
	mesh(seat, Vector3(0, -1.92, 0), pbr("pwood", Color(1.0, 0.6, 0.4)), swing)
	# горка
	var h = PARK + Vector3(-5.0, 0, 3.5)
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
	var k = PARK + Vector3(5.0, 0, 3.5)
	rod(k, k + Vector3(0, 0.35, 0), 1.1, 1.1, blue, 14)
	rod(k + Vector3(0, 0.35, 0), k + Vector3(0, 1.15, 0), 0.06, 0.06, red)
	for i in 6:
		var a = TAU * i / 6.0
		var e = k + Vector3(cos(a), 0, sin(a)) * 0.95
		rod(e + Vector3(0, 0.35, 0), e + Vector3(0, 0.95, 0), 0.025, 0.025, red)
		rod(e + Vector3(0, 0.95, 0), k + Vector3(0, 1.0, 0), 0.025, 0.025, red)
	add_wall(k.x - 0.9, k.z - 0.9, k.x + 0.9, k.z + 0.9, false)


var gate_wall: Rect2
var gate_node: Node3D

## Ворота телецентра.
func _gate() -> void:
	var p = Vector3(82.0, 0, 119.6)
	gate_node = Node3D.new()
	gate_node.position = p
	add_child(gate_node)
	for sx in [-1.0, 1.0]:
		var b = BoxMesh.new()
		b.size = Vector3(3.8, 2.2, 0.08)
		mesh(b, Vector3(sx * 1.95, 1.2, 0), pbr("corr", Color(0.35, 0.42, 0.5), 0.7, 0.4), gate_node)
	gate_wall = add_wall(p.x - 4.1, p.z - 0.25, p.x + 4.1, p.z + 0.25)


func open_gate() -> void:
	drop_wall(gate_wall)
	Snd.sfx3d("metal_heavy", self, gate_node.position, 12.0, 60.0, 0.6)
	var t = create_tween().set_parallel()
	t.tween_property(gate_node.get_child(0), "position:x", -5.6, 2.2)
	t.tween_property(gate_node.get_child(1), "position:x", 5.6, 2.2)


func searcher(points: Array, angry := false) -> Node3D:
	var g = Ghoul.new()
	add_child(g)
	g.init(self, main, points)
	ghouls.append(g)
	if angry:
		g.enrage()
	return g


func update(delta: float) -> void:
	super(delta)
	if swing:
		swing.rotation.x = sin(time * 2.4) * (0.75 if swing_on else 0.03)
		if swing_on:
			_swing_t -= delta
			if _swing_t <= 0.0:
				_swing_t = 1.31
				Snd.sfx3d("creak", self, swing.position, 4.0, 34.0, randf_range(0.8, 1.1))
	if bus_on and bus:
		bus.position.z -= delta * lerpf(1.0, 11.0, clampf((14.0 - bus.position.z) / 30.0, 0.0, 1.0))
		if bus.position.z < -170.0:
			bus.queue_free()
			bus = null
