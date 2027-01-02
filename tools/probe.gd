extends Node
var main
func _ready():
	await get_tree().create_timer(0.5).timeout
	Save.chapter = 10; Save.cp = 3; Save.cp_ch = 5; Save.visited = {"rio": true}; Save.tapes = {2: true}; Save.kills = 4; Save.ending = "eat"; Save.store()
	main.menu()
	await get_tree().process_frame
	main.on_button("new")
	print("PROBE one tap: chapter=", Save.chapter, " state=", main.state)
	main.on_button("new")
	Save._ready()
	print("PROBE two taps: open=", Save.chapter, " cp=", Save.cp, " visited=", Save.visited, " tapes=", Save.tapes, " kills=", Save.kills, " ending=[", Save.ending, "] playing=", main.chapter, " state=", main.state)
	get_tree().quit()
