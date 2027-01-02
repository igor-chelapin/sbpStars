extends "res://src/world.gd"
## Глава 2: квартира. Телевизор, холодильник, зеркало, стук в дверь.

const H := 2.7
const MIRROR_Z := -4.5

var main
var start_pos := Vector3(-2.6, 0, 3.6)
var start_yaw := 0.0
var step := 0
var tv_mat: ShaderMaterial
var tv_screen: MeshInstance3D
var tv_light: OmniLight3D
var tv_eyes: Array = []
var fridge_door: Node3D
var fridge_light: OmniLight3D
var _fridge_fill: OmniLight3D
var front_door: Node3D
var reflection: Node3D
var ghost: Node3D
var visitor: Node3D
var mirror_light: OmniLight3D
var crack: Node3D
var _mirroring := true
var _last := Vector3.ZERO
var phone_node: Node3D
var calendar: Label3D
var fog_glass: StandardMaterial3D
var wardrobe: Node3D
var scribbles: Array = []
var room_light: OmniLight3D
var _ring := -1.0


func build() -> void:
	step_sound = "step_carpet"
	bounds = Rect2(-4.4, -4.9, 8.8, 10.8)
	add_environment(0.0, 1.1, false)
	env.ambient_light_color = Color(0.3, 0.33, 0.5)
	_shell()
	_room()
	_kitchen()
	_bathroom()
	_mirror_world()
	_landing()
	commit()
	_lights()
	_extras()
	cell = 0.3
	build_astar()
	step = 0


func _wall(x0: float, z0: float, x1: float, z1: float, m: Material, y0 := 0.0, y1 := H, solid := true) -> void:
	var w = maxf(x1 - x0, 0.1)
	var d = maxf(z1 - z0, 0.1)
	box(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5), Vector3(w, y1 - y0, d), m, false, 1.6)
	if solid and y0 < 1.0:
		add_wall(minf(x0, (x0 + x1) * 0.5 - 0.05), minf(z0, (z0 + z1) * 0.5 - 0.05), maxf(x1, (x0 + x1) * 0.5 + 0.05), maxf(z1, (z0 + z1) * 0.5 + 0.05))


func _floor(x0: float, z0: float, x1: float, z1: float, m: Material, y := 0.0, uv := 1.6) -> void:
	quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), m, uv)


func _ceil(x0: float, z0: float, x1: float, z1: float, m: Material) -> void:
	quad(Vector3(x0, H, z1), Vector3(x1, H, z1), Vector3(x1, H, z0), Vector3(x0, H, z0), m, 2.0)


func _shell() -> void:
	var paper = pbr("paper2", Color(0.72, 0.66, 0.55))
	var hall = pbr("plaster", Color(0.6, 0.58, 0.52))
	var parquet = pbr("parquet", Color(0.8, 0.65, 0.5))
	var ceiling = pbr("ceil", Color(0.8, 0.8, 0.78))
	# комната
	_floor(-4, 1, 4, 5.5, parquet)
	_ceil(-4, 1, 4, 5.5, ceiling)
	_wall(-4.15, 1, -4, 5.5, paper)
	_wall(4, 1, 4.15, 5.5, paper)
	_wall(-4, 5.5, 4, 5.65, paper)
	_wall(-4, 0.93, -0.65, 1.07, paper)
	_wall(0.65, 0.93, 4, 1.07, paper)
	_wall(-0.65, 0.93, 0.65, 1.07, paper, 2.15, H)
	# коридор
	_floor(-4, -1, 4, 1, parquet)
	_ceil(-4, -1, 4, 1, ceiling)
	_wall(-4.15, -1, -4, 1, hall)
	_wall(4, -1, 4.15, -0.55, hall)
	_wall(4, 0.55, 4.15, 1, hall)
	_wall(4, -0.55, 4.15, 0.55, hall, 2.1, H)
	add_wall(4.0, -0.55, 4.15, 0.55)
	# кухня и ванная
	_wall(-4, -1.07, -2.65, -0.93, hall)
	_wall(-1.35, -1.07, 1.35, -0.93, hall)
	_wall(2.65, -1.07, 4, -0.93, hall)
	_wall(-2.65, -1.07, -1.35, -0.93, hall, 2.15, H)
	_wall(1.35, -1.07, 2.65, -0.93, hall, 2.15, H)
	var lino = pbr("linoleum", Color(0.7, 0.68, 0.6))
	var tile = pbr("wtile", Color(0.7, 0.78, 0.8))
	var ftile = pbr("tile", Color(0.55, 0.55, 0.58))
	_floor(-4, -4.5, 0, -1, lino, 0.0, 1.2)
	_ceil(-4, -4.5, 0, -1, ceiling)
	_wall(-4.15, -4.5, -4, -1, paper)
	_wall(-4, -4.65, 0, -4.5, paper)
	_wall(-0.07, -4.5, 0.07, -1, tile)
	_floor(0, -4.5, 4, -1, ftile, 0.0, 1.2)
	_ceil(0, -4.5, 4, -1, ceiling)
	_wall(4, -4.5, 4.15, -1, tile)
	# стена с проёмом под зеркало
	_wall(0.07, -4.6, 1.3, -4.5, tile)
	_wall(2.7, -4.6, 4, -4.5, tile)
	_wall(1.3, -4.6, 2.7, -4.5, tile, 0.0, 0.95, false)
	_wall(1.3, -4.6, 2.7, -4.5, tile, 2.15, H)
	add_wall(1.3, -4.7, 2.7, -4.45, false)
	# плинтуса и косяки
	var wood = pbr("wood", Color(0.45, 0.32, 0.24))
	for x in [-0.65, 0.65]:
		box(Vector3(x, 1.08, 1.0), Vector3(0.1, 2.16, 0.22), wood)
	for x in [-2.65, -1.35, 1.35, 2.65]:
		box(Vector3(x, 1.08, -1.0), Vector3(0.1, 2.16, 0.22), wood)
	box(Vector3(0, 2.18, 1.0), Vector3(1.4, 0.09, 0.22), wood)


