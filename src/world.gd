extends Node3D
## Основа уровня: постройка геометрии, столкновения, свет, точки действия и триггеры.

const Actor = preload("res://src/actor.gd")
const HC := 6.0

var chunk := 12.0

var walls: Array = []          # Rect2 в плоскости XZ
var spots: Array = []
var triggers: Array = []
var ghouls: Array = []
var step_sound := "step_water"
var bounds := Rect2(-16, -38, 32, 76)
var astar: AStarGrid2D
var cell := 0.6
var env: Environment
var objective = null           # Vector3 или null: куда показывать метку
var time := 0.0

var _mats := {}
var _tools := {}
var _flicker: Array = []

static var _noise_cache := {}


# ---------- материалы ----------

static func noise_texture(seed_: int, freq := 0.012) -> NoiseTexture2D:
	var key = "%d_%f" % [seed_, freq]
	if not _noise_cache.has(key):
		var n = FastNoiseLite.new()
		n.seed = seed_
		n.frequency = freq
		n.fractal_octaves = 4
		var t = NoiseTexture2D.new()
		t.width = 256
		t.height = 256
		t.seamless = true
		t.generate_mipmaps = true
		t.noise = n
		_noise_cache[key] = t
	return _noise_cache[key]


## PBR-материал из текстуры assets/tex/<name>.
func pbr(name_: String, tint := Color.WHITE, rough := 1.0, metal := 0.0) -> StandardMaterial3D:
	var key = "p_%s_%s_%f_%f" % [name_, tint.to_html(), rough, metal]
	if _mats.has(key):
		return _mats[key]
	var m = StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/tex/%s_c.jpg" % name_)
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metal
	var np = "res://assets/tex/%s_n.jpg" % name_
	if ResourceLoader.exists(np):
		var nt = load(np)
		m.normal_enabled = true
		m.normal_texture = nt
		m.roughness_texture = nt
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m


func color_mat(color: Color, rough := 0.8, metal := 0.0, emission := Color.BLACK, energy := 0.0) -> StandardMaterial3D:
	var key = "c_%s_%f_%f_%s_%f" % [color.to_html(), rough, metal, emission.to_html(), energy]
	if _mats.has(key):
		return _mats[key]
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


func glow_mat(color: Color, energy := 2.0) -> StandardMaterial3D:
	return color_mat(Color(color.r * 0.2, color.g * 0.2, color.b * 0.2), 0.6, 0.0, color, energy)


# ---------- сборка мешей (склеиваем по материалам и кускам) ----------

func _tool(m: Material, at: Vector3) -> SurfaceTool:
	var key = "%d_%d_%d" % [floori(at.x / chunk), floori(at.z / chunk), m.get_instance_id()]
	if not _tools.has(key):
		var st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = [st, m]
	return _tools[key][0]


func _vert(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)


## Четырёхугольник по часовой стрелке, если смотреть с лицевой стороны.
func quad(tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, m: Material, uv := 2.0, own_uv := false) -> void:
	var st = _tool(m, (tl + br) * 0.5)
	var right = (tr - tl).normalized()
	var down = (bl - tl).normalized()
	var n = right.cross(-down).normalized()
	var pts = [tl, tr, br, bl]
	var uvs = []
	if own_uv:
		uvs = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	else:
		for p in pts:
			uvs.append(Vector2(p.dot(right), p.dot(down)) / uv)
	for i in [0, 1, 2, 0, 2, 3]:
		_vert(st, pts[i], n, uvs[i])


## Параллелепипед. solid — мешает ходить, sight — закрывает обзор.
func box(c: Vector3, s: Vector3, m: Material, solid := false, uv := 2.0, rot := 0.0, sight := true) -> void:
	var b = Basis(Vector3.UP, rot)
	var h = s * 0.5
	var ex = b.x * h.x
	var ey = Vector3.UP * h.y
	var ez = b.z * h.z
	for f in [[ez, ex, ey], [-ez, -ex, ey], [ex, -ez, ey], [-ex, ez, ey], [ey, ex, -ez], [-ey, ex, ez]]:
		var o: Vector3 = c + f[0]
		var r: Vector3 = f[1]
		var u: Vector3 = f[2]
		quad(o - r + u, o + r + u, o + r - u, o - r - u, m, uv)
	if solid:
		var wx = absf(b.x.x) * h.x + absf(b.z.x) * h.z
		var wz = absf(b.x.z) * h.x + absf(b.z.z) * h.z
		add_wall(c.x - wx, c.z - wz, c.x + wx, c.z + wz, sight and s.y > 1.4)


