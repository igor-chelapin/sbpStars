extends "res://src/actor.gd"
## Прячется от обычного света. В красном его видно, и красный его сжигает.

var world
var main
var state := "roam"
var t := 0.0
var burn := 0.0
var goal := Vector3.ZERO
var home := Vector3.ZERO
var _next := Vector3.ZERO
var _think := 0.0
var _sound := 1.0
var _eyes: Array = []


func init(world_, main_, pos: Vector3) -> void:
	world = world_
	main = main_
	position = pos
	home = pos
	setup("hunter", {"cloth": Color(0.25, 0.02, 0.02), "skin": Color(0.8, 0.15, 0.12), "hair": Color(0.1, 0.0, 0.0), "red_eyes": true, "glow": 0.3})
	wear_mask()
	_pick()


func _pick() -> void:
	for i in 20:
		var p = world.at(randi() % world.MAP[0].length(), randi() % world.MAP.size())
		if p.distance_to(home) < 20.0 and not world.blocked(p.x, p.z, 0.5):
			goal = p
			return


func _process(delta: float) -> void:
	if main == null or main.player == null:
		return
	var p = main.player
	var red = p.filter == 2 and p.torch.visible
	visible = red or state == "strike"
	if not main.playing() or state == "dead":
		return
	t += delta
	var to_p = p.position - position
	to_p.y = 0
	var d = to_p.length()
	var lit = p.torch.visible and d < 15.0 and p.dir().dot(-to_p / maxf(d, 0.01)) > 0.86 and world.sees(p.position, position)
	if lit and red:
		burn += delta
		Hap.buzz(10, 0.3)
		if randf() < delta * 14.0:
			world.burst(position + Vector3(0, 1.2, 0), Color(1.0, 0.3, 0.1), 6, 2.0, 3.0, 1.5, 0.05)
		if burn > 1.7:
			state = "dead"
			Snd.sfx3d("m_roar", world, position, 8.0, 40.0, 1.3)
			world.burst(position + Vector3(0, 1.0, 0), Color(1.0, 0.25, 0.08), 50, 3.0, 3.0, 1.0, 0.06)
			visible = false
			world.ghouls.erase(self)
			queue_free()
			return
	else:
		burn = maxf(0.0, burn - delta * 0.5)
	match state:
		"roam":
			_go(goal, 1.3, delta, "Zombie_Walk_Fwd")
			if Vector2(goal.x - position.x, goal.z - position.z).length() < 0.8 or t > 14.0:
				t = 0.0
				_pick()
			# белый свет приманивает
			if d < (13.0 if p.filter == 0 and p.torch.visible else 5.0) and world.sees(position, p.position):
				state = "stalk"
				t = 0.0
				Snd.sfx3d("m_hiss", world, position + Vector3.UP, 8.0, 30.0, 0.8)
		"stalk":
			_go(p.position, 1.2 if lit and red else 3.3, delta, "Jog_Fwd")
			if d < 1.25:
				state = "strike"
				t = 0.0
				play("Melee_Hook", 0.05, 1.4, true)
				p.damage(26.0, position)
				Snd.sfx("m_scream", 4.0, 1.2)
			elif t > 12.0 and not world.sees(position, p.position):
				state = "roam"
		"strike":
			if t > 0.9:
				state = "roam"
				goal = home
				t = 0.0
				position = world.slide(position, -to_p.normalized() * 1.5, 0.3)
	_sound -= delta
	if _sound <= 0.0:
		_sound = randf_range(1.0, 2.6)
		Snd.sfx3d("step_tile" if state == "roam" else "m_breath", world, position + Vector3.UP * 0.5, 4.0, 18.0, 0.7)


func _go(to_: Vector3, speed: float, delta: float, anim_: String) -> void:
	play(anim_, 0.25)
	_think -= delta
	if _think <= 0.0:
		_think = 0.25
		_next = world.next_step(position, to_)
	var to = _next - position
	to.y = 0
	if to.length() < 0.15:
		_think = 0.0
		return
	face(position + to, delta * 7.0)
	position = world.slide(position, to.normalized() * speed * delta, 0.3)


func take_hit(_a, _f, _p := 1.0) -> void:
	pass


func awareness() -> float:
	if state == "dead":
		return 0.0
	var d = position.distance_to(main.player.position)
	return clampf((1.0 if state == "stalk" else 0.5) * (1.1 - d / 12.0), 0.0, 1.0)
