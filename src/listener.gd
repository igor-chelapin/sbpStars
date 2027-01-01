extends "res://src/actor.gd"
## «Слушающий»: слепой, но слышит каждый шаг.

var world
var main
var state := "wander"
var t := 0.0
var goal := Vector3.ZERO
var anger := 0.0
var awake := true
var mad := false               # финал: гонится без остановки
var _next := Vector3.ZERO
var _think := 0.0
var _growl := 2.0
var _step := 0.0


func init(world_, main_, pos: Vector3) -> void:
	world = world_
	main = main_
	position = pos
	setup("hunter", {"cloth": Color(0.5, 0.48, 0.45), "skin": Color(0.55, 0.5, 0.5), "hair": Color(0.42, 0.4, 0.42), "sclera": Color(0.55, 0.5, 0.5), "glow": 0.14})
	model.scale = Vector3(1.05, 1.22, 1.05)
	for m in eye_mats:
		m.albedo_color = Color(0.55, 0.5, 0.5)
		m.albedo_texture = null
		m.emission_texture = null
		m.emission_energy_multiplier = 0.0
	wear_mask()
	play("Zombie_Walk_Fwd", 0.0)
	_pick()


func _pick() -> void:
	for i in 20:
		var p = world.at(randi() % world.MAP[0].length(), randi() % world.MAP.size())
		if not world.blocked(p.x, p.z, 0.5) and p.distance_to(position) > 9.0:
			goal = p
			return


## Услышал звук: volume 0..1.
func hear(p: Vector3, volume: float) -> void:
	if not awake or volume < 0.05:
		return
	var d = Vector2(p.x - position.x, p.z - position.z).length()
	if d > volume * 21.0:
		return
	goal = p
	anger = clampf(anger + volume * 0.5, 0.0, 1.0)
	if state == "wander" or state == "sniff":
		Snd.sfx3d("m_growl", world, position + Vector3.UP * 1.7, 10.0, 45.0, 0.7)
		Hap.steps_far()
		t = 0.0
	state = "hunt" if anger > 0.55 or d < 5.0 else "check"


func _process(delta: float) -> void:
	if main == null or not main.playing() or not awake:
		return
	t += delta
	var p = main.player
	var d = Vector2(p.position.x - position.x, p.position.z - position.z).length()
	anger = maxf(0.0, anger - delta * 0.08)
	hear(p.position, p.loud * p.loud + (0.12 if d < 2.2 else 0.0))
	if mad:
		state = "hunt"
		goal = p.position
	match state:
		"wander":
			_go(goal, 1.15, delta, "Zombie_Walk_Fwd", 1.0)
			if _near():
				state = "sniff"
				t = 0.0
				play("Zombie_Idle", 0.3)
		"sniff":
			if t > 2.4:
				state = "wander"
				_pick()
		"check":
			_go(goal, 2.5, delta, "Zombie_Walk_Fwd", 1.9)
			if _near():
				state = "sniff"
				t = -1.0
				play("Zombie_Idle", 0.3)
				Snd.sfx3d("m_sniff", world, position + Vector3.UP * 1.7, 12.0, 30.0, 0.7)
		"hunt":
			_go(goal, 5.0 if mad else 4.7, delta, "Sprint", 0.95)
			if d < 1.25:
				state = "strike"
				t = 0.0
				play("Melee_Hook", 0.05, 1.4, true)
				p.damage(38.0, position)
				Snd.sfx("m_roar", 8.0, 0.8)
				main.hud.fx.glitch = 0.8
			elif _near():
				state = "sniff"
				t = 0.0
				play("Zombie_Idle", 0.2)
		"strike":
			if t > 1.6:
				anger = 0.0
				state = "wander"
				_pick()
	_growl -= delta
	if _growl <= 0.0:
		_growl = randf_range(3.0, 7.0)
		Snd.sfx3d("m_breath" if state != "hunt" else "m_growl", world, position + Vector3.UP * 1.7, 9.0, 32.0, 0.6)
	_step -= delta * (2.2 if state == "hunt" else 1.0)
	if _step <= 0.0:
		_step = 0.75
		if d < 16.0:
			Snd.sfx3d("slam", world, position, -4.0, 28.0, 0.55)
			Hap.buzz(22, clampf(1.0 - d / 16.0, 0.1, 0.8))


func _near() -> bool:
	return Vector2(goal.x - position.x, goal.z - position.z).length() < 0.8


func _go(to_: Vector3, speed: float, delta: float, anim_: String, rate: float) -> void:
	play(anim_, 0.25, rate)
	_think -= delta
	if _think <= 0.0:
		_think = 0.25
		_next = world.next_step(position, to_)
	var to = _next - position
	to.y = 0
	if to.length() < 0.2:
		_think = 0.0
		if Vector2(to_.x - position.x, to_.z - position.z).length() > 1.0 and to.length() < 0.05:
			goal = position
		return
	face(position + to, delta * 7.0)
	var was = position
	position = world.slide(position, to.normalized() * speed * delta, 0.35)
	if was.distance_to(position) < speed * delta * 0.15:
		_think = 0.0
		t += delta * 2.0
		if t > 6.0:
			goal = position


func awareness() -> float:
	var d = position.distance_to(main.player.position)
	return clampf((1.0 if state == "hunt" else 0.55) * (1.15 - d / 18.0), 0.0, 1.0)