## Цилиндр (можно наклонить: ось от a до b).
func rod(a: Vector3, b: Vector3, r0: float, r1: float, m: Material, sides := 7, uv := 1.5) -> void:
	var axis = b - a
	var length = axis.length()
	if length < 0.001:
		return
	var up = axis / length
	var x = up.cross(Vector3.FORWARD)
	if x.length_squared() < 0.01:
		x = up.cross(Vector3.RIGHT)
	x = x.normalized()
	var z = x.cross(up).normalized()
	var st = _tool(m, a)
	for i in sides:
		var t0 = TAU * i / sides
		var t1 = TAU * (i + 1) / sides
		var n0 = x * cos(t0) + z * sin(t0)
		var n1 = x * cos(t1) + z * sin(t1)
		var p = [b + n1 * r1, b + n0 * r1, a + n0 * r0, a + n1 * r0]
		var nn = [n1, n0, n0, n1]
		var uvs = [Vector2((i + 1.0) / sides, 0), Vector2(float(i) / sides, 0), Vector2(float(i) / sides, length / uv), Vector2((i + 1.0) / sides, length / uv)]
		for k in [0, 1, 2, 0, 2, 3]:
			_vert(st, p[k], nn[k], uvs[k])


func commit() -> void:
	for key in _tools:
		var st: SurfaceTool = _tools[key][0]
		st.generate_tangents()
		var mi = MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _tools[key][1]
		add_child(mi)
	_tools.clear()


func mesh(mesh_: Mesh, pos: Vector3, m: Material, parent: Node = null) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	mi.mesh = mesh_
	mi.material_override = m
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func plane(pos: Vector3, size: Vector2, m: Material, parent: Node = null) -> MeshInstance3D:
	var p = PlaneMesh.new()
	p.size = size
	return mesh(p, pos, m, parent)


# ---------- свет, надписи, персонажи ----------

func omni(pos: Vector3, color: Color, energy: float, range_: float, shadow := false, flicker := false) -> OmniLight3D:
	var l = OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_
	l.omni_attenuation = 0.9
	l.shadow_enabled = shadow
	l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	l.light_specular = 1.0
	add_child(l)
	if flicker:
		_flicker.append({"light": l, "base": energy, "next": randf_range(0.5, 4.0), "left": 0.0})
	return l


func label3d(text: String, pos: Vector3, rot_y: float, size: float, color: Color, font := "title") -> Label3D:
	var l = Label3D.new()
	l.text = text
	l.font = load("res://assets/fonts/%s.ttf" % font)
	l.font_size = 96
	l.pixel_size = size / 96.0
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	l.rotation.y = rot_y
	l.shaded = true
	l.double_sided = false
	add_child(l)
	return l


func actor(kind: String, pos: Vector3, style := {}) -> Node3D:
	var a = Actor.new()
	add_child(a)
	a.position = pos
	a.setup(kind, style)
	return a


func add_environment(fog_density := 0.028, ambient := 0.55, sky := true, fog_color := Color(0.045, 0.05, 0.085)) -> void:
	var we = WorldEnvironment.new()
	env = Environment.new()
	if sky:
		var sm = ShaderMaterial.new()
		sm.shader = load("res://shaders/sky.gdshader")
		sm.set_shader_parameter("noise_tex", noise_texture(11))
		var s = Sky.new()
		s.sky_material = sm
		s.radiance_size = Sky.RADIANCE_SIZE_32
		env.background_mode = Environment.BG_SKY
		env.sky = s
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.38, 0.62)
	env.ambient_light_energy = ambient
	env.fog_enabled = fog_density > 0.0
	env.fog_light_color = fog_color
	env.fog_density = fog_density
	env.fog_sky_affect = 0.15
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.95
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.05
	we.environment = env
	add_child(we)


func moon(energy := 0.35) -> DirectionalLight3D:
	var l = DirectionalLight3D.new()
	l.light_color = Color(0.55, 0.65, 1.0)
	l.light_energy = energy
	l.rotation_degrees = Vector3(-48, -18, 0)
	l.shadow_enabled = true
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	l.directional_shadow_max_distance = 30.0
	add_child(l)
	return l


## Дождь: частицы, летящие за игроком.
func make_rain(amount := 420) -> GPUParticles3D:
	var p = GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.62
	p.preprocess = 0.6
	p.local_coords = false
	var pm = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(9, 0.4, 9)
	pm.direction = Vector3(0.08, -1, 0)
	pm.spread = 1.5
	pm.initial_velocity_min = 11.0
	pm.initial_velocity_max = 14.0
	pm.gravity = Vector3(0, -6, 0)
	p.process_material = pm
	var q = QuadMesh.new()
	q.size = Vector2(0.008, 0.45)
	var m = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.55, 0.62, 0.85, 0.22)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-12, -12, -12), Vector3(24, 24, 24))
	add_child(p)
	return p