func _room() -> void:
	var wood = pbr("wood", Color(0.6, 0.42, 0.3))
	var dark = pbr("pwoodb", Color(0.45, 0.32, 0.25))
	var cloth = pbr("leather", Color(0.25, 0.28, 0.4))
	# ковёр на стене и кровать
	box(Vector3(-3.97, 1.45, 3.6), Vector3(0.04, 1.7, 2.7), pbr("sovcarpet", Color(0.85, 0.8, 0.8)), false, 2.7)
	box(Vector3(-3.4, 0.25, 3.7), Vector3(1.15, 0.3, 2.3), dark, true)
	box(Vector3(-3.4, 0.48, 3.7), Vector3(1.05, 0.2, 2.2), pbr("ceil", Color(0.55, 0.52, 0.5)))
	box(Vector3(-3.4, 0.62, 3.25), Vector3(1.1, 0.12, 1.35), cloth)
	box(Vector3(-3.4, 0.64, 4.55), Vector3(0.7, 0.14, 0.45), pbr("ceil", Color(0.8, 0.78, 0.75)))
	box(Vector3(-3.4, 0.6, 4.9), Vector3(1.15, 0.9, 0.08), dark)
	# тумба и телевизор
	box(Vector3(0.9, 0.3, 5.15), Vector3(1.5, 0.6, 0.55), dark, true)
	box(Vector3(0.9, 0.96, 5.2), Vector3(0.92, 0.72, 0.5), pbr("pwood", Color(0.35, 0.22, 0.16)))
	box(Vector3(1.24, 0.96, 4.93), Vector3(0.16, 0.5, 0.03), color_mat(Color(0.06, 0.06, 0.07), 0.5))
	for y in [0.86, 1.06]:
		var knob = CylinderMesh.new()
		knob.top_radius = 0.035
		knob.bottom_radius = 0.035
		knob.height = 0.04
		var k = mesh(knob, Vector3(1.24, y, 4.9), color_mat(Color(0.6, 0.6, 0.6), 0.3, 0.9))
		k.rotation.x = PI / 2
	tv_mat = ShaderMaterial.new()
	tv_mat.shader = load("res://shaders/static.gdshader")
	tv_screen = MeshInstance3D.new()
	var q = QuadMesh.new()
	q.size = Vector2(0.6, 0.48)
	tv_screen.mesh = q
	tv_screen.material_override = tv_mat
	tv_screen.position = Vector3(0.8, 0.97, 4.94)
	tv_screen.rotation.y = PI
	add_child(tv_screen)
	rod(Vector3(0.75, 1.32, 5.2), Vector3(0.4, 1.75, 5.35), 0.008, 0.005, color_mat(Color(0.7, 0.7, 0.7), 0.3, 0.9), 4)
	rod(Vector3(1.05, 1.32, 5.2), Vector3(1.45, 1.72, 5.35), 0.008, 0.005, color_mat(Color(0.7, 0.7, 0.7), 0.3, 0.9), 4)
	# шкаф-стенка
	for i in 3:
		var x = 3.72
		var z = 2.0 + i * 1.05
		box(Vector3(x, 1.05, z), Vector3(0.5, 2.1, 1.02), wood, true)
		box(Vector3(x - 0.26, 1.05, z - 0.25), Vector3(0.02, 1.9, 0.01), dark)
		box(Vector3(x - 0.27, 1.05, z - 0.12), Vector3(0.03, 0.14, 0.03), color_mat(Color(0.7, 0.6, 0.3), 0.3, 0.9))
	# стол, стул, книги
	box(Vector3(-1.6, 0.72, 5.1), Vector3(1.1, 0.05, 0.62), wood)
	add_wall(-2.15, 4.8, -1.05, 5.5, false)
	for sx in [-0.5, 0.5]:
		for sz_ in [-0.26, 0.26]:
			rod(Vector3(-1.6 + sx, 0, 5.1 + sz_), Vector3(-1.6 + sx, 0.72, 5.1 + sz_), 0.025, 0.025, dark)
	for i in 5:
		box(Vector3(-1.9 + i * 0.012, 0.77 + i * 0.035, 5.15), Vector3(0.26, 0.03, 0.19), color_mat(Color.from_hsv(i * 0.17, 0.5, 0.25), 0.8), false, 1.0, i * 0.2)
	# окно на стене комнаты
	var glow = glow_mat(Color(0.25, 0.35, 0.7), 0.55)
	box(Vector3(-2.2, 1.55, 5.49), Vector3(1.3, 1.25, 0.02), glow)
	var white = pbr("plaster4", Color(0.75, 0.75, 0.72))
	for x in [-2.88, -2.2, -1.52]:
		box(Vector3(x, 1.55, 5.46), Vector3(0.07, 1.35, 0.06), white)
	for y in [0.9, 1.85, 2.2]:
		box(Vector3(-2.2, y, 5.46), Vector3(1.42, 0.07, 0.08), white)
	var curtain = color_mat(Color(0.22, 0.04, 0.05), 0.95)
	for i in 4:
		box(Vector3(-3.05 + i * 0.09, 1.4, 5.4 - (i % 2) * 0.05), Vector3(0.1, 2.3, 0.06), curtain)
		box(Vector3(-1.35 + i * 0.09, 1.4, 5.4 - (i % 2) * 0.05), Vector3(0.1, 2.3, 0.06), curtain)
	label3d("НЕ ЕШЬ", Vector3(-3.99, 2.35, 2.0), PI / 2, 0.22, Color(0.35, 0.02, 0.02))


func _kitchen() -> void:
	var white = pbr("plaster4", Color(0.85, 0.86, 0.84), 0.5)
	var wood = pbr("wood", Color(0.55, 0.42, 0.3))
	# холодильник «Саратов»
	var inner = color_mat(Color(0.34, 0.36, 0.37), 0.35)
	box(Vector3(-3.87, 0.8, -3.9), Vector3(0.05, 1.6, 0.66), inner, false)
	for z in [-4.21, -3.59]:
		box(Vector3(-3.58, 0.8, z), Vector3(0.62, 1.6, 0.04), color_mat(Color(0.66, 0.67, 0.65), 0.3))
		box(Vector3(-3.6, 0.8, z + (0.022 if z < -4.0 else -0.022)), Vector3(0.55, 1.5, 0.004), inner)
	for y in [0.06, 1.57]:
		box(Vector3(-3.58, y, -3.9), Vector3(0.62, 0.08, 0.66), color_mat(Color(0.66, 0.67, 0.65), 0.3))
	add_wall(-3.9, -4.23, -3.27, -3.57, false)
	# решётчатые полки
	var wire = color_mat(Color(0.6, 0.62, 0.64), 0.2, 0.9)
	for y in [0.45, 0.82, 1.2]:
		box(Vector3(-3.6, y, -3.9), Vector3(0.5, 0.006, 0.58), color_mat(Color(0.7, 0.78, 0.8, 0.25), 0.05, 0.3))
		for k in 12:
			rod(Vector3(-3.85, y - 0.004, -4.17 + k * 0.049), Vector3(-3.35, y - 0.004, -4.17 + k * 0.049), 0.003, 0.003, wire, 4)
		for x in [-3.85, -3.35]:
			rod(Vector3(x, y, -4.18), Vector3(x, y, -3.62), 0.005, 0.005, wire, 5)
	_food()
	fridge_door = Node3D.new()
	fridge_door.position = Vector3(-3.25, 0.85, -4.23)
	add_child(fridge_door)
	var bm = BoxMesh.new()
	bm.size = Vector3(0.07, 1.5, 0.66)
	mesh(bm, Vector3(0, 0, 0.33), white, fridge_door)
	var handle = BoxMesh.new()
	handle.size = Vector3(0.04, 0.35, 0.05)
	mesh(handle, Vector3(0.06, 0.2, 0.58), color_mat(Color(0.7, 0.7, 0.72), 0.25, 0.9), fridge_door)
	# плита, мойка, стол
	box(Vector3(-2.6, 0.43, -4.15), Vector3(0.7, 0.86, 0.62), white, true)
	for i in 4:
		var burner = CylinderMesh.new()
		burner.top_radius = 0.1
		burner.bottom_radius = 0.1
		burner.height = 0.03
		mesh(burner, Vector3(-2.76 + (i % 2) * 0.32, 0.88, -4.3 + (i / 2) * 0.3), pbr("iron", Color(0.15, 0.15, 0.15)))
	box(Vector3(-1.7, 0.43, -4.18), Vector3(1.0, 0.86, 0.58), wood, true)
	box(Vector3(-1.7, 0.88, -4.18), Vector3(1.02, 0.04, 0.6), pbr("metal", Color(0.7, 0.7, 0.72), 0.4, 0.8))
	box(Vector3(-2.15, 1.9, -4.35), Vector3(1.9, 0.7, 0.3), wood)
	box(Vector3(-0.75, 0.74, -2.5), Vector3(0.9, 0.05, 0.9), wood)
	add_wall(-1.2, -2.95, -0.3, -2.05, false)
	for sx in [-0.4, 0.4]:
		for sz_ in [-0.4, 0.4]:
			rod(Vector3(-0.75 + sx, 0, -2.5 + sz_), Vector3(-0.75 + sx, 0.72, -2.5 + sz_), 0.025, 0.025, wood)
	var plate = CylinderMesh.new()
	plate.top_radius = 0.17
	plate.bottom_radius = 0.13
	plate.height = 0.03
	mesh(plate, Vector3(-0.75, 0.79, -2.5), color_mat(Color(0.75, 0.74, 0.7), 0.3))
	box(Vector3(-0.72, 0.82, -2.5), Vector3(0.16, 0.05, 0.1), pbr("rust", Color(0.75, 0.25, 0.2)), false, 0.3, 0.5)
	box(Vector3(-4.0, 1.6, -2.4), Vector3(0.04, 0.9, 1.1), glow_mat(Color(0.2, 0.28, 0.55), 0.4))
	box(Vector3(-3.97, 1.6, -2.4), Vector3(0.04, 0.95, 0.06), white)
	box(Vector3(-3.97, 1.6, -2.4), Vector3(0.04, 0.06, 1.16), white)


