extends "res://src/actor.gd"
## Гуль-охотник: патруль → заметил → погоня → замах → бросок → отход.

var world
var main
var hp := 100.0
var state := "patrol"
var t := 0.0
var points: Array = []
var idx := 0
var enraged := false
var knock := Vector3.ZERO
var _think := 0.0
var _next := Vector3.ZERO
var _growl := 2.0
var _lost := 0.0
var _hit_done := false
var _poise := 0
var _light: OmniLight3D


func init(world_, main_, points_: Array) -> void:
	world = world_
	main = main_
	points = points_
	position = points[0]
	var dark = randf_range(0.1, 0.22)
	setup("hunter", {
		"cloth": Color(dark, dark * 0.75, dark * 0.75),
		"skin": Color(0.62, 0.55, 0.62),
		"hair": Color(0.1, 0.08, 0.09),
		"sclera": Color(0.06, 0.0, 0.0),
		"red_eyes": true,
	})
	wear_mask()
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.05, 0.02)
	_light.light_energy = 0.5
	_light.omni_range = 2.2
	_light.position = Vector3(0, 1.6, -0.35)
	add_child(_light)
	rotation.y = randf() * TAU


func enrage() -> void:
	if state == "dead":
		return
	enraged = true
	if state == "patrol":
		_set_state("chase")


func _set_state(s: String) -> void:
	state = s
	t = 0.0
	_hit_done = false
	match s:
		"alert":
			play("Zombie_Idle", 0.15)
			Snd.sfx3d("m_scream", world, global_position + Vector3.UP * 1.6, 6.0, 40.0, randf_range(0.8, 1.0))
		"chase":
			play("Jog_Fwd", 0.2, 1.05)
		"patrol":
			play("Zombie_Walk_Fwd", 0.3)
		"windup":
			play("Zombie_Scratch", 0.12, 1.6, true)
			Snd.sfx3d("m_hiss", world, global_position + Vector3.UP * 1.6, 8.0)
			_light.light_energy = 2.5
		"lunge":
			play("Melee_Hook", 0.08, 1.5, true)
			Snd.sfx3d("whoosh", world, global_position + Vector3.UP, 6.0)
		"recover":
			play("Zombie_Idle", 0.25)
			_light.light_energy = 0.5
		"stagger":
			play("Hit_Head" if randf() < 0.5 else "Hit_Chest", 0.05, 1.2, true)
			_light.light_energy = 0.5
		"dead":
			play("Death01", 0.1, 1.15, true)
			_light.light_energy = 0.0
			Snd.sfx3d("m_roar", world, global_position + Vector3.UP, 4.0, 35.0, 1.2)


func _detects(p, d: float) -> bool:
	if d < 3.0:
		return true
	if p.sprinting and d < 11.0:
		return true
	var reach = 15.0 if p.flash_on else 8.0
	if d > reach:
		return false
	var to = (p.position - position).normalized()
	return forward().dot(to) > 0.25 and world.sees(position, p.position)


func take_hit(amount: float, from: Vector3, push := 2.5) -> void:
	if state == "dead":
		return
	hp -= amount
	var away = position - from
	away.y = 0
	knock = away.normalized() * push * 2.0
	var hp_pos = global_position + Vector3(0, 1.2, 0)
	world.burst(hp_pos, Color(0.35, 0.0, 0.01), 26, 3.5, 0.3)
	Snd.sfx3d("flesh", world, hp_pos, 8.0)
	if hp <= 0.0:
		_set_state("dead")
		return
	# после двух ударов подряд охотник терпит и бьёт в ответ: надо уходить рывком
	_poise += 1
	if _poise >= 3 or state == "lunge":
		if state != "windup" and state != "lunge":
			_poise = 0
			_set_state("windup")
	else:
		_set_state("stagger")


func _process(delta: float) -> void:
	if main == null or not main.playing():
		return
	t += delta
	if knock.length() > 0.05:
		position = world.slide(position, knock * delta, 0.3)
		knock = knock.lerp(Vector3.ZERO, minf(1.0, delta * 7.0))
	var p = main.player
	var d = Vector2(p.position.x - position.x, p.position.z - position.z).length()
	match state:
		"patrol":
			var goal: Vector3 = points[idx]
			if position.distance_to(goal) < 0.6:
				idx = (idx + 1) % points.size()
			_move(goal, 0.95, delta)
			if _detects(p, d):
				_set_state("alert")
		"alert":
			face(p.position, delta * 8.0)
			if t > 0.75:
				_set_state("chase")
		"chase":
			var sp = 3.75 if enraged else 3.35
			if d < 5.0:
				sp *= 0.95
			_move(p.position, sp, delta)
			if not enraged:
				if world.sees(position, p.position) and d < 18.0:
					_lost = 0.0
				else:
					_lost += delta
					if _lost > 5.0:
						_set_state("patrol")
			if d < 2.2 and world.sees(position, p.position):
				_set_state("windup")
		"windup":
			face(p.position, delta * 10.0)
			if t > 0.55:
				_set_state("lunge")
		"lunge":
			if t < 0.26:
				if d > 0.8:
					position = world.slide(position, forward() * 6.0 * delta, 0.3)
			if t > 0.14 and not _hit_done:
				_hit_done = true
				var to = (p.position - position)
				to.y = 0
				if d < 1.75 and forward().dot(to.normalized()) > 0.3:
					p.damage(17.0, position)
			if t > 0.55:
				_set_state("recover")
		"recover":
			if t > 0.85:
				_poise = 0
				_set_state("chase")
		"stagger":
			if t > 0.6:
				_set_state("chase")
		"dead":
			if t > 3.2:
				world.burst(global_position + Vector3(0, 0.2, 0), Color(0.05, 0.02, 0.02), 40, 1.5, 0.0, 0.6, 0.07)
				world.burst(global_position + Vector3(0, 0.2, 0), Color(1.0, 0.15, 0.05), 20, 1.0, 3.0, 0.8, 0.025)
				world.ghouls.erase(self)
				queue_free()
			return
	# не слипаться друг с другом
	for g in world.ghouls:
		if g != self and is_instance_valid(g) and g.state != "dead":
			var off = position - g.position
			if off.length() < 0.8 and off.length() > 0.01:
				position = world.slide(position, off.normalized() * delta * 1.5, 0.3)
	_growl -= delta
	if _growl <= 0.0:
		_growl = randf_range(2.5, 6.0)
		Snd.sfx3d("m_growl", world, global_position + Vector3.UP * 1.5, 2.0 if state == "chase" else -3.0, 25.0)


func _move(goal: Vector3, speed: float, delta: float) -> void:
	_think -= delta
	if _think <= 0.0:
		_think = 0.2
		_next = world.next_step(position, goal)
	var to = _next - position
	to.y = 0
	if to.length() < 0.25:
		_think = 0.0
		return
	face(position + to, delta * 9.0)
	var before = position
	position = world.slide(position, to.normalized() * speed * delta, 0.3)
	if before.distance_to(position) < speed * delta * 0.2:
		_think = 0.0
		position = world.slide(position, Vector3(-to.z, 0, to.x).normalized() * speed * delta, 0.3)


func awareness() -> float:
	if state == "dead":
		return 0.0
	var d = position.distance_to(main.player.position)
	if state == "patrol":
		return clampf(0.45 - d / 30.0, 0.0, 0.45)
	return clampf(1.1 - d / 16.0, 0.35, 1.0)