func fog_sheet(pos: Vector3, size: Vector2, density := 0.22) -> void:
	var m = ShaderMaterial.new()
	m.shader = load("res://shaders/fogsheet.gdshader")
	m.set_shader_parameter("noise_tex", noise_texture(5, 0.02))
	m.set_shader_parameter("density", density)
	var mi = plane(pos, size, m)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Разлетающиеся частицы (кровь, искры, пепел).
func burst(pos: Vector3, color: Color, count := 24, speed := 3.5, glow := 0.0, gravity := -9.0, size := 0.045) -> void:
	var p = CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, gravity, 0)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.3
	var q = SphereMesh.new()
	q.radius = size * 0.5
	q.height = size
	q.radial_segments = 4
	q.rings = 2
	q.material = color_mat(color, 0.4, 0.0, color, glow)
	p.mesh = q
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.6, false).timeout.connect(p.queue_free)


# ---------- столкновения и путь ----------

var polys: Array = []          # PackedVector2Array: дома по настоящей карте
var _grid := {}                # клетка -> [прямоугольники, многоугольники]


func _cells(r: Rect2) -> Array:
	var out := []
	for x in range(floori((r.position.x - 0.7) / HC), floori((r.end.x + 0.7) / HC) + 1):
		for z in range(floori((r.position.y - 0.7) / HC), floori((r.end.y + 0.7) / HC) + 1):
			out.append(Vector2i(x, z))
	return out


func add_wall(x0: float, z0: float, x1: float, z1: float, sight := true) -> Rect2:
	var r = Rect2(x0, z0, x1 - x0, z1 - z0)
	walls.append(r)
	for c in _cells(r):
		if not _grid.has(c):
			_grid[c] = [[], [], [], []]
		_grid[c][0].append(r)
		if sight:
			_grid[c][1].append(r)
	return r


## Открыть проход (дверь, решётка).
func drop_wall(r: Rect2) -> void:
	walls.erase(r)
	for c in _cells(r):
		if _grid.has(c):
			_grid[c][0].erase(r)
			_grid[c][1].erase(r)
	if astar:
		# освобождаем только то, что не занято соседними стенами
		var a = Vector2i(((r.position - Vector2(0.5, 0.5) - bounds.position) / cell).floor()).max(Vector2i.ZERO)
		var b = Vector2i(((r.end + Vector2(0.5, 0.5) - bounds.position) / cell).floor()).min(astar.region.size - Vector2i.ONE)
		for ix in range(a.x, b.x + 1):
			for iz in range(a.y, b.y + 1):
				var q = astar.offset + Vector2(ix, iz) * cell
				astar.set_point_solid(Vector2i(ix, iz), blocked(q.x, q.y, maxf(0.4, cell * 0.53)))


func add_poly(pts: PackedVector2Array, sight := true) -> void:
	polys.append(pts)
	var r = Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	for c in _cells(r):
		if not _grid.has(c):
			_grid[c] = [[], [], [], []]
		_grid[c][2 if sight else 3].append(pts)


static func poly_hit(pts: PackedVector2Array, p: Vector2, r: float) -> bool:
	if Geometry2D.is_point_in_polygon(p, pts):
		return true
	var n = pts.size()
	for i in n:
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % n])) < r * r:
			return true
	return false


func blocked(x: float, z: float, r: float) -> bool:
	if x < bounds.position.x or x > bounds.end.x or z < bounds.position.y or z > bounds.end.y:
		return true
	var g = _grid.get(Vector2i(floori(x / HC), floori(z / HC)))
	if g == null:
		return false
	for w in g[0]:
		if x > w.position.x - r and x < w.end.x + r and z > w.position.y - r and z < w.end.y + r:
			return true
	for p in g[2]:
		if poly_hit(p, Vector2(x, z), r):
			return true
	for p in g[3]:
		if poly_hit(p, Vector2(x, z), r):
			return true
	return false