## Еда: модели Poly Haven (CC0), колбаса и яйца свои.
func _dish(file: String, node: String, p: Vector3, yaw := 0.0, size := 1.0) -> void:
	var n = load("res://assets/food/%s/%s.gltf" % [file, file]).instantiate()
	for c in n.get_children():
		if node != "" and c.name != node:
			n.remove_child(c)
			c.free()
		elif node != "":
			c.position = Vector3.ZERO
	n.position = p
	n.rotation.y = yaw
	n.scale = Vector3.ONE * size
	add_child(n)


func _food() -> void:
	# верх: молоко, яйца, лимон
	_dish("long_life_food", "long_life_food_milk", Vector3(-3.68, 1.206, -4.08), 1.3)
	_dish("lemon", "", Vector3(-3.5, 1.258, -3.7), 0.6)
	_dish("food_apple_01", "", Vector3(-3.62, 1.206, -3.72), 0.3)
	_dish("food_apple_01", "", Vector3(-3.72, 1.206, -3.79), 2.1, 0.92)
	var carton = pbr("cardboard", Color(0.75, 0.72, 0.66), 0.95)
	box(Vector3(-3.5, 1.222, -3.95), Vector3(0.13, 0.035, 0.2), carton, false, 0.4)
	for i in 6:
		var e = SphereMesh.new()
		e.radius = 0.021
		e.height = 0.056
		e.radial_segments = 14
		e.rings = 8
		mesh(e, Vector3(-3.53 + (i % 2) * 0.06, 1.25, -4.01 + (i / 2) * 0.06), color_mat([Color(0.72, 0.5, 0.36), Color(0.78, 0.6, 0.46), Color(0.8, 0.76, 0.7)][i % 3], 0.45))
	# середина: колбаса на доске, консервы, лук
	_sausage(Vector3(-3.5, 0.856, -3.86))
	_dish("russian_food_cans_01", "russian_food_cans_01_can_fish", Vector3(-3.7, 0.826, -4.1), 0.8)
	_dish("russian_food_cans_01", "russian_food_cans_01_can_cond", Vector3(-3.6, 0.826, -4.12), 2.0)
	_dish("yellow_onion", "", Vector3(-3.72, 0.826, -3.7), 0.4)
	# низ: кастрюля с супом, банки
	_dish("pot_enamel_01", "", Vector3(-3.6, 0.456, -3.84), 0.5, 1.45)
	_dish("long_life_food", "long_life_food_tomatoes", Vector3(-3.5, 0.456, -4.11), 0.4)
	_dish("long_life_food", "long_life_food_beans", Vector3(-3.66, 0.456, -4.12), 1.4)
	# на дне: лук и бутылки
	_dish("yellow_onion", "", Vector3(-3.5, 0.1, -3.75), 1.4)
	_dish("yellow_onion", "", Vector3(-3.58, 0.1, -3.7), 2.8, 0.9)
	_dish("wine_bottles_01", "wine_bottles_01_bordeaux", Vector3(-3.6, 0.1, -4.05), 1.0)
	_dish("wine_bottles_01", "wine_bottles_01_alsace", Vector3(-3.7, 0.1, -3.97), 1.9)


## Варёно-копчёная колбаса с хвостиком, отрезанные ломтики и нож.
func _sausage(p: Vector3) -> void:
	box(p - Vector3(0, 0.022, 0), Vector3(0.2, 0.014, 0.34), pbr("wood", Color(0.9, 0.7, 0.5)), false, 0.5)
	var skin = color_mat(Color(0.24, 0.045, 0.03), 0.38)
	var r = 0.03
	var o = p + Vector3(-0.02, r - 0.014, -0.15)
	var prof = [[0.0, 0.006], [0.012, 0.018], [0.03, 0.027], [0.055, 0.03], [0.1, 0.0295], [0.15, 0.0305], [0.19, 0.03]]
	for i in prof.size() - 1:
		rod(o + Vector3(0, 0, prof[i][0]), o + Vector3(0, 0, prof[i + 1][0]), prof[i][1], prof[i + 1][1], skin, 16)
	rod(o + Vector3(0, 0, 0.004), o + Vector3(0.01, 0.006, -0.03), 0.006, 0.003, color_mat(Color(0.7, 0.66, 0.55), 0.9), 6)
	var cut = StandardMaterial3D.new()
	cut.albedo_texture = load("res://assets/tex/salami.png")
	cut.albedo_color = Color(0.85, 0.85, 0.85)
	cut.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	cut.roughness = 0.35
	cut.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q = QuadMesh.new()
	q.size = Vector2(0.061, 0.061)
	mesh(q, o + Vector3(0, 0, 0.191), cut)
	for i in 4:
		var s = mesh(q, p + Vector3(-0.03 + i * 0.012, -0.009 + i * 0.004, 0.075 + i * 0.022), cut)
		s.rotation = Vector3(-PI / 2 + 0.16, 0.3 * i, 0)
	box(p + Vector3(0.065, -0.01, 0.03), Vector3(0.018, 0.002, 0.15), color_mat(Color(0.7, 0.72, 0.75), 0.15, 0.95), false, 1.0, 0.1)
	box(p + Vector3(0.056, -0.006, -0.085), Vector3(0.016, 0.014, 0.09), color_mat(Color(0.06, 0.04, 0.03), 0.5), false, 1.0, 0.1)


