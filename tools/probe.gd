extends Node
var main
func _ready():
	await get_tree().create_timer(0.5).timeout
	main.start_chapter(1, true)
	while main.player == null or main.state != "play": await get_tree().process_frame
	var p = main.player
	p.kill_torch()
	var n = 0
	while p.torch_dead and n < 2000:
		n += 1
		p._acc = Vector3(99, 0, 0)      # как будто телефон резко дёрнули
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	print("PROBE frames=", n, " dead=", p.torch_dead, " hint=", main.hud._shake_hint, " light=", p.torch.visible)
	get_tree().quit()