func _push(p: Vector2, r: float) -> Vector2:
	var g = _grid.get(Vector2i(floori(p.x / HC), floori(p.y / HC)))
	if g == null:
		return p
	for w in g[0]:
		var b: Rect2 = w.grow(r)
		if p.x > b.position.x and p.x < b.end.x and p.y > b.position.y and p.y < b.end.y:
			var l = p.x - b.position.x
			var t = p.y - b.position.y
			var rr = b.end.x - p.x
			var d = b.end.y - p.y
			var m = minf(minf(l, rr), minf(t, d))
			if m == l: p.x = b.position.x
			elif m == rr: p.x = b.end.x
			elif m == t: p.y = b.position.y
			else: p.y = b.end.y
	for list in [g[2], g[3]]:
		for pts in list:
			var best = INF
			var c = p
			var n = pts.size()
			for i in n:
				var q = Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % n])
				var d = q.distance_squared_to(p)
				if d < best:
					best = d
					c = q
			if best < r * r and not Geometry2D.is_point_in_polygon(p, pts):
				p = c + (p - c).normalized() * r
	return p


## Движение со скольжением вдоль стен.
func slide(pos: Vector3, d: Vector3, r: float) -> Vector3:
	var steps = maxi(1, int(ceil(Vector2(d.x, d.z).length() / 0.15)))
	var s = d / steps
	for i in steps:
		if not blocked(pos.x + s.x, pos.z + s.z, r):
			pos.x += s.x
			pos.z += s.z
			continue
		# вышли за границу стены — выталкиваем обратно по нормали, получается скольжение
		var q = Vector2(pos.x + s.x, pos.z + s.z)
		for n in 3:
			q = _push(q, r + 0.004)
		if blocked(q.x, q.y, r) or q.distance_to(Vector2(pos.x, pos.z)) > s.length() * 1.6 + 0.01:
			break
		pos.x = q.x
		pos.z = q.y
	return pos


func sees(a: Vector3, b: Vector3) -> bool:
	var p = Vector2(a.x, a.z)
	var d = Vector2(b.x, b.z) - p
	var n = maxi(1, int(d.length() / 0.35))
	for i in range(1, n):
		var pt = p + d * (float(i) / n)
		var g = _grid.get(Vector2i(floori(pt.x / HC), floori(pt.y / HC)))
		if g == null:
			continue
		for w in g[1]:
			if w.has_point(pt):
				return false
		for poly in g[2]:
			if Geometry2D.is_point_in_polygon(pt, poly):
				return false
	return true


func _mark(w: Rect2, solid: bool) -> void:
	var mg = Vector2.ONE * maxf(0.36, cell * 0.53)
	var a = Vector2i(((w.position - mg - bounds.position) / cell - Vector2(0.5, 0.5)).ceil())
	var b = Vector2i(((w.end + mg - bounds.position) / cell - Vector2(0.5, 0.5)).floor())
	a = a.max(Vector2i.ZERO)
	b = b.min(astar.region.size - Vector2i.ONE)
	if b.x >= a.x and b.y >= a.y:
		astar.fill_solid_region(Rect2i(a, b - a + Vector2i.ONE), solid)


func build_astar() -> void:
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, int(ceil(bounds.size.x / cell)), int(ceil(bounds.size.y / cell)))
	astar.cell_size = Vector2(cell, cell)
	astar.offset = bounds.position + Vector2(cell, cell) * 0.5
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for w in walls:
		_mark(w, true)
	for pts in polys:
		var r = Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			r = r.expand(p)
		r = r.grow(maxf(0.4, cell * 0.53)).intersection(bounds)
		var a = Vector2i(((r.position - bounds.position) / cell).floor()).max(Vector2i.ZERO)
		var b = Vector2i(((r.end - bounds.position) / cell).floor()).min(astar.region.size - Vector2i.ONE)
		for ix in range(a.x, b.x + 1):
			for iz in range(a.y, b.y + 1):
				if poly_hit(pts, astar.offset + Vector2(ix, iz) * cell, maxf(0.4, cell * 0.53)):
					astar.set_point_solid(Vector2i(ix, iz), true)


func _free_cell(p: Vector3) -> Vector2i:
	var i = Vector2i(((Vector2(p.x, p.z) - bounds.position) / cell).floor())
	i = i.clamp(Vector2i.ZERO, astar.region.size - Vector2i.ONE)
	if not astar.is_point_solid(i):
		return i
	# ближайшая свободная клетка, но не по ту сторону забора
	var best = i
	var best_d = INF
	var inside = blocked(p.x, p.z, 0.05)      # цель внутри предмета: просто ближайшая клетка
	for dx in range(-4, 5):
		for dz in range(-4, 5):
			var j = i + Vector2i(dx, dz)
			if not astar.region.has_point(j) or astar.is_point_solid(j):
				continue
			var q = astar.offset + Vector2(j) * cell
			var d = q.distance_to(Vector2(p.x, p.z))
			if d >= best_d + 0.001:
				continue
			for k in range(1, 1 if inside else 9):
				var m = Vector2(p.x, p.z).lerp(q, k / 8.0)
				if blocked(m.x, m.y, 0.05):
					d += 50.0
					break
			if d < best_d:
				best_d = d
				best = j
	return best