func _bathroom() -> void:
	var white = color_mat(Color(0.75, 0.77, 0.76), 0.15)
	var chrome = color_mat(Color(0.7, 0.72, 0.75), 0.2, 0.9)
	for z_off in [1.0, -1.0]:
		var mz = func(z: float) -> float: return z if z_off > 0 else 2.0 * MIRROR_Z - z
		# раковина
		box(Vector3(2.0, 0.82, mz.call(-4.28)), Vector3(0.62, 0.12, 0.42), white, z_off > 0)
		rod(Vector3(2.0, 0.0, mz.call(-4.3)), Vector3(2.0, 0.78, mz.call(-4.3)), 0.09, 0.11, white, 8)
		rod(Vector3(2.0, 0.88, mz.call(-4.42)), Vector3(2.0, 1.02, mz.call(-4.42)), 0.018, 0.018, chrome)
		rod(Vector3(2.0, 1.02, mz.call(-4.42)), Vector3(2.0, 1.0, mz.call(-4.27)), 0.018, 0.018, chrome)
		# ванна
		box(Vector3(3.55, 0.3, mz.call(-3.2)), Vector3(0.85, 0.6, 1.9), white, z_off > 0)
		box(Vector3(3.55, 0.605, mz.call(-3.2)), Vector3(0.65, 0.01, 1.7), color_mat(Color(0.12, 0.01, 0.01), 0.03, 0.2))
		# труба и полотенце
		rod(Vector3(3.93, 0, mz.call(-4.4)), Vector3(3.93, H, mz.call(-4.4)), 0.035, 0.035, pbr("rust", Color(0.7, 0.6, 0.5)))
		box(Vector3(0.12, 1.2, mz.call(-2.4)), Vector3(0.05, 0.8, 0.5), color_mat(Color(0.25, 0.3, 0.35), 0.95))
		# рама зеркала
		var frame = pbr("wood", Color(0.5, 0.38, 0.28))
		var fz = mz.call(-4.49)
		for d in [[Vector3(1.28, 1.55, fz), Vector3(0.07, 1.27, 0.05)], [Vector3(2.72, 1.55, fz), Vector3(0.07, 1.27, 0.05)], [Vector3(2.0, 0.94, fz), Vector3(1.5, 0.07, 0.05)], [Vector3(2.0, 2.17, fz), Vector3(1.5, 0.07, 0.05)]]:
			box(d[0], d[1], frame)


func _mirror_world() -> void:
	## За «зеркалом» — настоящая зеркальная копия ванной.
	var tile = pbr("wtile", Color(0.7, 0.78, 0.8))
	var ftile = pbr("tile", Color(0.55, 0.55, 0.58))
	var ceiling = pbr("ceil", Color(0.8, 0.8, 0.78))
	var back = 2.0 * MIRROR_Z - (-1.0)
	_floor(0, back, 4, MIRROR_Z - 0.1, ftile, 0.0, 1.2)
	_ceil(0, back, 4, MIRROR_Z - 0.1, ceiling)
	_wall(-0.07, back, 0.07, MIRROR_Z - 0.1, tile, 0.0, H, false)
	_wall(4, back, 4.15, MIRROR_Z - 0.1, tile, 0.0, H, false)
	_wall(0.07, back - 0.1, 1.35, back, tile, 0.0, H, false)
	_wall(2.65, back - 0.1, 4, back, tile, 0.0, H, false)
	_wall(1.35, back - 0.1, 2.65, back, tile, 2.15, H, false)
	box(Vector3(2.0, 1.1, back - 0.4), Vector3(1.6, 2.3, 0.1), color_mat(Color(0.02, 0.02, 0.025), 1.0))
	# стекло
	var glass = MeshInstance3D.new()
	var q = QuadMesh.new()
	q.size = Vector2(1.4, 1.2)
	glass.mesh = q
	var gm = color_mat(Color(0.5, 0.65, 0.75, 0.09), 0.02, 0.9)
	glass.material_override = gm
	glass.position = Vector3(2.0, 1.55, MIRROR_Z - 0.02)
	add_child(glass)
	reflection = actor("hero", Vector3(2, 0, 2.0 * MIRROR_Z + 2.0), {})
	reflection.visible = false
	crack = Node3D.new()
	crack.visible = false
	add_child(crack)
	var line_mat = color_mat(Color(0.9, 0.95, 1.0, 0.55), 0.1)
	var c = Vector3(2.15, 1.62, MIRROR_Z + 0.005)
	for i in 13:
		var a = TAU * i / 13.0 + randf() * 0.3
		var mid = c + Vector3(cos(a), sin(a), 0) * randf_range(0.14, 0.3)
		var end = mid + Vector3(cos(a + randf_range(-0.6, 0.6)), sin(a + randf_range(-0.6, 0.6)), 0) * randf_range(0.15, 0.4)
		end.x = clampf(end.x, 1.33, 2.67)
		end.y = clampf(end.y, 1.0, 2.1)
		for seg in [[c, mid], [mid, end]]:
			var bm = BoxMesh.new()
			var d: Vector3 = seg[1] - seg[0]
			bm.size = Vector3(d.length(), 0.006, 0.003)
			var mi = mesh(bm, (seg[0] + seg[1]) * 0.5, line_mat, crack)
			mi.rotation.z = atan2(d.y, d.x)


func _landing() -> void:
	# лестничная площадка за входной дверью (видна в глазок)
	var green = pbr("paint", Color(0.55, 0.75, 0.62))
	var white = pbr("plaster", Color(0.65, 0.65, 0.6))
	var conc = pbr("bunker", Color(0.5, 0.5, 0.5))
	_floor(4.15, -1.6, 7.2, 1.6, conc)
	_ceil(4.15, -1.6, 7.2, 1.6, white)
	for z in [[-1.75, -1.6], [1.6, 1.75]]:
		_wall(4.15, z[0], 7.2, z[1], green, 0.0, 1.4, false)
		_wall(4.15, z[0], 7.2, z[1], white, 1.4, H, false)
	_wall(7.2, -1.6, 7.35, 1.6, green, 0.0, 1.4, false)
	_wall(7.2, -1.6, 7.35, 1.6, white, 1.4, H, false)
	box(Vector3(7.15, 1.05, 0.7), Vector3(0.08, 2.1, 0.9), pbr("leather", Color(0.3, 0.15, 0.1)))
	label3d("54", Vector3(7.09, 1.85, 0.7), -PI / 2, 0.12, Color(0.8, 0.75, 0.6), "ui")
	rod(Vector3(6.2, 0, -1.4), Vector3(6.2, H, -1.4), 0.04, 0.04, pbr("iron", Color(0.3, 0.3, 0.3)))
	label3d("ОНА НЕ УЙДЁТ", Vector3(7.19, 1.5, -0.7), -PI / 2, 0.14, Color(0.5, 0.02, 0.02))
	# входная дверь
	front_door = Node3D.new()
	front_door.position = Vector3(4.07, 0, 0)
	add_child(front_door)
	var bm = BoxMesh.new()
	bm.size = Vector3(0.09, 2.1, 1.1)
	mesh(bm, Vector3(0, 1.05, 0), pbr("leather", Color(0.35, 0.18, 0.12)), front_door)
	var eye = CylinderMesh.new()
	eye.top_radius = 0.022
	eye.bottom_radius = 0.022
	eye.height = 0.12
	var e = mesh(eye, Vector3(0, 1.58, 0), color_mat(Color(0.75, 0.6, 0.25), 0.25, 0.9), front_door)
	e.rotation.z = PI / 2
	var knob = SphereMesh.new()
	knob.radius = 0.035
	knob.height = 0.07
	mesh(knob, Vector3(-0.09, 1.0, -0.4), color_mat(Color(0.75, 0.6, 0.25), 0.25, 0.9), front_door)


func _lights() -> void:
	omni(Vector3(0.5, 2.35, 0.0), Color(1.0, 0.72, 0.4), 0.9, 5.5, true, true)
	tv_light = omni(Vector3(0.8, 1.1, 4.4), Color(0.6, 0.75, 1.0), 1.6, 5.5, true)
	omni(Vector3(-2.2, 1.7, 4.9), Color(0.35, 0.45, 0.9), 0.7, 4.0)
	omni(Vector3(-1.8, 2.4, -2.6), Color(1.0, 0.65, 0.35), 0.8, 4.5, false, true)
	omni(Vector3(2.0, 2.4, -3.2), Color(0.75, 0.9, 1.0), 1.0, 4.2)
	mirror_light = omni(Vector3(2.0, 2.4, 2.0 * MIRROR_Z + 3.2), Color(0.75, 0.9, 1.0), 1.0, 4.2)
	_fridge_fill = omni(Vector3(-2.95, 1.25, -3.85), Color(1.0, 0.95, 0.85), 0.0, 1.6)
	fridge_light = omni(Vector3(-3.36, 1.42, -3.9), Color(1.0, 0.95, 0.82), 0.0, 2.6)
	omni(Vector3(5.6, 2.4, 0.0), Color(0.75, 1.0, 0.8), 1.2, 4.5, false, true)


