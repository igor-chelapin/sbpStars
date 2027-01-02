extends Node3D
## Игрок: камера от первого лица, фонарик, рывок, удары, щупальца, голод.

const Tentacles = preload("res://src/tentacles.gd")
const EYE := 1.62

var main
var world
var cam: Camera3D
var torch: SpotLight3D
var fill: OmniLight3D
var yaw := 0.0
var pitch := 0.0
var move := Vector2.ZERO
var want_sprint := false
var beast := false              # голод взял верх: удар ×10, здоровье тает
const BEAST_AT := 70.0
const BEAST_MULT := 10.0
const HUMAN_TIME := 3.2         # сколько держать «Я ЧЕЛОВЕК»
var human_p := 0.0             # насколько уже взял себя в руки: 0..1
var grip := false              # палец на кнопке и не соскользнул
var _beat := 0.0
var sprinting := false
var holding := false
var flash_on := true
var cam_free := false
var walk_speed := 2.9
var sprint_speed := 5.3
var god := false

var health := 100.0
var stamina := 100.0
var hunger := 0.0
var humanity := 100.0

var filter := 0                # 0 белый, 1 синий, 2 красный свет
var stones := 0
var torch_dead := false
var torch_charge := 0.0
var loud := 0.0                # насколько громко идём: 0..1
var _acc := Vector3.ZERO
var trauma := 0.0
var dodge_t := 0.0
var iframe := 0.0
var attack_cd := 0.0
var power_cd := 0.0
var combo := 0
var _combo_t := 0.0
var _dodge_dir := Vector3.ZERO
var _walked := 0.0
var _bob := 0.0
var _calm := 0.0
var _noise := FastNoiseLite.new()
var _t := 0.0
var _arms: Node3D
var _arm_time := 0.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.06
	cam.far = 120.0
	add_child(cam)
	cam.current = true
	torch = SpotLight3D.new()
	torch.position = Vector3(0.18, -0.2, 0.05)
	torch.light_color = Color(1.0, 0.94, 0.82)
	torch.light_energy = 3.6
	torch.spot_range = 22.0
	torch.spot_angle = 33.0
	torch.spot_attenuation = 0.35
	torch.spot_angle_attenuation = 0.8
	torch.shadow_enabled = true
	torch.shadow_blur = 1.5
	torch.light_projector = _cookie()
	cam.add_child(torch)
	fill = OmniLight3D.new()
	fill.light_color = Color(0.5, 0.55, 0.8)
	fill.light_energy = 0.5
	fill.omni_range = 6.0
	fill.light_specular = 0.0
	cam.add_child(fill)
	_arms = Tentacles.new()
	_arms.position = Vector3(0, -0.35, 0.25)
	_arms.visible = false
	cam.add_child(_arms)
	_arms.setup(4, 1.0, 0.06)
	# в режиме зверя кагунэ видно по краям экрана
	for a in _arms.arms:
		a.rest = Vector3(signf(a.rest.x) * 1.25, a.rest.y * 0.75, -1.25)
	_noise.frequency = 3.0


func _process(_delta: float) -> void:
	if beast and main:
		_arms.visible = main.playing()


## Голод победил. Держится, пока игрок не нажмёт «Я ЧЕЛОВЕК».
func turn_beast() -> void:
	beast = true
	human_p = 0.0
	hunger = 100.0
	_arms.visible = true
	_arms.grow = 0.1
	_arms.grow_speed = 2.5
	Snd.sfx("m_growl", 5.0, 0.6)
	Snd.sfx("bonecrack", 5.0, 0.8)
	shake(0.6)
	main.hud.fx.glitch = 0.6
	main.hud.hint("УДАР ×10, но здоровье тает. ДЕРЖИ «Я ЧЕЛОВЕК» и не упусти кнопку.", 4.0)


func turn_human() -> void:
	if not beast:
		return
	beast = false
	holding = false
	grip = false
	human_p = 0.0
	hunger = 20.0
	_arm_time = 0.0
	_arms.visible = false
	Hap.heavy()
	main.hud.fx.glitch = 0.3
	main.line("h_human", "Я человек.")


