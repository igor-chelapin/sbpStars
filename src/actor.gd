extends Node3D
## Персонаж: VRM-модель (CC0) + анимации Quaternius, перенесённые на её скелет.

const Faces = preload("res://src/faces.gd")

var model: Node3D
var _kind := ""
var anim: AnimationPlayer
var skeleton: Skeleton3D
var current := ""
var eye_mats: Array = []
var head: BoneAttachment3D
var face_mesh: MeshInstance3D
var _shapes := {}
var _moods := {}
var _mood_now := {}
var _talk := 0.0
var _blink := 1.5
var _blink_t := 0.0
var _clock := 0.0


class FaceDriver extends Node:
	var actor

	func _process(delta: float) -> void:
		actor.animate_face(delta)


func setup(kind: String, style := {}) -> void:
	_kind = kind
	model = load("res://assets/models/%s.glb" % kind).instantiate()
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_merge_surfaces()
	anim = AnimationPlayer.new()
	model.add_child(anim)
	anim.root_node = NodePath("..")
	anim.add_animation_library("", load("res://assets/anim/%s.res" % kind))
	head = BoneAttachment3D.new()
	head.bone_name = "J_Bip_C_Head"
	skeleton.add_child(head)
	_style(style)
	_find_face()
	play("Idle", 0.0)
	# чтобы копии не двигались синхронно
	anim.seek(randf() * anim.current_animation_length, true)


func _style(style: Dictionary) -> void:
	var cloth: Color = style.get("cloth", Color.WHITE)
	var skin: Color = style.get("skin", Color.WHITE)
	var hair: Color = style.get("hair", Color.WHITE)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 1.0
		for i in mi.mesh.get_surface_count():
			var src = mi.mesh.surface_get_material(i)
			if not (src is BaseMaterial3D):
				continue
			var m: BaseMaterial3D = src.duplicate()
			var n: String = src.resource_name
			m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			m.roughness = 0.85
			m.metallic = 0.0
			m.metallic_specular = 0.08
			m.normal_enabled = false
			m.rim_enabled = true
			m.rim = 0.12
			m.rim_tint = 0.8
			m.emission_enabled = true
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			m.emission_texture = m.albedo_texture
			m.emission = Color.WHITE
			m.emission_energy_multiplier = style.get("glow", 0.07)
			# у волос VRoid цвет задан множителем поверх серой текстуры — сохраняем его
			var base: Color = src.albedo_color
			if "Eye" in n:
				if "Iris" in n:
					eye_mats.append(m)
					m.set_meta("tex", src.albedo_texture)
					m.set_meta("glow", m.emission_energy_multiplier)
					m.set_meta("base", Color(0.66, 0.66, 0.66))
				if "White" in n and style.has("sclera"):
					base = style["sclera"]
			elif "Hair" in n or "HAIR" in n:
				base *= hair
			elif "SKIN" in n or "Face" in n or "FACE" in n:
				base *= skin
			else:
				base *= cloth
			# анимешные текстуры очень светлые: приглушаем, чтобы лица не выгорали под фонарём
			var k: float = style.get("shade", 0.66)
			base = Color(base.r * k, base.g * k, base.b * k, base.a)
			m.albedo_color = base
			m.emission = base
			mi.set_surface_override_material(i, m)
	if style.get("red_eyes", false):
		red_eyes(true)


## Глаза загораются красным: радужка с узором и зрачком, блик остаётся.
func red_eyes(on: bool) -> void:
	for m in eye_mats:
		m.albedo_texture = load("res://assets/eyes/%s.png" % _kind) if on else m.get_meta("tex")
		m.emission_texture = m.albedo_texture
		m.albedo_color = Color(0.6, 0.6, 0.6) if on else m.get_meta("base")
		m.emission = Color.WHITE
		m.emission_energy_multiplier = 1.15 if on else m.get_meta("glow")


func play(name_: String, blend := 0.25, speed := 1.0, restart := false) -> void:
	if current == name_ and not restart:
		anim.speed_scale = speed
		return
	current = name_
	anim.speed_scale = speed
	if restart:
		anim.stop(true)
	anim.play(name_, blend)


## Повернуть лицом к точке (weight 1.0 — мгновенно).
func face(point: Vector3, weight := 1.0) -> void:
	var d = point - global_position
	if d.x * d.x + d.z * d.z < 0.0001:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), weight)


func forward() -> Vector3:
	return Vector3(-sin(rotation.y), 0, -cos(rotation.y))


func head_position() -> Vector3:
	return head.global_position + Vector3(0, 0.07, 0)


func _find_face() -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var n: int = mi.mesh.get_blend_shape_count()
		if n > 0:
			face_mesh = mi
			_shapes = Faces.NAMES.get(_kind, {})
			var driver := FaceDriver.new()
			driver.actor = self
			add_child(driver)
			return