# ---------- сценарий ----------

func _extras() -> void:
	# телефон в коридоре
	var wood = pbr("wood", Color(0.55, 0.4, 0.3))
	box(Vector3(-3.6, 0.4, 0.62), Vector3(0.5, 0.8, 0.5), wood, true)
	phone_node = Node3D.new()
	phone_node.position = Vector3(-3.6, 0.86, 0.62)
	add_child(phone_node)
	# дисковый аппарат: корпус, трубка (второй ребёнок — её поднимают), диск
	var red = color_mat(Color(0.42, 0.03, 0.03), 0.22, 0.1)
	var b = CylinderMesh.new()
	b.top_radius = 0.105
	b.bottom_radius = 0.165
	b.height = 0.11
	b.radial_segments = 4
	b.rings = 1
	mesh(b, Vector3.ZERO, red, phone_node).rotation.y = PI / 4
	var tube = Node3D.new()
	tube.position = Vector3(0, 0.09, 0)
	phone_node.add_child(tube)
	var grip = CapsuleMesh.new()
	grip.radius = 0.017
	grip.height = 0.24
	mesh(grip, Vector3(-0.05, 0.022, 0), red, tube).rotation.x = PI / 2
	for z in [-0.1, 0.1]:
		var cup = CylinderMesh.new()
		cup.top_radius = 0.024
		cup.bottom_radius = 0.034
		cup.height = 0.045
		mesh(cup, Vector3(-0.05, 0.0, z), red, tube)
	var dial = Node3D.new()
	dial.position = Vector3(0.112, 0.018, 0)
	dial.rotation.z = -1.18
	phone_node.add_child(dial)
	var disk = CylinderMesh.new()
	disk.top_radius = 0.06
	disk.bottom_radius = 0.064
	disk.height = 0.012
	mesh(disk, Vector3.ZERO, color_mat(Color(0.72, 0.7, 0.64), 0.3), dial)
	for k in 10:
		var hole = CylinderMesh.new()
		hole.top_radius = 0.0085
		hole.bottom_radius = 0.0085
		hole.height = 0.014
		var g = 0.9 + k * 0.5
		mesh(hole, Vector3(cos(g) * 0.044, 0.001, sin(g) * 0.044), color_mat(Color(0.03, 0.03, 0.03), 0.6), dial)
	var hub = CylinderMesh.new()
	hub.top_radius = 0.022
	hub.bottom_radius = 0.024
	hub.height = 0.018
	mesh(hub, Vector3.ZERO, red, dial)
	box(Vector3(2.9, 1.6, 0.9), Vector3(0.45, 0.6, 0.08), pbr("metal", Color(0.6, 0.6, 0.62), 0.5, 0.4))
	box(Vector3(3.55, 1.3, 1.5), Vector3(0.35, 1.3, 0.25), color_mat(Color(0.06, 0.06, 0.09), 0.95))
	# отрывной календарь
	box(Vector3(0.0, 1.55, -0.92), Vector3(0.34, 0.44, 0.02), color_mat(Color(0.75, 0.73, 0.66), 0.9))
	calendar = label3d("1\nНОЯБРЯ", Vector3(0.0, 1.55, -0.905), 0.0, 0.11, Color(0.5, 0.02, 0.02), "ui")
	# дверца шкафа с диктофоном
	wardrobe = Node3D.new()
	wardrobe.position = Vector3(3.44, 1.05, 3.55)
	add_child(wardrobe)
	var d = BoxMesh.new()
	d.size = Vector3(0.04, 1.9, 0.94)
	mesh(d, Vector3(0, 0, -0.47), pbr("wood", Color(0.6, 0.42, 0.3)), wardrobe)
	# запотевшее зеркало
	var q = QuadMesh.new()
	q.size = Vector2(1.38, 1.18)
	fog_glass = StandardMaterial3D.new()
	fog_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fog_glass.albedo_color = Color(0.55, 0.62, 0.66, 0.0)
	fog_glass.roughness = 0.9
	mesh(q, Vector3(2.0, 1.55, MIRROR_Z + 0.012), fog_glass)
	# надписи, которые проступят потом
	for t in [["НЕ ВЕРЬ ЕЙ", Vector3(-3.98, 1.9, 2.0), PI / 2, 0.3], ["НЕ ВЕРЬ СЕБЕ", Vector3(0.2, 1.7, 5.48), PI, 0.3], ["1 НОЯБРЯ 1 НОЯБРЯ 1 НОЯБРЯ", Vector3(-2.2, 2.45, 1.09), 0.0, 0.17],
			["ОНА СТОИТ СЗАДИ", Vector3(2.4, 1.6, 1.09), 0.0, 0.2], ["Я УЖЕ ЭТО ЧИТАЛ", Vector3(-3.98, 0.95, 2.1), PI / 2, 0.18], ["ТЫ ОПЯТЬ ЗАБЫЛ", Vector3(0.0, 2.3, 0.92), PI, 0.2]]:
		var l = label3d(t[0], t[1], t[2], t[3], Color(0.5, 0.02, 0.02))
		l.visible = false
		scribbles.append(l)
	commit()


func begin(_retry: bool) -> void:
	var g = main.gen
	main.cutscene()
	Snd.ambience("amb_belly", -16.0)
	Snd.rain(true, -24.0)
	var cam = main.player.cam
	main.player.cam_free = true
	cam.global_transform = Transform3D(Basis.from_euler(Vector3(1.35, PI * 0.5, 0)), Vector3(-3.4, 0.85, 4.3))
	Snd.sfx("breath_heavy", 2.0)
	main.hud.fx.wobble = 1.0
	main.hud.fade_to(0.0, 2.5)
	await main.wait(2.2)
	if g != main.gen: return
	main.cam_move(Vector3(-2.75, 1.25, 3.9), Vector3(0.8, 0.9, 5.0), 1.6)
	await main.wait(1.8)
	if g != main.gen: return
	main.hud.fx.wobble = 0.0
	main.line("h_dream", "Это был сон. Конечно, это был сон.")
	await main.cam_move(Vector3(-2.4, 1.62, 3.6), Vector3(0.8, 1.0, 5.0), 2.2)
	if g != main.gen: return
	main.resume_player(Vector3(-2.4, 0, 3.6), Vector3(0.8, 0, 5.0))
	_to_step(1)