## Голод растёт сам и от ударов. Зверь быстро теряет здоровье, человек медленно лечится.
func hunger_tick(delta: float, rate: float) -> void:
	if beast:
		health = maxf(5.0, health - 8.0 * delta)
		humanity = maxf(0.0, humanity - 6.0 * delta)
		_hold_human(delta)
		return
	hunger = minf(100.0, hunger + rate * delta)
	health = minf(100.0, health + 2.5 * delta)
	humanity = minf(100.0, humanity + 3.0 * delta)
	if hunger >= BEAST_AT:
		turn_beast()


## Взять себя в руки: держать кнопку, а она вырывается. Отпустил, упустил или получил удар — откат.
func _hold_human(delta: float) -> void:
	if grip:
		human_p += delta / HUMAN_TIME
		_beat -= delta
		if _beat <= 0.0:
			_beat = lerpf(0.55, 0.22, human_p)
			Hap.buzz(30, 0.35 + human_p * 0.6)
			Snd.sfx("heart", -2.0, 1.0 + human_p * 0.5)
	else:
		human_p = maxf(0.0, human_p - delta * 0.4)
	if human_p >= 1.0:
		turn_human()


## «Стекло» фонарика с кольцами, чтобы пятно выглядело настоящим.
func _cookie() -> ImageTexture:
	var s = 128
	var img = Image.create(s, s, false, Image.FORMAT_RGBA8)
	for x in s:
		for y in s:
			var r = Vector2(x - s * 0.5, y - s * 0.5).length() / (s * 0.5)
			var v = 0.62 + 0.38 * exp(-pow((r - 0.62) * 7.0, 2.0)) + 0.35 * exp(-pow(r * 4.0, 2.0))
			v -= 0.18 * exp(-pow((r - 0.35) * 12.0, 2.0))
			v *= clampf((1.0 - r) * 5.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v, 1))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func teleport(p: Vector3, yaw_: float) -> void:
	position = p
	yaw = yaw_
	pitch = 0.0
	cam_free = false
	_apply_camera(0.0)


func look(d: Vector2) -> void:
	if cam_free:
		return
	yaw -= d.x * 0.0052
	pitch = clampf(pitch - d.y * 0.0044, -1.15, 1.15)


func dir() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)
	Hap.buzz(int(25 + amount * 190.0), 0.25 + amount * 0.75)


func set_flash(on: bool) -> void:
	if torch_dead:
		charge(0.12)
		return
	flash_on = on
	torch.visible = on
	Snd.sfx("click", -2.0)


## Фонарь сдох: оживает, если потрясти телефон.
func kill_torch() -> void:
	torch_dead = true
	torch_charge = 0.0
	torch.visible = false
	flash_on = false


func charge(amount: float) -> void:
	torch_charge = minf(1.0, torch_charge + amount)
	Hap.buzz(25, 0.3 + torch_charge * 0.6)
	Snd.sfx("click", -6.0, 0.8 + torch_charge * 0.5)
	torch.visible = randf() < torch_charge * 0.6
	if torch_charge >= 1.0:
		torch_dead = false
		flash_on = true
		torch.visible = true
		main.hud.shake_hint(0.0)
		main.torch_revived.emit()


func _shake_torch(delta: float) -> void:
	if not torch_dead:
		return
	var a = Input.get_accelerometer()
	if (a - _acc).length() > 7.0:
		charge(delta * 2.2)
	_acc = a
	if not torch_dead:          # только что ожил: подсказку уже убрали
		return
	torch_charge = maxf(0.0, torch_charge - delta * 0.05)
	main.hud.shake_hint(maxf(0.02, torch_charge))


func next_filter() -> void:
	filter = (filter + 1) % 3
	torch.light_color = [Color(1.0, 0.94, 0.82), Color(0.25, 0.4, 1.0), Color(1.0, 0.12, 0.08)][filter]
	torch.light_energy = [3.6, 6.5, 6.0][filter]
	Snd.sfx("click", 3.0, 1.0 + filter * 0.2)
	Hap.tap()
	if world.has_method("on_filter"):
		world.on_filter(filter)


