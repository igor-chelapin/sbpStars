extends "res://src/world.gd"
## Глава 10: крыша. Гроза и бой с Лерой.

const Boss = preload("res://src/boss.gd")
const Ghoul = preload("res://src/ghoul.gd")
const S := 13.0

var main
var start_pos := Vector3(0, 0, 10.5)
var start_yaw := 0.0
var lightning: DirectionalLight3D
var _bolt_t := 4.0
var _flash_left := 0.0
var _rain: GPUParticles3D


func build() -> void:
	step_sound = "step_water"
	bounds = Rect2(-S, -S, S * 2, S * 2)
	add_environment(0.012, 2.3)
	env.ambient_light_color = Color(0.4, 0.36, 0.6)
	env.fog_light_color = Color(0.07, 0.045, 0.085)
	moon(1.5)
	lightning = DirectionalLight3D.new()
	lightning.light_color = Color(0.75, 0.82, 1.0)
	lightning.light_energy = 0.0
	lightning.rotation_degrees = Vector3(-35, 140, 0)
	add_child(lightning)
	_deck()
	_things()
	_city()
	commit()
	label3d("ОНА ГОЛОДНА", Vector3(-6.5, 0.75, -10.88), 0.0, 0.5, Color(0.7, 0.03, 0.03))
	for i in 3:
		fog_sheet(Vector3(0, 0.3 + i * 0.25, -6.0 + i * 6.0), Vector2(26, 14), 0.16)
	var probe = ReflectionProbe.new()
	probe.size = Vector3(40, 16, 40)
	probe.position = Vector3(0, 3, 0)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.8
	add_child(probe)
	_rain = make_rain(650)
	build_astar()


func _deck() -> void:
	var m = ShaderMaterial.new()
	m.shader = load("res://shaders/ground.gdshader")
	m.set_shader_parameter("albedo_tex", load("res://assets/tex/conc3_c.jpg"))
	m.set_shader_parameter("nr_tex", load("res://assets/tex/conc3_n.jpg"))
	m.set_shader_parameter("noise_tex", noise_texture(31, 0.02))
	m.set_shader_parameter("scale", 3.0)
	for ix in 2:
		for iz in 2:
			var x0 = -S + ix * S
			var z0 = -S + iz * S
			quad(Vector3(x0, 0, z0), Vector3(x0 + S, 0, z0), Vector3(x0 + S, 0, z0 + S), Vector3(x0, 0, z0 + S), m)
	var brick = pbr("brick2", Color(0.55, 0.48, 0.46))
	var cap = pbr("rust", Color(0.5, 0.45, 0.42), 0.6, 0.5)
	for d in [[Vector3(0, 0, -S), Vector3(S * 2, 1, 0.4)], [Vector3(0, 0, S), Vector3(S * 2, 1, 0.4)], [Vector3(-S, 0, 0), Vector3(0.4, 1, S * 2)], [Vector3(S, 0, 0), Vector3(0.4, 1, S * 2)]]:
		var p: Vector3 = d[0]
		var sz: Vector3 = d[1]
		box(p + Vector3(0, 0.5, 0), Vector3(sz.x, 1.0, sz.z), brick, false, 2.0)
		box(p + Vector3(0, 1.04, 0), Vector3(sz.x + 0.08, 0.09, sz.z + 0.12), cap)
		add_wall(p.x - sz.x * 0.5, p.z - sz.z * 0.5, p.x + sz.x * 0.5, p.z + sz.z * 0.5, false)
		# стены дома вниз
		box(p + Vector3(0, -9.0, 0), Vector3(sz.x, 18.0, sz.z), pbr("bunker", Color(0.3, 0.3, 0.34)), false, 3.4)


