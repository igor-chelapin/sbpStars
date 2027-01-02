extends Node3D
## Живые щупальца: трубки по кривой Безье, перестраиваются каждый кадр.

const RINGS := 16
const SIDES := 7

class Arm:
	var root_offset: Vector3
	var rest: Vector3
	var phase: float
	var mesh := ArrayMesh.new()
	var node := MeshInstance3D.new()
	var tip := Vector3.ZERO
	var target := Vector3.ZERO
	var strike_time := 0.0
	var strike_len := 0.0

var arms: Array = []
var grow := 0.0
var grow_speed := 1.5
var thickness := 0.085
var _time := 0.0
var skel: Skeleton3D          # если задан, корни держатся за кость спины
var bone := -1
var body: Node3D
var _rest_inv := Basis.IDENTITY
var _mat: ShaderMaterial


func setup(count := 4, size := 1.0, thick := 0.085) -> void:
	thickness = thick
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/tentacle.gdshader")
	for i in count:
		var a = Arm.new()
		var side = -1.0 if i % 2 == 0 else 1.0
		var up = float(i / 2) / max(1.0, float((count - 1) / 2))
		a.root_offset = Vector3(side * 0.07, -0.08 + up * 0.12, 0.08)
		a.rest = Vector3(side * (0.9 + up * 0.35), -0.55 + up * 1.35, 0.35 - up * 0.2) * size
		a.phase = randf() * TAU
		a.node.mesh = a.mesh
		a.node.top_level = true
		a.node.extra_cull_margin = 8.0
		add_child(a.node)
		arms.append(a)


func attach(body_: Node3D, skeleton: Skeleton3D, bone_name: String) -> void:
	body = body_
	skel = skeleton
	bone = skel.find_bone(bone_name)
	_rest_inv = skel.get_bone_global_rest(bone).basis.orthonormalized().inverse()


## Положение спины с учётом наклона в анимации.
func _frame() -> Transform3D:
	if skel == null or bone < 0:
		return global_transform
	var pose = skel.global_transform * skel.get_bone_global_pose(bone)
	var lean = (skel.global_transform.basis.orthonormalized() * skel.get_bone_global_pose(bone).basis.orthonormalized() * _rest_inv) * skel.global_transform.basis.orthonormalized().inverse()
	return Transform3D(lean * body.global_transform.basis.orthonormalized(), pose.origin)


## Удар щупальцем в точку мира.
func strike(index: int, point: Vector3, duration := 0.5) -> void:
	var a: Arm = arms[index % arms.size()]
	a.target = point
	a.strike_time = 0.0
	a.strike_len = duration


func _process(delta: float) -> void:
	_time += delta
	grow = move_toward(grow, 1.0, delta * grow_speed)
	if not is_visible_in_tree():
		for a in arms:
			a.node.visible = false
		return
	var xf = _frame()
	for a in arms:
		a.node.visible = grow > 0.02
		var root: Vector3 = xf * a.root_offset
		var wob = Vector3(sin(_time * 2.1 + a.phase) * 0.18, sin(_time * 1.7 + a.phase * 2.0) * 0.22, cos(_time * 1.3 + a.phase) * 0.14)
		var tip: Vector3 = xf * (a.root_offset + (a.rest + wob) * grow)
		if a.strike_len > 0.0:
			a.strike_time += delta
			var k = a.strike_time / a.strike_len
			if k >= 1.0:
				a.strike_len = 0.0
			else:
				var reach = smoothstep(0.0, 0.25, k) * (1.0 - smoothstep(0.65, 1.0, k))
				tip = tip.lerp(a.target, reach)
		var back: Vector3 = xf.basis.z.normalized()
		# сначала наружу из спины и в сторону, чтобы не протыкать тело насквозь
		var out: Vector3 = xf.basis.x.normalized() * signf(a.root_offset.x)
		var p1 = root + (back * 0.6 + Vector3.UP * 0.4 + out * 0.45) * grow
		var p2 = tip.lerp(root, 0.35) + (Vector3.UP * (0.45 + 0.2 * sin(_time * 3.0 + a.phase)) + (out * 0.5 if body else Vector3.ZERO)) * grow
		_build(a, root, p1, p2, tip)


func _build(a: Arm, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var side := Vector3.RIGHT
	for r in RINGS + 1:
		var t = float(r) / RINGS
		var u = 1.0 - t
		var p = p0 * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t)
		var d = (p1 - p0) * (3.0 * u * u) + (p2 - p1) * (6.0 * u * t) + (p3 - p2) * (3.0 * t * t)
		if d.length_squared() < 0.000001:
			d = Vector3.UP
		d = d.normalized()
		side = side - d * side.dot(d)
		if side.length_squared() < 0.0001:
			side = d.cross(Vector3.UP)
		side = side.normalized()
		var other = d.cross(side)
		var radius = thickness * (1.0 - t * 0.9) * (1.0 + 0.18 * sin(t * 22.0 - _time * 6.0)) * max(grow, 0.05)
		for s in SIDES:
			var ang = TAU * s / SIDES
			var n = side * cos(ang) + other * sin(ang)
			verts.append(p + n * radius)
			norms.append(n)
			uvs.append(Vector2(t, float(s) / SIDES))
	for r in RINGS:
		for s in SIDES:
			var i0 = r * SIDES + s
			var i1 = r * SIDES + (s + 1) % SIDES
			var i2 = i0 + SIDES
			var i3 = i1 + SIDES
			idx.append_array([i0, i2, i1, i1, i2, i3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	a.mesh.clear_surfaces()
	a.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	a.mesh.surface_set_material(0, _mat)
