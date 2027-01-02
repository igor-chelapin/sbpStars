extends "res://src/actor.gd"
## Лера: погоня в подъезде и бой на крыше.

const Tentacles = preload("res://src/tentacles.gd")

var world
var main
var hp := 3200.0
var max_hp := 3200.0
var state := "wait"
var phase := 1
var t := 0.0
var knock := Vector3.ZERO
var arms: Node3D
var chase := false
var on_defeat := Callable()
var _cool := 1.2
var _target := Vector3.ZERO
var _tele: Array = []
var _think := 0.0
var _next := Vector3.ZERO
var _count := 0
var _hiss := 3.0
var _hit_done := false
var _light: OmniLight3D
var _stagger_pool := 0.0


func init(world_, main_, pos: Vector3, chase_ := false) -> void:
	world = world_
	main = main_
	position = pos
	chase = chase_
	setup("lera", {"red_eyes": true, "skin": Color(0.9, 0.86, 0.9), "glow": 0.1})
	mood("HA_Fung1", 1.0)
	mood("ALL_Angry", 0.45)
	arms = Tentacles.new()
	arms.position = Vector3(0, 1.12, 0.1)
	add_child(arms)
	arms.setup(6, 1.15, 0.095)
	arms.attach(self, skeleton, "J_Bip_C_UpperChest")
	arms.grow = 0.05
	arms.grow_speed = 0.8
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.1, 0.12)
	_light.light_energy = 1.4
	_light.omni_range = 4.5
	_light.position = Vector3(0, 1.7, -0.5)
	add_child(_light)
	play("Idle", 0.0)


func start() -> void:
	_to("chase" if chase else "walk")


func _to(s: String) -> void:
	state = s
	t = 0.0
	_hit_done = false


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func take_hit(amount: float, _from: Vector3, push := 1.0) -> void:
	if state == "dead" or state == "wait" or chase:
		return
	var open = state == "recover" or state == "stagger"
	var dmg = amount if open else amount * 0.5
	# один удар не перескакивает через фазу
	var floor_hp = max_hp * 0.6 if phase == 1 else (max_hp * 0.25 if phase == 2 else 0.0)
	hp = maxf(hp - dmg, floor_hp - 1.0 if phase < 3 else 0.0)
	_stagger_pool += dmg
	var at = global_position + Vector3(0, 1.2, 0)
	world.burst(at, Color(0.4, 0.0, 0.02), 22, 3.5, 0.5)
	Snd.sfx3d("flesh", world, at, 8.0)
	if hp <= 0.0:
		_die()
		return
	if state == "recover" and _stagger_pool > 130.0:
		_stagger_pool = 0.0
		play("Hit_Knockback", 0.1, 1.2, true)
		Snd.sfx3d("m_scream", world, at, 8.0, 50.0, 1.25)
		knock = -forward() * push * 1.5
		_clear_tele()
		_to("stagger")
	var want = 1
	if hp < max_hp * 0.25:
		want = 3
	elif hp < max_hp * 0.6:
		want = 2
	if want > phase:
		phase = want
		_clear_tele()
		_to("roar")
		play("Spell_Simple_Shoot", 0.2, 0.7, true)
		Snd.sfx("m_roar", 6.0, 0.7)
		main.player.shake(0.8)
		main.hud.fx.glitch = 0.7
		arms.thickness = 0.095 + phase * 0.012
		if phase == 2:
			main.line("l_stop", "Хватит притворяться человеком!")
			main.boss_phase(2)
		else:
			main.line("l_same", "Я такая, потому что ты меня такой сделал!")
			main.boss_phase(3)


func _die() -> void:
	hp = 0.0
	_clear_tele()
	_to("dead")
	play("Hit_Knockback", 0.15, 0.6, true)
	Snd.sfx("m_scream", 6.0, 0.9)
	main.player.shake(0.9)
	main.hit_stop(0.4)
	if on_defeat.is_valid():
		on_defeat.call()