## Следующая точка пути от a к b.
func next_step(a: Vector3, b: Vector3) -> Vector3:
	if astar == null or sees_wide(a, b):
		return b
	var path = astar.get_point_path(_free_cell(a), _free_cell(b), true)
	if path.size() < 2:
		return b
	var k = 1
	# срезаем углы: берём самую дальнюю точку пути, видимую напрямую
	for i in range(mini(path.size() - 1, 8), 1, -1):
		if sees_wide(a, Vector3(path[i].x, 0, path[i].y)):
			k = i
			break
	return Vector3(path[k].x, 0, path[k].y)


func sees_wide(a: Vector3, b: Vector3) -> bool:
	var d = Vector2(b.x - a.x, b.z - a.z)
	var n = maxi(1, int(d.length() / 0.25))
	for i in range(1, n + 1):
		var t = float(i) / n
		if blocked(a.x + d.x * t, a.z + d.y * t, 0.36):
			return false
	return true


# ---------- точки действия и триггеры ----------

## Место, где можно что-то сделать жестом.
## kind: hold (держать), pull (тянуть), turn (крутить), rub (тереть), tap (бить пальцем), tune (ловить волну).
## opts: need — сколько, dir — куда тянуть, step — Callable(progress) для плавной анимации, y — высота значка.
func add_spot(id: String, pos: Vector3, radius: float, label: String, cb: Callable, kind := "hold", opts := {}) -> Dictionary:
	var s = {"id": id, "pos": pos, "r": radius, "label": label, "cb": cb, "kind": kind, "on": true, "p": 0.0,
		"need": opts.get("need", {"hold": 1.0, "pull": 1.0, "turn": 1.5, "rub": 1400.0, "tap": 7.0, "tune": 1.2}[kind]),
		"dir": opts.get("dir", Vector2(-1, 0)), "step": opts.get("step", Callable()), "y": opts.get("y", 1.1),
		"target": opts.get("target", randf_range(0.2, 0.8)), "keep": opts.get("keep", false)}
	spots.append(s)
	return s


func remove_spot(id: String) -> void:
	spots = spots.filter(func(s): return s.id != id)


func add_trigger(id: String, rect: Rect2, cb: Callable) -> void:
	triggers.append({"id": id, "rect": rect, "cb": cb})


func begin(_retry: bool) -> void:
	pass


func check_triggers(p: Vector3) -> void:
	for t in triggers.duplicate():
		if t.rect.has_point(Vector2(p.x, p.z)):
			triggers.erase(t)
			t.cb.call()


func spot_near(p: Vector3) -> Dictionary:
	for s in spots:
		if s.on and Vector2(p.x - s.pos.x, p.z - s.pos.z).length() < s.r:
			return s
	return {}


func _process(delta: float) -> void:
	time += delta
	for f in _flicker:
		if not is_instance_valid(f.light):
			continue
		f.next -= delta
		if f.next <= 0.0:
			f.left = randf_range(0.15, 0.6)
			f.next = randf_range(1.5, 7.0)
		if f.left > 0.0:
			f.left -= delta
			f.light.light_energy = f.base * (0.08 if fmod(time * 23.0, 2.0) < 1.0 else 0.8)
		else:
			f.light.light_energy = f.base


## Кассетный диктофон.
func tape_recorder(parent: Node3D) -> void:
	var b = BoxMesh.new()
	b.size = Vector3(0.24, 0.07, 0.14)
	mesh(b, Vector3.ZERO, color_mat(Color(0.05, 0.05, 0.06), 0.35, 0.3), parent)
	for x in [-0.055, 0.055]:
		var c = CylinderMesh.new()
		c.top_radius = 0.03
		c.bottom_radius = 0.03
		c.height = 0.012
		mesh(c, Vector3(x, 0.04, 0), color_mat(Color(0.6, 0.58, 0.5), 0.4), parent)
	var d = SphereMesh.new()
	d.radius = 0.009
	d.height = 0.018
	mesh(d, Vector3(0.1, 0.045, 0.05), glow_mat(Color(1.0, 0.1, 0.05), 6.0), parent)
	var l = OmniLight3D.new()
	l.light_color = Color(1.0, 0.25, 0.15)
	l.light_energy = 0.7
	l.omni_range = 2.5
	l.position = Vector3(0, 0.35, 0)
	parent.add_child(l)
