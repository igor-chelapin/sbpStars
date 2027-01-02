extends Node
## Автопрохождение для проверки (в сборку не попадает).

var main
var speed := 1.0
var shots := ""
var every := 4.0
var from := 1
var until := 99
var eat := false
var god := true
var _t := 0.0
var _shot_t := 0.0
var _n := 0
var _key := ""
var _state_t := 0.0
var _act_t := 0.0
var _total := 0.0
var kill := false
var cut := false
var cp := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var kv = a.split("=")
		match kv[0]:
			"--speed": speed = float(kv[1])
			"--shots": shots = kv[1]
			"--every": every = float(kv[1])
			"--from": from = int(kv[1])
			"--until": until = int(kv[1])
			"--eat": eat = true
			"--nogod": god = false
			"--kill": kill = true
			"--cut": cut = true
			"--cp": cp = int(kv[1])
	if shots != "":
		RenderingServer.render_loop_enabled = false   # нужен --fixed-fps


func _shot(tag: String) -> void:
	if shots == "" or (cut and main.state in ["play", "menu", "card"]):
		return
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img = get_viewport().get_texture().get_image()
	img.save_png("%s/%03d_%s.png" % [shots, _n, tag])
	_n += 1
	RenderingServer.render_loop_enabled = false   # нужен --fixed-fps


func _process(delta: float) -> void:
	if main.state != "paused" and Engine.time_scale > 0.5:
		Engine.time_scale = speed
	_t += delta
	_total += delta
	_state_t += delta
	_shot_t += delta
	var key = "%s_c%d" % [main.state, main.chapter]
	if key != _key:
		print("[bot] t=%.0f %s" % [_total, key])
		_key = key
		_state_t = 0.0
	if main.chapter > until:
		print("[bot] UNTIL reached")
		get_tree().quit(0)
		return
	if _shot_t >= every:
		_shot_t = 0.0
		_shot(key)
		print("[bot] music=", Snd._current, " ", key)
		if main.player:
			print("[bot]   pos=%s hp=%.0f hunger=%.0f ghouls=%d %s" % [str(main.player.position.snapped(Vector3(0.1, 0.1, 0.1))), main.player.health, main.player.hunger, main.world.ghouls.size(), ("boss=%.0f %s" % [main.boss.hp, main.boss.state]) if main.boss and is_instance_valid(main.boss) else ""])
	if _state_t > 420.0:
		print("[bot] STUCK in ", key)
		get_tree().quit(2)
		return
	if main.hud.note_text != "" and _act_t <= 0.0:
		print("[bot] note: ", main.hud._note_title)
		main.hud.note_text = ""
	if not main.hud.forced.is_empty() and not main.hud.forced.get("done", false):
		if main.hud.forced.left < main.hud.forced.time - 1.0:
			print("[bot] gesture ", main.hud.forced.text)
			main.hud.forced.spot.p = 1.5
	if not main.hud.mini.is_empty() and _act_t <= 0.0:
		_act_t = 1.0
		print("[bot] mini ", main.hud.mini.title)
		main.hud.mini["done"] = "yes"
	if main.player and main.player.torch_dead:
		main.player.charge(delta * 0.6)
	_act_t -= delta
	match main.state:
		"geo":
			if _state_t > 1.0:
				main.on_button("geo_skip")
		"menu":
			if _state_t > 3.0:
				if cp > 0:
					main.checkpoint = cp
					main.start_chapter(from, true)
				elif from == 1:
					Save.visited = {}
					main.on_button("new")
				else:
					main.start_chapter(from)
		"dead":
			if _state_t > 3.0:
				print("[bot] died, retry")
				main.on_button("retry")
				_state_t = 0.0
		"choice":
			if _state_t > 2.0:
				main.on_button("eat" if eat else ("sorry" if Save.tapes.size() >= 6 else "human"))
		"credits":
			if _state_t > 6.0:
				print("[bot] FINISHED in %.0f s" % _total)
				get_tree().quit(0)
		"play":
			_play(delta)


func _play(delta: float) -> void:
	var p = main.player
	var w = main.world
	if p == null or w == null or not main.hud.mini.is_empty():
		return
	p.god = god
	if w.get("loops") != null and w.on_stairs and w.loops >= 1 and p.flash_on:
		p.set_flash(false)
	if main.filters and p.filter != 1:
		p.next_filter()
	if kill and _state_t > 3.0:
		kill = false
		p.god = false
		p.iframe = 0.0
		p.damage(500.0, p.position + Vector3(1, 0, 0))
		return
	var spot = w.spot_near(p.position)
	if not spot.is_empty() and _act_t <= 0.0:
		_act_t = 1.0
		print("[bot] use ", spot.id, " (", spot.kind, ")")
		spot.p = 1.5
		return
	var goal = w.objective
	var enemy = null
	for g in w.ghouls:
		if is_instance_valid(g) and g.state != "dead" and g.position.distance_to(p.position) < (6.0 if main.combat else 0.0):
			enemy = g
	if main.boss and is_instance_valid(main.boss) and not main.boss.chase and main.boss.state != "dead":
		enemy = main.boss
	if main.hud._human_id == 9:
		main.hud._human_pos = main.hud._human_at()
		if not p.beast or not main.playing():
			main.hud._human_id = -1
	elif p.beast and p.health < 50.0:
		main.hud._human_id = 9
	if enemy != null and enemy == main.boss and "--dodge" in OS.get_cmdline_user_args():
		var b = main.boss
		var lead = 0.5 if b.state == "slam" else (0.45 if b.state == "sweep" else 0.45)
		if b.state in ["slam", "sweep", "lunge_ready"] and b.t > lead:
			p.move = Vector2(1, 0.4)
			p.dodge()
	if enemy != null:
		goal = enemy.position
		var d = enemy.position.distance_to(p.position)
		if d < 2.3:
			var to = enemy.position - p.position
			p.yaw = atan2(-to.x, -to.z)
			p.move = Vector2.ZERO
			p.attack()
			if p.hunger > 60.0:
				p.power()
			return
	if goal == null and w.get("bot_goal") != null:
		goal = w.bot_goal
	if goal == null:
		for s in w.spots:
			goal = s.pos
	if goal == null:
		p.move = Vector2.ZERO
		return
	var step = w.next_step(p.position, Vector3(goal.x, 0, goal.z))
	var to = step - p.position
	to.y = 0
	if to.length() > 0.2:
		p.yaw = lerp_angle(p.yaw, atan2(-to.x, -to.z), minf(1.0, delta * 8.0))
		p.pitch = 0.0
		p.move = Vector2(0, -1)
		p.want_sprint = main.chapter >= 4 and not "--quiet" in OS.get_cmdline_user_args()
	else:
		p.move = Vector2.ZERO