func _telegraph(pos: Vector3, radius: float, ring := false) -> void:
	var mi = MeshInstance3D.new()
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.05, 0.08, 0.25)
	if ring:
		var tm = TorusMesh.new()
		tm.inner_radius = radius - 0.14
		tm.outer_radius = radius
		mi.mesh = tm
		mi.scale.y = 0.1
		mat.albedo_color.a = 0.85
	else:
		var c = CylinderMesh.new()
		c.top_radius = radius
		c.bottom_radius = radius
		c.height = 0.02
		mi.mesh = c
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)
	mi.position = Vector3(pos.x, 0.05, pos.z)
	_tele.append(mi)


func _clear_tele() -> void:
	for m in _tele:
		if is_instance_valid(m):
			m.queue_free()
	_tele.clear()


func _choose() -> void:
	var p = main.player
	var d = _flat_dist(position, p.position)
	_count += 1
	var roll = randf()
	if d < 3.2 and (roll < 0.55 or _count % 3 == 0):
		_to("sweep")
		play("Spell_Simple_Idle", 0.2)
		_telegraph(position, 3.7, true)
		_telegraph(position, 3.7)
		Snd.sfx3d("m_hiss", world, global_position + Vector3.UP * 1.5, 10.0)
	elif d > 5.5 and roll < 0.6:
		_to("lunge_ready")
		_target = p.position
		play("Crouch_Idle", 0.15)
		var dir = (_target - position).normalized()
		for i in range(1, int(d) + 2):
			_telegraph(position + dir * float(i), 0.32)
		Snd.sfx3d("m_breath", world, global_position + Vector3.UP * 1.5, 10.0)
	else:
		_to("slam")
		_target = p.position
		_count = _count if phase == 1 else _count
		play("Spell_Simple_Shoot", 0.15, 0.9, true)
		_telegraph(_target, 1.6)
		_telegraph(_target, 1.6, true)
		Snd.sfx3d("creak", world, _target, 6.0, 30.0, 0.6)


func _impact(at: Vector3, radius: float, dmg: float) -> void:
	world.burst(Vector3(at.x, 0.15, at.z), Color(0.25, 0.25, 0.3), 30, 5.0, 0.0, -11.0, 0.07)
	Snd.sfx3d("slam", world, at, 8.0, 45.0)
	var p = main.player
	var d = _flat_dist(at, p.position)
	main.player.shake(clampf(0.6 - d * 0.06, 0.1, 0.6))
	if d < radius:
		p.damage(dmg, position)