func throw_stone() -> void:
	if stones <= 0:
		return
	stones -= 1
	Snd.sfx("whoosh", 0.0, 1.5)
	var d = 11.0
	while d > 2.0 and not world.sees(position, position + dir() * d):
		d -= 0.5
	var at = position + dir() * d
	await get_tree().create_timer(0.55, false).timeout
	if is_instance_valid(world) and world.is_inside_tree():
		Snd.sfx3d("glass_crunch", world, at + Vector3(0, 0.5, 0), 10.0, 40.0)
		Hap.tap()
		if world.has_method("heard"):
			world.heard(at, 1.0)


func dodge() -> void:
	if dodge_t > 0.0 or stamina < 22.0:
		return
	stamina -= 22.0
	var v = Vector3(cos(yaw) * move.x + sin(yaw) * move.y, 0, -sin(yaw) * move.x + cos(yaw) * move.y)
	_dodge_dir = v.normalized() if v.length() > 0.2 else -dir()
	dodge_t = 0.22
	iframe = 0.42
	Snd.sfx("whoosh", 0.0, 1.3)


func _targets() -> Array:
	var list = []
	if world == null:
		return list
	for g in world.ghouls:
		if is_instance_valid(g) and g.state != "dead":
			list.append(g)
	if main.boss != null and is_instance_valid(main.boss) and main.boss.state != "dead":
		list.append(main.boss)
	return list


func attack() -> void:
	if attack_cd > 0.0 or holding:
		return
	combo = combo + 1 if _combo_t > 0.0 else 1
	if combo > 3:
		combo = 1
	_combo_t = 0.9
	attack_cd = 0.52 if combo == 3 else 0.32
	Snd.sfx("whoosh", 3.0, randf_range(1.2, 1.5))
	main.hud.slash(combo)
	var dmg = (46.0 if combo == 3 else 28.0) * (BEAST_MULT if beast else 1.0)
	if beast:
		_arms.strike(combo, position + dir() * 2.3 + Vector3(0, 1.2, 0), 0.4)
	var hit = false
	for g in _targets():
		var to = g.position - position
		to.y = 0
		if to.length() < 2.5 and dir().dot(to.normalized()) > 0.45:
			g.take_hit(dmg, position, 3.2 if combo == 3 else 1.6)
			hit = true
	if hit:
		shake(0.45 if combo == 3 else 0.28)
		main.hit_stop(0.11 if combo == 3 else 0.06)
		hunger = minf(100.0, hunger + 2.0)


## Удар «голода»: щупальца из-за спины бьют всех рядом.
func power() -> void:
	if power_cd > 0.0 or hunger < 45.0:
		return
	power_cd = 5.0
	if not beast:
		hunger = maxf(0.0, hunger - 25.0)
	humanity = maxf(0.0, humanity - 14.0)
	_arm_time = 1.1
	_arms.visible = true
	_arms.grow = 0.2
	_arms.grow_speed = 6.0
	var list = _targets()
	for i in 4:
		var goal = position + Vector3(0, 1.1, 0) + dir().rotated(Vector3.UP, (i - 1.5) * 0.55) * 3.5
		if i < list.size() and list[i].position.distance_to(position) < 5.0:
			goal = list[i].position + Vector3(0, 1.1, 0)
		_arms.strike(i, goal, 0.7)
	Snd.sfx("m_roar", 4.0, 0.8)
	Snd.sfx("bonecrack", 6.0, 0.8)
	shake(0.8)
	main.hud.fx.blood = 0.55
	main.line("h_back", "Что у меня за спиной?!")
	await get_tree().create_timer(0.22, false).timeout
	var any = false
	for g in _targets():
		if is_instance_valid(g) and g.position.distance_to(position) < 4.6:
			g.take_hit(110.0 * (3.0 if beast else 1.0), position, 4.5)
			any = true
	if any:
		main.hit_stop(0.14)