func _to_step(n: int) -> void:
	step = n
	match n:
		1:
			main.goal("Выключи телевизор")
			objective = Vector3(0.8, 1.1, 4.9)
			add_spot("tv", Vector3(1.15, 0, 4.6), 1.5, "Повернуть ручку", _tv, "turn", {"need": 1.0, "y": 0.95})
		2:
			main.goal("Ответь на звонок")
			objective = Vector3(-3.6, 1.0, 0.6)
			_ring = 0.0
			add_spot("phone", Vector3(-3.5, 0, 0.6), 1.5, "Снять трубку", _phone_call, "pull", {"dir": Vector2(0, -1), "y": 1.0, "step": func(p): phone_node.get_child(1).position.y = 0.09 + p * 0.3})
		3:
			main.goal("Ты хочешь есть. Открой холодильник")
			objective = Vector3(-3.4, 1.3, -3.9)
			add_spot("fridge", Vector3(-3.2, 0, -3.7), 1.5, "Открыть холодильник", _fridge, "pull", {"dir": Vector2(-1, 0), "y": 1.1, "step": func(p):
				fridge_door.rotation.y = p * 0.9
				fridge_light.light_energy = p * 0.9})
		4:
			main.goal("Умойся")
			objective = Vector3(2.0, 1.5, -4.4)
			add_spot("sink", Vector3(2.0, 0, -4.1), 1.5, "Открыть горячую воду", _water, "turn", {"need": 2.0, "y": 1.0, "step": func(p): fog_glass.albedo_color.a = p * 0.93})
		45:
			main.goal("Пробки выбило. Щиток в коридоре")
			for f in _flicker:
				f.light.visible = false
			mirror_light.visible = false
			main.player.set_flash(true)
			Snd.sfx("metal_heavy", 2.0, 0.8)
			objective = Vector3(2.9, 1.6, 0.92)
			add_spot("fuse", Vector3(2.9, 0, 0.8), 1.6, "Открыть щиток", _fuses, "pull", {"dir": Vector2(-1, 0), "y": 1.6})
		5:
			main.goal("Какое сегодня число?")
			objective = Vector3(0.0, 1.5, -0.92)
			calendar.text = "1\nНОЯБРЯ"
			add_spot("calendar", Vector3(0.0, 0, -0.8), 1.4, "Отрывать листки", _calendar_done, "rub", {"need": 4200.0, "y": 1.5, "keep": true, "step": _calendar_step})
		6:
			main.goal("Вернись в комнату")
			objective = Vector3(0, 1.2, 2.0)
			add_trigger("room", Rect2(-3.9, 1.3, 7.8, 4.0), _room_again)
		7:
			main.goal("Посмотри в глазок")
			objective = Vector3(4.0, 1.58, 0)
			add_spot("peep", Vector3(3.7, 0, 0), 1.2, "Прижаться к глазку", _peephole, "hold", {"need": 1.4, "y": 1.55})
		75:
			main.goal("Дверь закрыта на ключ. Где ключ?")
			objective = null
			_keys = 0
			for k in HIDING.size():
				var h = HIDING[k]
				add_spot("h%d" % k, h[0], 1.35, h[1], _search.bind(k), h[2], {"y": h[3], "dir": h[4], "need": h[5]})
		8:
			main.goal("Уходи отсюда")
			objective = Vector3(4.0, 1.2, 0)
			add_spot("out", Vector3(3.7, 0, 0), 1.2, "Открыть дверь. Тихо", _leave, "pull", {"dir": Vector2(-1, 0), "need": 1.6, "y": 1.1, "step": func(p): front_door.rotation.y = -p * 0.5})


const HIDING := [
	[Vector3(-2.7, 0, 4.4), "Приподнять подушку", "pull", 0.7, Vector2(0, -1), 1.2],
	[Vector3(-1.6, 0, 4.6), "Перебрать книги", "rub", 0.9, Vector2(1, 0), 1500.0],
	[Vector3(-1.7, 0, -3.7), "Выдвинуть ящик", "pull", 0.8, Vector2(0, 1), 1.2],
	[Vector3(-0.75, 0, -1.8), "Заглянуть под стол", "hold", 0.5, Vector2(0, 1), 1.6],
	[Vector3(3.1, 0, 2.1), "Обыскать пальто", "rub", 1.3, Vector2(1, 0), 1700.0],
	[Vector3(2.9, 0, -3.2), "Опустить руку в ванну", "hold", 0.6, Vector2(0, 1), 2.4],
]
var _keys := 0


func _search(k: int) -> void:
	var g = main.gen
	remove_spot("h%d" % k)
	_keys += 1
	Snd.sfx("pickup", -6.0, 0.8)
	if _keys == 1:
		main.thought("Пусто. Только волос. Длинный и красный.")
	elif _keys == 2:
		main.thought("Билет на автобус. Первое ноября, 01:58.")
		Snd.sfx("knock", -6.0)
		main.player.shake(0.2)
	elif _keys == 3:
		main.thought("Здесь чужой телефон. На заставке мы вдвоём.")
		main.hud.phone("Лера", "Холодно. Ищи там, где мокро.")
	elif k == 5 or _keys >= 5:
		for h in HIDING.size():
			remove_spot("h%d" % h)
		Snd.sfx("sting_high", 2.0)
		main.hud.fx.glitch = 0.7
		main.player.shake(0.8)
		await main.wait(0.6)
		if g != main.gen: return
		main.thought("Ключ. Его держала чья-то рука. И отпустила.")
		await main.wait(2.0)
		if g != main.gen: return
		_to_step(8)
	else:
		main.thought("И здесь нет.")


func _fuses() -> void:
	var g = main.gen
	remove_spot("fuse")
	while not await main.levers("ВКЛЮЧИ СВЕТ", 2, func(): Snd.sfx("m_breath", 0.0, 1.5)):
		if g != main.gen: return
	if g != main.gen: return
	for f in _flicker:
		f.light.visible = true
	mirror_light.visible = true
	Snd.sfx("metal_heavy", 0.0, 1.2)
	_to_step(5)


func _phone_call() -> void:
	var g = main.gen
	remove_spot("phone")
	_ring = -1.0
	objective = null
	main.cutscene()
	await main.say("h_call", "Алло? Кто это?", 0.8)
	if g != main.gen: return
	Snd.sfx("m_breath", 0.0, 1.4)
	await main.wait(1.6)
	if g != main.gen: return
	await main.say("r_call", "Не открывай ей. Что бы она ни говорила, не открывай.", 0.3)
	if g != main.gen: return
	Snd.sfx("click", 4.0, 0.6)
	main.thought("Это был я. Я сам себе позвонил.")
	await main.wait(2.4)
	if g != main.gen: return
	main.play_mode()
	_to_step(3)


func _calendar_step(p: float) -> void:
	var day = 1 + int(p * 28.99)
	var t = "%d\nНОЯБРЯ" % mini(day, 29)
	if calendar.text != t:
		calendar.text = t
		Snd.sfx("pickup", -8.0, randf_range(1.2, 1.5))
		Hap.tick()
		if day == 9:
			main.line("h_calendar", "Первое ноября. Второе. Третье. Почему они не кончаются?")


func _calendar_done() -> void:
	var g = main.gen
	remove_spot("calendar")
	objective = null
	Snd.sfx("sting_low", 0.0)
	await main.say("h_month", "Месяц. Меня не было целый месяц.", 0.4)
	if g != main.gen: return
	for l in scribbles:
		l.visible = true
	for f in _flicker:
		f.light.light_color = Color(1.0, 0.16, 0.1)
	tv_light.light_color = Color(1.0, 0.2, 0.15)
	_to_step(6)


func _room_again() -> void:
	var g = main.gen
	objective = null
	Snd.sfx("sting_mid", 2.0)
	main.hud.fx.glitch = 0.8
	main.player.shake(0.5)
	tv_screen.material_override = tv_mat
	tv_light.light_energy = 2.0
	await main.say("h_sameroom", "Я же только что отсюда вышел.", 0.3)
	if g != main.gen: return
	main.goal("Из шкафа кто-то говорит")
	objective = Vector3(3.4, 1.2, 3.1)
	add_spot("wardrobe", Vector3(3.2, 0, 3.1), 1.6, "Приоткрыть шкаф", _wardrobe, "pull", {"dir": Vector2(-1, 0), "need": 1.5, "y": 1.2, "step": func(p): wardrobe.rotation.y = -p * 1.4})