func _things() -> void:
	var brick = pbr("brick", Color(0.6, 0.5, 0.5))
	var metal = pbr("iron", Color(0.35, 0.36, 0.4), 0.6, 0.6)
	var corr = pbr("corr", Color(0.4, 0.42, 0.45), 0.7, 0.4)
	var rust = pbr("rust", Color(0.65, 0.55, 0.5), 0.8, 0.4)
	# будка выхода, откуда пришли
	box(Vector3(0, 1.35, 12.4), Vector3(3.2, 2.7, 1.0), brick, true, 2.0)
	box(Vector3(0, 1.1, 11.86), Vector3(1.2, 2.2, 0.06), pbr("plates", Color(0.45, 0.28, 0.24), 0.6, 0.5))
	box(Vector3(0, 2.45, 11.82), Vector3(0.3, 0.1, 0.12), glow_mat(Color(1.0, 0.75, 0.45), 4.0))
	# вентиляционные шахты
	for p in [Vector3(-7.5, 0, 5.0), Vector3(7.0, 0, 6.5), Vector3(-8.0, 0, -4.5), Vector3(8.2, 0, -3.0)]:
		box(p + Vector3(0, 0.75, 0), Vector3(1.6, 1.5, 1.2), brick, true, 1.5)
		box(p + Vector3(0, 1.58, 0), Vector3(1.85, 0.14, 1.45), metal)
		rod(p + Vector3(0.4, 1.6, 0), p + Vector3(0.4, 2.3, 0), 0.18, 0.18, corr, 9)
	# антенны
	for p in [Vector3(-10, 0, -10), Vector3(10, 0, -9), Vector3(10.5, 0, 9), Vector3(-10.5, 0, 10), Vector3(3.5, 0, -11.5)]:
		rod(p, p + Vector3(0, 4.2, 0), 0.04, 0.025, metal, 6)
		for i in 5:
			var y = 2.4 + i * 0.38
			rod(p + Vector3(-0.5 + i * 0.06, y, 0), p + Vector3(0.5 - i * 0.06, y, 0), 0.012, 0.012, metal, 4)
		add_wall(p.x - 0.1, p.z - 0.1, p.x + 0.1, p.z + 0.1, false)
	# бак с водой
	var t = Vector3(-9.0, 0, -9.0)
	for sx in [-0.9, 0.9]:
		for sz_ in [-0.9, 0.9]:
			rod(t + Vector3(sx, 0, sz_), t + Vector3(sx, 1.6, sz_), 0.08, 0.08, metal, 6)
	rod(t + Vector3(0, 1.6, 0), t + Vector3(0, 3.8, 0), 1.35, 1.35, rust, 16)
	rod(t + Vector3(0, 3.8, 0), t + Vector3(0, 4.4, 0), 1.4, 0.05, corr, 16)
	add_wall(t.x - 1.1, t.z - 1.1, t.x + 1.1, t.z + 1.1, false)
	# спутниковая тарелка
	var d = Vector3(9.5, 0, 1.5)
	rod(d, d + Vector3(0, 1.0, 0), 0.06, 0.06, metal)
	rod(d + Vector3(0, 1.0, 0), d + Vector3(-0.35, 1.35, 0), 0.6, 0.55, color_mat(Color(0.55, 0.57, 0.6), 0.4, 0.5), 14)
	add_wall(d.x - 0.3, d.z - 0.3, d.x + 0.3, d.z + 0.3, false)
	# провода
	var wire = color_mat(Color(0.02, 0.02, 0.02), 0.6)
	for pair in [[Vector3(-10, 4.0, -10), Vector3(3.5, 4.0, -11.5)], [Vector3(10, 4.0, -9), Vector3(10.5, 4.0, 9)], [Vector3(-10.5, 4.0, 10), Vector3(-10, 4.0, -10)]]:
		var prev: Vector3 = pair[0]
		for i in range(1, 11):
			var k = i / 10.0
			var next: Vector3 = (pair[0] as Vector3).lerp(pair[1], k) + Vector3(0, -sin(k * PI) * 0.5, 0)
			rod(prev, next, 0.012, 0.012, wire, 3)
			prev = next
	omni(Vector3(0, 2.3, 11.2), Color(1.0, 0.7, 0.45), 2.0, 9.0, true, true)
	omni(Vector3(-9, 2.5, -2), Color(0.5, 0.2, 0.9), 1.8, 12.0)
	omni(Vector3(9, 2.5, -8), Color(1.0, 0.15, 0.2), 1.6, 11.0)


func _city() -> void:
	var dark = color_mat(Color(0.012, 0.014, 0.024), 0.9)
	var lit = [glow_mat(Color(1.0, 0.7, 0.35), 1.3), glow_mat(Color(0.5, 0.65, 1.0), 1.0), glow_mat(Color(1.0, 0.45, 0.2), 1.2)]
	var r = RandomNumberGenerator.new()
	r.seed = 12
	for i in 46:
		var a = TAU * i / 46.0 + r.randf() * 0.1
		var dist = r.randf_range(34.0, 62.0)
		var c = Vector3(cos(a) * dist, 0, sin(a) * dist)
		var w = r.randf_range(6.0, 12.0)
		var top = r.randf_range(-6.0, 5.0)
		var face = -c.normalized()
		var side = Vector3(-face.z, 0, face.x)
		var ang = atan2(face.x, face.z)
		box(Vector3(c.x, top - 12.0, c.z), Vector3(w, 24.0, 4.0), dark, false, 4.0, ang)
		for k in 16:
			var u = r.randf_range(-w * 0.45, w * 0.45)
			var v = top - r.randf_range(0.6, 12.0)
			var p = c + face * 2.05 + side * u + Vector3(0, v, 0)
			var e = side * 0.28
			var up = Vector3(0, 0.4, 0)
			var m = lit[r.randi() % 3]
			quad(p - e + up, p + e + up, p + e - up, p - e - up, m)
			quad(p + e + up, p - e + up, p - e - up, p + e - up, m)
	# телебашня
	var tw = Vector3(20, -6, -52)
	var red = color_mat(Color(0.05, 0.02, 0.02), 0.8)
	for sx in [-2.0, 2.0]:
		rod(tw + Vector3(sx, 0, 0), tw + Vector3(sx * 0.15, 26, 0), 0.2, 0.1, red, 4)
	for i in 9:
		var y = i * 2.8
		var wdt = lerpf(2.0, 0.4, y / 26.0)
		rod(tw + Vector3(-wdt, y, 0), tw + Vector3(wdt, y + 2.6, 0), 0.07, 0.07, red, 3)
		rod(tw + Vector3(wdt, y, 0), tw + Vector3(-wdt, y + 2.6, 0), 0.07, 0.07, red, 3)
	box(tw + Vector3(0, 26.4, 0), Vector3(0.6, 0.6, 0.6), glow_mat(Color(1.0, 0.05, 0.02), 6.0))


