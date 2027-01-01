extends Node
var main
func _ready():
	await get_tree().create_timer(0.5).timeout
	Save.visited = {"c8": "skip"}
	main.start_chapter(8)
	while main.world == null or main.world.astar == null or main.player == null: await get_tree().process_frame
	var w = main.world
	for z in range(26, -16, -1):
		var s = ""
		for x in range(-20, 32):
			s += "#" if w.blocked(x, z, 0.32) else ("o" if w.astar.is_point_solid(w.astar.region.size / 2 + Vector2i(x, z)) else ".")
		print("%4d %s" % [z, s])
	print(w.next_step(Vector3(8.6, 0, 18.3), Vector3(0.6, 0, 3.4)))
	for f in w.map.fences:
		for p in f:
			if Vector2(p[0], p[1]).length() < 30: print("fence ", p)
	get_tree().quit()