func _wardrobe() -> void:
	var g = main.gen
	remove_spot("wardrobe")
	objective = null
	wardrobe.rotation.y = -1.5
	main.cutscene()
	var t = Node3D.new()
	t.position = Vector3(3.55, 1.15, 3.05)
	t.rotation.y = PI / 2
	add_child(t)
	tape_recorder(t)
	main.player.cam_free = true
	main.cam_move(Vector3(3.0, 1.45, 3.05), Vector3(3.55, 1.15, 3.05), 0.8)
	main.tape(2, "Запись вторая. Она приходит, когда я голоден. Или я голоден, когда она приходит. Я уже не понимаю.")
	await main.wait(8.6)
	if g != main.gen: return
	main.resume_player(Vector3(2.4, 0, 3.0), Vector3(0, 0, 0))
	await main.wait(0.8)
	if g != main.gen: return
	_knock()


func _leave() -> void:
	var g = main.gen
	remove_spot("out")
	objective = null
	main.cutscene()
	front_door.rotation.y = -0.9
	Snd.sfx("creak", 0.0, 0.7)
	await main.wait(0.8)
	if g != main.gen: return
	await main.say("h_four", "Пятый этаж. Стоп. В нашем доме четыре этажа.", 0.8)
	if g != main.gen: return
	Snd.sfx("sting_low", 4.0)
	Hap.heavy()
	main.next_chapter()


func _tv() -> void:
	var g = main.gen
	remove_spot("tv")
	objective = null
	Snd.sfx("click", 6.0)
	tv_screen.material_override = color_mat(Color(0.01, 0.012, 0.015), 0.05, 0.5)
	tv_light.light_energy = 0.0
	await main.wait(2.0)
	if g != main.gen: return
	# телевизор включается сам
	tv_screen.material_override = tv_mat
	tv_light.light_energy = 2.5
	tv_light.light_color = Color(1.0, 0.2, 0.2)
	for x in [-0.09, 0.09]:
		var s = SphereMesh.new()
		s.radius = 0.028
		s.height = 0.03
		tv_eyes.append(mesh(s, Vector3(0.8 + x, 1.02, 4.915), glow_mat(Color(1, 0.02, 0.02), 7.0)))
	Snd.sfx("sting_high", 0.0)
	main.hud.fx.glitch = 1.0
	main.player.shake(0.7)
	await main.wait(1.3)
	if g != main.gen: return
	for e in tv_eyes:
		e.queue_free()
	tv_eyes.clear()
	tv_screen.material_override = color_mat(Color(0.01, 0.012, 0.015), 0.05, 0.5)
	tv_light.light_energy = 0.0
	Snd.sfx("click", 6.0)
	main.line("h_off", "Я же его выключил.")
	await main.wait(2.2)
	if g != main.gen: return
	_to_step(2)


func _fridge() -> void:
	var g = main.gen
	remove_spot("fridge")
	objective = null
	main.state = "cutscene"
	main.hud.set_mode("cutscene")
	Snd.sfx("creak", 0.0, 1.3)
	create_tween().tween_property(fridge_door, "rotation:y", 1.8, 0.5).set_trans(Tween.TRANS_SINE)
	fridge_light.light_energy = 0.9
	main.player.cam_free = true
	main.player.torch.visible = false
	_fridge_fill.light_energy = 0.8
	await main.cam_move(Vector3(-2.86, 1.32, -3.88), Vector3(-3.62, 0.9, -3.9), 0.9)
	if g != main.gen: return
	main.thought("Колбаса. Вчерашний суп. Так вкусно пахло раньше...")
	await main.wait(2.2)
	if g != main.gen: return
	Snd.sfx("flesh", 0.0, 0.7)
	await main.wait(0.8)
	if g != main.gen: return
	main.hud.fx.glitch = 0.8
	main.hud.fx.wobble = 2.0
	main.hud.fx.hunger = 0.8
	Snd.sfx("m_sniff", 4.0, 0.7)
	Snd.sfx("breath_heavy", 6.0)
	main.player.shake(0.8)
	main.cam_move(Vector3(-2.7, 1.15, -3.2), Vector3(-2.9, 0.0, -3.7), 0.4)
	await main.wait(1.2)
	if g != main.gen: return
	main.line("h_poison", "Это отравление. Просто отравление.")
	await main.wait(2.6)
	if g != main.gen: return
	main.hud.fx.wobble = 0.0
	main.hud.fx.hunger = 0.25
	create_tween().tween_property(fridge_door, "rotation:y", 0.0, 0.4)
	_fridge_fill.light_energy = 0.0
	fridge_light.light_energy = 0.0
	Snd.sfx("slam", -4.0)
	main.player.torch.visible = true
	main.resume_player(Vector3(-2.4, 0, -3.0), Vector3(-2.0, 0, -1.0))
	_to_step(4)


func _water() -> void:
	remove_spot("sink")
	Snd.sfx("step_water", 2.0, 0.8)
	main.goal("Зеркало запотело")
	add_spot("glass", Vector3(2.0, 0, -4.1), 1.6, "Стереть пар", _wiped, "rub", {"need": 2600.0, "y": 1.55, "keep": true, "step": func(p): fog_glass.albedo_color.a = 0.93 * (1.0 - p)})
	var l = label3d("ПЯТОГО ЭТАЖА НЕТ", Vector3(2.0, 1.75, MIRROR_Z + 0.008), 0.0, 0.15, Color(0.5, 0.02, 0.02))
	l.name = "writing"


func _wiped() -> void:
	var g = main.gen
	remove_spot("glass")
	objective = null
	fog_glass.albedo_color.a = 0.0
	await main.say("h_nofifth", "Кто это написал? Я живу один.", 0.4)
	if g != main.gen: return
	get_node("writing").queue_free()
	_mirror()