func damage(amount: float, from: Vector3) -> bool:
	if god or iframe > 0.0 or health <= 0.0:
		return false
	health -= amount
	iframe = 0.5
	_calm = 0.0
	shake(0.75)
	main.hud.fx.blood = 0.85
	main.hud.hurt_from(from)
	Snd.sfx("flesh", 5.0)
	Snd.sfx("breath_heavy", 2.0)
	human_p = maxf(0.0, human_p - 0.35)
	if health <= 0.0:
		health = 0.0
		main.die()
	return true


func update(delta: float) -> void:
	_t += delta
	_shake_torch(delta)
	attack_cd = maxf(0.0, attack_cd - delta)
	power_cd = maxf(0.0, power_cd - delta)
	iframe = maxf(0.0, iframe - delta)
	_combo_t = maxf(0.0, _combo_t - delta)
	_calm += delta
	if _arm_time > 0.0:
		_arm_time -= delta
		if _arm_time <= 0.0 and not beast:
			_arms.visible = false
	var mv = move
	if holding:                 # пока борешься с собой, еле идёшь
		mv = mv * 0.4
	var moving = mv.length() > 0.05
	sprinting = want_sprint and not holding and moving and stamina > 1.0
	stamina = clampf(stamina + (-17.0 if sprinting else 20.0) * delta, 0.0, 100.0)
	if dodge_t > 0.0:
		dodge_t -= delta
		position = world.slide(position, _dodge_dir * 11.0 * delta, 0.32)
	elif moving:
		var speed = sprint_speed if sprinting else walk_speed
		var v = Vector3(cos(yaw) * mv.x + sin(yaw) * mv.y, 0, -sin(yaw) * mv.x + cos(yaw) * mv.y)
		var before = position
		position = world.slide(position, v * speed * delta, 0.32)
		_walked += before.distance_to(position)
		if _walked > (2.1 if sprinting else 1.55):
			_walked = 0.0
			Snd.sfx(world.step_sound, -4.0 if sprinting else -9.0, randf_range(0.9, 1.1))
	var want = (1.0 if sprinting else 0.55 * mv.length()) if moving else 0.0
	loud = move_toward(loud, want, delta * (2.5 if want > loud else 1.2))
	if world.has_method("floor_y"):
		position.y = world.floor_y(position)
	_bob = lerpf(_bob, 1.0 if moving else 0.0, minf(1.0, delta * 8.0))
	if stamina < 15.0 and _calm > 1.0:
		_calm = 0.0
		Snd.sfx("breath_heavy", -6.0)
	# здоровье понемногу восстанавливается вне боя
	if _calm > 5.0 and health < 55.0:
		health = minf(55.0, health + 5.0 * delta)
	_apply_camera(delta)


func _apply_camera(delta: float) -> void:
	if cam_free:
		return
	trauma = maxf(0.0, trauma - delta * 1.3)
	var s = trauma * trauma
	var n = _t * 9.0
	var freq = 13.0 if sprinting else 8.5
	var bob_y = sin(_t * freq) * (0.065 if sprinting else 0.035) * _bob
	var bob_x = sin(_t * freq * 0.5) * 0.03 * _bob
	var jit = 0.012 if hunger > 82.0 else 0.0
	cam.position = Vector3(bob_x, EYE + bob_y + sin(_t * 1.7) * 0.008, 0)
	cam.rotation = Vector3(
		pitch + _noise.get_noise_2d(n, 0.0) * s * 0.09 + randf_range(-jit, jit),
		yaw + _noise.get_noise_2d(0.0, n) * s * 0.09 + randf_range(-jit, jit),
		_noise.get_noise_2d(n, n) * s * 0.12 + bob_x * 0.25)
	var want_fov = 80.0 if sprinting else 72.0
	if dodge_t > 0.0:
		want_fov = 86.0
	cam.fov = lerpf(cam.fov, want_fov, minf(1.0, delta * 8.0))