func _process(delta: float) -> void:
	if main == null or not main.playing():
		return
	var p = main.player
	t += delta
	_cool -= delta
	var d = _flat_dist(position, p.position)
	if knock.length() > 0.05:
		position = world.slide(position, knock * delta, 0.35)
		knock = knock.lerp(Vector3.ZERO, minf(1.0, delta * 6.0))
	_hiss -= delta
	if _hiss <= 0.0 and state != "wait" and state != "dead":
		_hiss = randf_range(3.0, 6.0)
		Snd.sfx3d("m_breath" if randf() < 0.5 else "m_growl", world, global_position + Vector3.UP * 1.5, 6.0, 35.0, 1.35)
	# открыта для удара: светится жёлтым
	var open = state == "recover" or state == "stagger"
	_light.light_color = Color(1.0, 0.75, 0.3) if open else Color(1.0, 0.1, 0.12)
	_light.light_energy = 3.5 if open else 1.4
	for m in _tele:
		if is_instance_valid(m):
			m.material_override.albedo_color.a = (0.65 if m.mesh is TorusMesh else 0.16) + 0.25 * absf(sin(t * 12.0))
	var haste = 1.0 + (phase - 1) * 0.18
	match state:
		"chase":
			var sp = 4.35
			if d > 13.0:
				sp = 7.0
			elif d > 7.0:
				sp = 5.3
			_walk_to(p.position, sp, delta, "Sprint")
			if d < 1.35:
				p.damage(34.0, position)
				main.hud.fx.glitch = 0.8
				Snd.sfx("m_scream", 6.0, 1.2)
				_to("stunned")
				play("Idle_Talking", 0.2)
		"stunned":
			face(p.position, delta * 6.0)
			if t > 1.7:
				_to("chase")
		"walk":
			_walk_to(p.position, 2.1 * haste, delta, "Walk_Formal" if phase == 1 else "Jog_Fwd")
			if _cool <= 0.0 and d < 12.0:
				_choose()
		"slam":
			face(_target, delta * 7.0)
			var lead = 0.9 / haste
			if t > lead - 0.28 and not _hit_done:
				_hit_done = true
				for i in 3:
					arms.strike(i * 2 + (_count % 2), _target + Vector3(randf_range(-0.5, 0.5), 0.05, randf_range(-0.5, 0.5)), 0.65)
				Snd.sfx3d("whoosh", world, _target, 8.0)
			if t > lead:
				_clear_tele()
				_impact(_target, 1.7, 22.0)
				if phase >= 2 and _count % 2 == 0:
					_count += 1
					_to("slam")
					_target = p.position
					_telegraph(_target, 1.6)
					_telegraph(_target, 1.6, true)
				else:
					_to("recover")
		"sweep":
			if t > 0.85 / haste and not _hit_done:
				_hit_done = true
				_clear_tele()
				for i in arms.arms.size():
					var a = TAU * i / arms.arms.size()
					arms.strike(i, position + Vector3(cos(a) * 3.6, 0.6, sin(a) * 3.6), 0.6)
				play("Roll", 0.1, 1.2, true)
				Snd.sfx3d("whoosh", world, global_position, 10.0, 40.0, 0.7)
				_impact(position, 3.7, 25.0)
			if t > 1.6 / haste:
				_to("recover")
		"lunge_ready":
			face(_target, delta * 10.0)
			if t > 0.7 / haste:
				_clear_tele()
				_to("lunge")
				play("Sprint", 0.05, 2.0)
				Snd.sfx3d("m_scream", world, global_position + Vector3.UP * 1.5, 8.0)
		"lunge":
			var to = _target - position
			to.y = 0
			var before = position
			if to.length() > 0.4:
				position = world.slide(position, to.normalized() * 14.0 * delta, 0.35)
			if d < 1.4 and not _hit_done:
				_hit_done = true
				p.damage(24.0, position)
			if to.length() <= 0.4 or before.distance_to(position) < 0.02 or t > 0.9:
				_to("recover")
		"recover":
			if t < 0.05:
				play("Idle_Talking", 0.3, 0.6)
			if t > (1.9 - phase * 0.15):
				_cool = randf_range(0.3, 1.0) / haste
				_stagger_pool = 0.0
				_to("walk")
		"stagger":
			if t > 1.3:
				_cool = 0.2
				_to("walk")
		"roar":
			face(p.position, delta * 5.0)
			if t > 1.6:
				_cool = 0.3
				_to("walk")
	if arms:
		arms.visible = visible


func _walk_to(goal: Vector3, speed: float, delta: float, anim_name: String) -> void:
	_think -= delta
	if _think <= 0.0:
		_think = 0.15
		_next = world.next_step(position, goal)
	var to = _next - position
	to.y = 0
	var d = _flat_dist(position, goal)
	if to.length() > 0.25 and (chase or d > 2.4):
		face(position + to, delta * 8.0)
		var run = speed > 4.0
		play("Sprint" if run else anim_name, 0.25, 1.0 if not run else speed / 5.5)
		var before = position
		position = world.slide(position, to.normalized() * speed * delta, 0.33)
		if before.distance_to(position) < speed * delta * 0.25:
			_think = 0.0
			position = world.slide(position, Vector3(-to.z, 0, to.x).normalized() * speed * delta, 0.33)
	else:
		_think = 0.0
		face(goal, delta * 6.0)
		play("Idle", 0.3)
