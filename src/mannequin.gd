extends "res://src/actor.gd"
## Манекен: стоит, пока на него смотрят.

var world
var main
var active := false
var speed := 2.9
var state := "still"           # для player._targets: бить их бесполезно
var _next := Vector3.ZERO
var _think := 0.0
var _pose_t := 0.0
var _seen := true
const POSES = ["Idle", "Idle_FoldArms", "Interact", "Zombie_Idle", "Idle_Talking", "Punch_Jab", "Zombie_Scratch", "Idle_No", "Sitting_Exit"]


func init(world_, main_, pos: Vector3, yaw: float, kind := "hunter", plastic := true) -> void:
	world = world_
	main = main_
	position = pos
	setup(kind, {"glow": 0.02})
	if plastic:
		var m = StandardMaterial3D.new()
		m.albedo_color = Color(0.72, 0.69, 0.64)
		m.roughness = 0.28
		m.metallic_specular = 0.6
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var n: String = mi.mesh.surface_get_material(i).resource_name if mi.mesh.surface_get_material(i) else ""
				if "Hair" in n or "HAIR" in n or "Eye" in n or "Brow" in n or "Lash" in n:
					var gone = StandardMaterial3D.new()
					gone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					gone.albedo_color = Color(0, 0, 0, 0)
					mi.set_surface_override_material(i, gone)
				else:
					mi.set_surface_override_material(i, m)
	rotation.y = yaw
	pose()


func animate_face(_delta: float) -> void:
	pass


func pose() -> void:
	play(POSES[randi() % POSES.size()], 0.0, 1.0, true)
	anim.seek(randf() * anim.current_animation_length, true)
	anim.speed_scale = 0.0


func in_view() -> bool:
	var p = main.player
	if p == null:
		return true
	var c: Camera3D = p.cam
	var d = position.distance_to(p.position)
	if d > 32.0:
		return false
	for y in [0.3, 1.1, 1.7]:
		if c.is_position_in_frustum(position + Vector3(0, y, 0)):
			return world.sees(p.position, position)
	return false


func _process(delta: float) -> void:
	if not active or main == null or not main.playing():
		return
	var p = main.player
	_seen = in_view() and not world.blackout
	if _seen:
		return
	var d = Vector2(p.position.x - position.x, p.position.z - position.z).length()
	if d < 1.15:
		active = false
		position -= (p.position - position).normalized() * 0.3
		world.caught(self)
		return
	_think -= delta
	if _think <= 0.0:
		_think = 0.3
		_next = world.next_step(position, p.position)
	var to = _next - position
	to.y = 0
	if to.length() > 0.1:
		face(p.position)
		position = world.slide(position, to.normalized() * speed * delta, 0.32)
	_pose_t -= delta
	if _pose_t <= 0.0:
		_pose_t = randf_range(0.35, 0.7)
		pose()
		if d < 14.0:
			Snd.sfx3d("creak", world, position + Vector3.UP, 4.0, 22.0, randf_range(1.5, 2.1))
			Hap.buzz(14, clampf(1.0 - d / 14.0, 0.1, 0.8))


func awareness() -> float:
	return clampf(1.0 - position.distance_to(main.player.position) / 9.0, 0.0, 0.85) if active else 0.0