## Выражение лица: "ALL_Joy", "ALL_Angry", "HA_Fung1" (клыки), "EYE_Surprised"...
func mood(name_: String, value: float) -> void:
	_moods[name_] = value


## Сразу, без плавного перехода.
func snap_mood() -> void:
	for k in _moods:
		_mood_now[k] = _moods[k]
	if face_mesh:
		animate_face(0.0)


func calm() -> void:
	for k in _moods:
		_moods[k] = 0.0


## Шевелить губами столько секунд.
func talk(seconds: float) -> void:
	_talk = seconds


func _shape(name_: String, value: float) -> void:
	if _shapes.has(name_):
		face_mesh.set_blend_shape_value(_shapes[name_], value)


func animate_face(delta: float) -> void:
	_clock += delta
	_blink -= delta
	if _blink <= 0.0:
		_blink = randf_range(2.0, 5.0)
		_blink_t = 0.16
	_blink_t = maxf(0.0, _blink_t - delta)
	_shape("EYE_Close", 1.0 if _blink_t > 0.0 and not _moods.get("EYE_Surprised", 0.0) > 0.1 else 0.0)
	for k in _moods:
		_mood_now[k] = move_toward(_mood_now.get(k, 0.0), _moods[k], delta * 3.5)
		_shape(k, _mood_now[k])
	var a := 0.0
	var o := 0.0
	if _talk > 0.0:
		_talk -= delta
		a = clampf(absf(sin(_clock * 11.0)) * 0.75 + sin(_clock * 23.0) * 0.2, 0.0, 1.0)
		o = clampf(sin(_clock * 7.0) * 0.5, 0.0, 1.0)
	_shape("MTH_A", maxf(a, _moods.get("MTH_A", 0.0)))
	_shape("MTH_O", o)


## Костяная маска на нижней половине лица.
var mask_parts: Array = []


## Каким его видит герой (маска, красные глаза) и какой он на самом деле.
func reveal(human: bool) -> void:
	for m in mask_parts:
		m.visible = not human
	red_eyes(not human)


func wear_mask() -> void:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w = 10
	var h = 5
	var pt = func(i: int, j: int) -> Vector3:
		var a = lerpf(-1.25, 1.25, float(i) / w)
		var y = lerpf(0.045, -0.035, float(j) / h)
		var r = 0.098 - absf(y - 0.0) * 0.25
		return Vector3(sin(a) * r, y - 0.022, -cos(a) * r - 0.012)
	for i in w:
		for j in h:
			for k in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				var p: Vector3 = pt.call(i + k[0], j + k[1])
				st.set_normal(Vector3(p.x, 0, p.z).normalized())
				st.add_vertex(p)
	var mi = MeshInstance3D.new()
	mi.mesh = st.commit()
	var m = StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.46, 0.39)
	m.roughness = 0.45
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	head.add_child(mi)
	mask_parts.append(mi)
	for i in 7:
		var tooth = MeshInstance3D.new()
		var b = BoxMesh.new()
		b.size = Vector3(0.006, 0.028, 0.006)
		tooth.mesh = b
		var tm = StandardMaterial3D.new()
		tm.albedo_color = Color(0.05, 0.0, 0.0)
		tooth.material_override = tm
		var a = lerpf(-0.6, 0.6, i / 6.0)
		tooth.position = Vector3(sin(a) * 0.1, -0.029, -cos(a) * 0.1 - 0.012)
		head.add_child(tooth)
		mask_parts.append(tooth)


static var _merged := {}


## Волосы VRoid — это 40+ кусочков. Склеиваем одинаковые по материалу: в разы меньше вызовов отрисовки.
func _merge_surfaces() -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var src: ArrayMesh = mi.mesh
		if src.get_blend_shape_count() > 0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		var key := src.get_instance_id()
		if not _merged.has(key):
			_merged[key] = [src, _merge(src)]
		mi.mesh = _merged[key][1]


func _merge(src: ArrayMesh) -> ArrayMesh:
	var groups := {}
	for i in src.get_surface_count():
		var m := src.surface_get_material(i)
		if not groups.has(m):
			groups[m] = []
		groups[m].append(src.surface_get_arrays(i))
	var out := ArrayMesh.new()
	for m in groups:
		var all: Array = groups[m][0]
		for g in range(1, groups[m].size()):
			var more: Array = groups[m][g]
			var base: int = all[Mesh.ARRAY_VERTEX].size()
			for a in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
				if all[a] != null and more[a] != null:
					all[a].append_array(more[a])
			var index: PackedInt32Array = more[Mesh.ARRAY_INDEX]
			for k in index.size():
				index[k] += base
			all[Mesh.ARRAY_INDEX].append_array(index)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
		out.surface_set_material(out.get_surface_count() - 1, m)
	return out