func _mirror() -> void:
	var g = main.gen
	objective = null
	main.state = "cutscene"
	main.hud.set_mode("cutscene")
	main.player.cam_free = true
	main.player.set_flash(false)
	main.player.position = Vector3(2.0, 0, -3.85)
	main.player.yaw = 0.0
	main.player.pitch = 0.0
	Snd.sfx("step_water", 2.0, 0.8)
	await main.cam_move(Vector3(2.0, 1.15, -3.95), Vector3(2.0, 0.85, -4.4), 0.9)
	if g != main.gen: return
	main.hud.fade_to(1.0, 0.35)
	for i in 3:
		Snd.sfx("step_water", 4.0, 1.4 - i * 0.15)
		await main.wait(0.4)
		if g != main.gen: return
	main.hud.fade_to(0.0, 0.4)
	await main.cam_move(Vector3(1.85, 1.6, -3.55), Vector3(2.03, 1.47, -5.2), 1.4)
	if g != main.gen: return
	await main.wait(1.2)
	if g != main.gen: return
	reflection.red_eyes(true)
	Snd.sfx("sting_low", 2.0)
	main.hud.fx.glitch = 0.6
	main.cam_move(Vector3(1.96, 1.56, -4.2), Vector3(2.0, 1.53, -5.15), 1.6)
	await main.wait(0.8)
	if g != main.gen: return
	main.line("h_eye", "Это не мои глаза. Не мои!")
	await main.wait(2.8)
	if g != main.gen: return
	# она появляется за спиной — только в отражении
	ghost = actor("lera", Vector3(2.52, -0.02, 2.0 * MIRROR_Z + 3.05), {"red_eyes": false, "skin": Color(0.85, 0.8, 0.85)})
	ghost.face(reflection.position)
	ghost.mood("ALL_Joy", 0.8)
	Snd.sfx("m_breath", 4.0, 1.5)
	await main.wait(1.6)
	if g != main.gen: return
	create_tween().tween_property(ghost, "position", Vector3(2.35, -0.02, 2.0 * MIRROR_Z + 3.5), 0.9)
	await main.wait(1.0)
	if g != main.gen: return
	ghost.red_eyes(true)
	ghost.mood("HA_Fung1", 1.0)
	ghost.mood("EYE_Surprised", 0.6)
	Snd.sfx("sting_high", 4.0)
	Snd.sfx("m_scream", 2.0, 1.4)
	main.hud.fx.glitch = 1.0
	main.player.shake(1.0)
	await main.wait(0.7)
	if g != main.gen: return
	# резко обернуться
	Snd.sfx("whoosh", 6.0)
	await main.cam_move(Vector3(1.9, 1.6, -3.8), Vector3(2.0, 1.4, -1.0), 0.22)
	if g != main.gen: return
	ghost.queue_free()
	ghost = null
	await main.wait(1.4)
	if g != main.gen: return
	await main.cam_move(Vector3(1.9, 1.58, -3.7), Vector3(2.0, 1.52, -5.4), 0.8)
	if g != main.gen: return
	reflection.red_eyes(false)
	crack.visible = true
	Snd.sfx("glass_crunch", 8.0)
	main.flash_light()
	await main.wait(1.4)
	if g != main.gen: return
	main.resume_player(Vector3(2.0, 0, -3.5), Vector3(2.0, 0, 0.0))
	main.player.set_flash(true)
	await main.wait(1.2)
	if g != main.gen: return
	_to_step(45)


func _knock() -> void:
	var g = main.gen
	for i in 3:
		Snd.sfx3d("knock", self, Vector3(4.0, 1.2, 0), 14.0, 40.0)
		Snd.sfx("knock", -2.0)
		main.player.shake(0.3)
		await main.wait(0.55)
		if g != main.gen: return
	Snd.music("lera", 3.0)
	await main.wait(0.6)
	if g != main.gen: return
	main.line("l_open", "Открой. Я принесла поесть.")
	_to_step(7)


var _banging := false

func _bang(g: int) -> void:
	_banging = true
	while _banging and g == main.gen:
		Snd.sfx("slam", 6.0, randf_range(0.8, 1.1))
		main.player.shake(0.55)
		var tw = create_tween()
		tw.tween_property(front_door, "position:x", 3.98, 0.05)
		tw.tween_property(front_door, "position:x", 4.07, 0.12)
		await main.wait(randf_range(0.45, 0.9))


func _peephole() -> void:
	var g = main.gen
	remove_spot("peep")
	objective = null
	main.state = "cutscene"
	main.hud.set_mode("cutscene")
	main.player.cam_free = true
	main.player.set_flash(false)
	main.player.position = Vector3(3.5, 0, 0)
	await main.cam_move(Vector3(3.85, 1.58, 0), Vector3(6.0, 1.5, 0), 0.8)
	if g != main.gen: return
	main.hud.fade_to(1.0, 0.25)
	await main.wait(0.35)
	if g != main.gen: return
	visitor = actor("lera", Vector3(5.9, 0, 0.15), {})
	visitor.face(Vector3(3.9, 0, 0))
	visitor.mood("ALL_Joy", 0.7)
	visitor.play("Idle_FoldArms", 0.0)
	var cam = main.player.cam
	cam.fov = 95.0
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(5.9, 1.4, 0.1) - Vector3(4.25, 1.55, 0)), Vector3(4.25, 1.55, 0))
	main.hud.fx.vignette = 2.6
	main.hud.fx.wobble = 0.35
	main.hud.fade_to(0.0, 0.3)
	await main.wait(1.8)
	if g != main.gen: return
	visitor.play("Walk", 0.2, 0.7)
	create_tween().tween_property(visitor, "position", Vector3(4.95, 0, 0.02), 1.3)
	await main.wait(1.3)
	if g != main.gen: return
	visitor.play("Idle", 0.3)
	main.line("l_hungry", "Я же знаю, какой ты голодный.")
	main.cam_look(Vector3(4.95, 1.45, 0.02), 1.0)
	await main.wait(3.0)
	if g != main.gen: return
	# бросок к глазку
	visitor.red_eyes(true)
	visitor.calm()
	visitor.mood("HA_Fung1", 1.0)
	visitor.mood("ALL_Angry", 0.8)
	visitor.mood("MTH_A", 0.45)
	Snd.sfx("m_scream", 8.0, 1.1)
	Snd.sfx("sting_high", 6.0)
	create_tween().tween_property(visitor, "position", Vector3(4.55, -0.04, 0.0), 0.1)
	main.hud.fx.glitch = 1.0
	main.player.shake(1.0)
	main.flash_light()
	await main.wait(0.75)
	if g != main.gen: return
	main.hud.fade_to(1.0, 0.05)
	Snd.sfx("slam", 10.0)
	await main.wait(0.5)
	if g != main.gen: return
	visitor.queue_free()
	visitor = null
	cam.fov = 72.0
	main.hud.fx.vignette = 1.0
	main.hud.fx.wobble = 0.0
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(4.07, 1.2, 0) - Vector3(2.9, 1.62, 0.0)), Vector3(2.9, 1.62, 0.0))
	main.hud.fade_to(0.0, 0.2)
	main.player.torch.visible = true
	main.line("l_open2", "Открой дверь!")
	_bang(g)
	while not await main.gesture("hold", "ДЕРЖИ ДВЕРЬ", "не отпускай", 9.0, 5.0):
		if g != main.gen: return
		_banging = false
		await main.jumpscare("lera", 0.8)
		if g != main.gen: return
		main.player.cam_free = true
		main.hud.fx.blood = 0.7
		_bang(g)
	_banging = false
	if g != main.gen: return
	await main.wait(1.2)
	if g != main.gen: return
	Snd.music("", 2.0)
	main.line("l_yard", "Хорошо. Я подожду.")
	await main.wait(3.4)
	if g != main.gen: return
	main.resume_player(Vector3(2.9, 0, 0), Vector3(4.0, 0, 0))
	main.player.set_flash(true)
	main.thought("Есть хочется так, что темнеет в глазах.")
	Snd.music("tension", 2.0)
	_to_step(75)


# ---------- кадр ----------

func update(delta: float) -> void:
	if _ring >= 0.0:
		_ring -= delta
		if _ring <= 0.0:
			_ring = 3.6
			Snd.sfx3d("phone_ring", self, Vector3(-3.6, 0.9, 0.6), 10.0, 40.0)
			Hap.pattern([[380, 0.55, 30], [380, 0.55, 30], [330, 0.5, 0]])
	var p = main.player
	if p == null or reflection == null:
		return
	# отражение повторяет игрока
	var near = p.position.z < -1.0 and p.position.x > 0.0
	reflection.visible = near
	if near:
		var mp = Vector3(p.position.x, 0, 2.0 * MIRROR_Z - p.position.z)
		reflection.position = mp + Vector3(0, -0.02, 0)
		reflection.rotation.y = PI - p.yaw
		var moving = _last.distance_to(p.position) > delta * 0.4
		reflection.play("Walk" if moving and main.playing() else "Idle", 0.2)
	_last = p.position
	if tv_light and tv_light.light_energy > 0.0:
		tv_light.light_energy = randf_range(1.2, 1.9)