func begin(skip_intro: bool) -> void:
	main.combat = true
	main.can_dodge = true
	main.bars = true
	main.player.hunger = 50.0
	Snd.music("fight", 1.5)
	Snd.rain(true, -7.0)
	var boss = Boss.new()
	add_child(boss)
	boss.init(self, main, Vector3(0, 0, -8.5), false)
	boss.face(start_pos)
	boss.on_defeat = func(): main.boss_defeated()
	main.boss = boss
	# каждая смерть в этом бою делает её слабее: 15%, но не больше половины
	if not skip_intro:
		main.roof_deaths = 0
	boss.max_hp *= maxf(0.5, 1.0 - 0.15 * main.roof_deaths)
	boss.hp = boss.max_hp
	objective = null
	if skip_intro:
		main.hud.fade_to(0.0, 0.8)
		_fight()
		return
	var g = main.gen
	main.state = "cutscene"
	main.hud.set_mode("cutscene")
	main.player.cam_free = true
	var cam = main.player.cam
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, 1.4, -8.5) - Vector3(2.5, 2.2, 7.0)), Vector3(2.5, 2.2, 7.0))
	boss.rotation.y = 0.0
	boss.arms.grow = 0.0
	boss.arms.grow_speed = 0.0
	main.hud.fade_to(0.0, 1.5)
	await main.cam_move(Vector3(0.55, 1.45, -6.7), Vector3(0, 1.3, -8.5), 3.6)
	if g != main.gen: return
	boss.face(Vector3(0.55, 0, -6.7))
	boss.play("Idle_FoldArms", 0.5)
	_strike()
	await main.wait(0.6)
	if g != main.gen: return
	main.line("l_truth", "Теперь ты помнишь, кто кого укусил?")
	await main.wait(3.6)
	if g != main.gen: return
	boss.arms.grow_speed = 1.4
	boss.play("Spell_Simple_Shoot", 0.3, 0.6, true)
	Snd.sfx("m_roar", 8.0, 0.7)
	Snd.sfx("bonecrack", 8.0, 0.7)
	main.player.shake(0.8)
	_strike()
	await main.cam_move(Vector3(0.4, 1.0, -6.0), Vector3(0, 1.6, -8.5), 0.5)
	if g != main.gen: return
	await main.wait(1.6)
	if g != main.gen: return
	await main.cam_move(Vector3(0, 1.62, 5.0), Vector3(0, 1.3, -8.5), 1.2)
	if g != main.gen: return
	main.resume_player(Vector3(0, 0, 5.0), Vector3(0, 0, -8.5))
	_fight()


func _fight() -> void:
	main.state = "play"
	main.hud.set_mode("play")
	main.goal("Останови её")
	main.hud.hint("Уходи из красных кругов РЫВКОМ. Светится жёлтым — открыта, бей! Голод даёт удар ×10.", 8.0)
	main.boss.arms.grow_speed = 1.4
	main.boss.start()


func summon(count: int) -> void:
	for i in count:
		var g = Ghoul.new()
		add_child(g)
		var p = Vector3(-9.0 + i * 18.0, 0, 3.0)
		g.init(self, main, [p, p])
		g.hp = 60.0
		ghouls.append(g)
		g.enrage()
		burst(p + Vector3(0, 0.5, 0), Color(0.3, 0.0, 0.02), 40, 4.0, 0.6)


func _strike() -> void:
	_flash_left = 0.35
	main.flash_light()
	Snd.sfx("metal_heavy", 8.0, 0.35)
	Snd.sfx("stone", 6.0, 0.4)


func update(delta: float) -> void:
	if _rain and main.player:
		_rain.global_position = main.get_camera_position() + Vector3(0, 6.5, 0)
	_bolt_t -= delta
	if _bolt_t <= 0.0:
		_bolt_t = randf_range(5.0, 11.0)
		_strike()
	_flash_left = maxf(0.0, _flash_left - delta)
	lightning.light_energy = 0.0
	if _flash_left > 0.0:
		lightning.light_energy = 3.2 if fmod(_flash_left * 14.0, 1.0) < 0.65 else 0.4
