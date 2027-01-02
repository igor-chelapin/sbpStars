extends Node
## Звук: эффекты (2D и 3D), музыка с плавными переходами, голоса и сердцебиение.

const VARIANTS = {
	"amb_belly": 1, "amb_hell": 1, "bonecrack": 4, "breath_calm": 2, "breath_heavy": 4, "click": 1,
	"creak": 5, "door": 2, "flesh": 5, "glass_crunch": 3, "heart": 1, "knock": 4, "m_breath": 2,
	"m_growl": 5, "m_hiss": 3, "m_roar": 4, "m_scream": 7, "m_sniff": 1, "metal_heavy": 3, "pickup": 2,
	"slam": 4, "step_carpet": 4, "step_tile": 6, "step_water": 6, "sting_high": 6, "sting_low": 4,
	"sting_mid": 3, "sting_mid2": 3, "stone": 2, "whoosh": 2,
	"bell": 2, "phone_ring": 1,
}

var danger := 0.0
var _beat := 0.0
var _pool: Array = []
var _music: Array = []
var _active := 0
var _current := ""
var _amb: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _cache := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX", "Voice"]:
		var i = AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "Master")
	var rev = AudioEffectReverb.new()
	rev.room_size = 0.35
	rev.wet = 0.1
	rev.dry = 0.95
	AudioServer.add_bus_effect(AudioServer.get_bus_index("SFX"), rev)
	var lim = AudioEffectHardLimiter.new()
	AudioServer.add_bus_effect(0, lim)
	for i in 16:
		_pool.append(_player("SFX"))
	_music = [_player("Music"), _player("Music")]
	_amb = _player("Music")
	_rain = _player("SFX")
	_voice = _player("Voice")


func _player(bus: String) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _stream(path: String, loop := false) -> AudioStream:
	if not _cache.has(path):
		_cache[path] = load(path)
	var s = _cache[path]
	if loop:
		s.loop = true
	return s


func _pick(sound: String) -> AudioStream:
	return _stream("res://assets/sfx/%s_%d.mp3" % [sound, randi() % VARIANTS[sound]])


func sfx(sound: String, db := 0.0, pitch := 1.0) -> void:
	var p: AudioStreamPlayer = _pool[0]
	for q in _pool:
		if not q.playing:
			p = q
			break
	_pool.erase(p)
	_pool.append(p)
	p.stream = _pick(sound)
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func sfx3d(sound: String, parent: Node, pos: Vector3, db := 0.0, dist := 30.0, pitch := 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p = AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.stream = _pick(sound)
	p.volume_db = db
	p.max_distance = dist
	p.unit_size = 6.0
	p.pitch_scale = pitch
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func voice3d(id: String, parent: Node, pos: Vector3, db := 8.0, dist := 45.0) -> void:
	var path = "res://assets/voice/%s.ogg" % id
	if parent == null or not parent.is_inside_tree() or not ResourceLoader.exists(path):
		return
	var p = AudioStreamPlayer3D.new()
	p.bus = "Voice"
	p.stream = _stream(path)
	p.volume_db = db
	p.max_distance = dist
	p.unit_size = 7.0
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func music(track: String, fade := 2.0) -> void:
	if track == _current:
		return
	_current = track
	var old: AudioStreamPlayer = _music[_active]
	_active = 1 - _active
	var now: AudioStreamPlayer = _music[_active]
	if old.playing:
		var t = create_tween()
		t.tween_property(old, "volume_db", -50.0, fade)
		t.tween_callback(old.stop)
	if track == "":
		return
	var own = "res://private/music/%s.mp3" % track
	var song = ResourceLoader.exists(own)
	now.stream = _stream(own if song else "res://assets/music/%s.ogg" % track, track != "ending")
	now.volume_db = -40.0
	now.play()
	create_tween().tween_property(now, "volume_db", -8.0 if song else -5.0, fade)


## Концовка и титры. Песня лежит только в личной папке; без неё играет своя мелодия.
func finale(fade := 2.0) -> void:
	music("unravel" if ResourceLoader.exists("res://private/music/unravel.mp3") else "ending", fade)


func ambience(sound: String, db := -14.0) -> void:
	if sound == "":
		_amb.stop()
		return
	_amb.stream = _stream("res://assets/sfx/%s_0.mp3" % sound, true)
	_amb.volume_db = db
	_amb.play()


func rain(on: bool, db := -10.0) -> void:
	if not on:
		_rain.stop()
		return
	_rain.stream = _stream("res://assets/music/rain.ogg", true)
	_rain.volume_db = db
	if not _rain.playing:
		_rain.play()


## Проигрывает реплику и возвращает её длительность.
func voice(id: String, db := 3.0) -> float:
	var path = "res://private/voice/%s.ogg" % id
	if not ResourceLoader.exists(path):
		path = "res://assets/voice/%s.ogg" % id
	if not ResourceLoader.exists(path):
		return 2.5
	var s = _stream(path)
	_voice.stream = s
	_voice.volume_db = db
	_voice.play()
	return s.get_length()


func hush() -> void:
	_voice.stop()
	for p in _pool:
		p.stop()


func _process(delta: float) -> void:
	if danger <= 0.05:
		return
	_beat -= delta
	if _beat <= 0.0:
		_beat = lerpf(1.15, 0.42, clampf(danger, 0.0, 1.0))
		sfx("heart", lerpf(-16.0, 2.0, clampf(danger, 0.0, 1.0)))
		if danger > 0.3:
			Hap.heart(clampf(danger, 0.0, 1.0))
