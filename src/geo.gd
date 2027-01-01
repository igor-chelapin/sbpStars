extends Node
## Геопозиция. Координаты читает родной код iOS (ios/GhoulGeo.swift) и кладёт в переменную окружения.
## Никуда не отправляется и не сохраняется.

var places := {}
var lat := 0.0
var lon := 0.0
var acc := 0.0
var has_fix := false
var status := "off"            # off, wait, ok, denied, none
var fake = null                # для проверки на компьютере: Vector2(lat, lon)
var _t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for path in ["res://private/places.json", "res://assets/maps/places.json"]:
		if FileAccess.file_exists(path):
			places = JSON.parse_string(FileAccess.get_file_as_string(path))
			break


func start() -> void:
	status = "wait" if OS.has_feature("ios") or fake != null else "none"
	OS.set_environment("GHOUL_GEO_ASK", "1")


func stop() -> void:
	OS.set_environment("GHOUL_GEO_ASK", "0")
	status = "off"


func _process(delta: float) -> void:
	_t += delta
	if status == "off" or _t < 0.4:
		return
	_t = 0.0
	if fake != null:
		_set_fix(fake.x, fake.y, 8.0)
		return
	if OS.get_environment("GHOUL_GEO_STATUS") == "denied":
		status = "denied"
		return
	var s = OS.get_environment("GHOUL_GEO").split(";")
	if s.size() >= 3:
		_set_fix(float(s[0]), float(s[1]), float(s[2]))


func _set_fix(a: float, b: float, c: float) -> void:
	lat = a
	lon = b
	acc = c
	has_fix = true
	status = "ok"


func title(place: String) -> String:
	return places[place].title if places.has(place) else "Тамбов"


## Расстояние до места в метрах.
func distance(place: String) -> float:
	if not has_fix or not places.has(place):
		return INF
	var d = offset(place)
	return d.length()


## Вектор до места: x — на восток, y — на север, метры.
func offset(place: String) -> Vector2:
	var p = places[place]
	return Vector2((p.lon - lon) * 111320.0 * cos(deg_to_rad(p.lat)), (p.lat - lat) * 110574.0)


func here(place: String) -> bool:
	return has_fix and distance(place) <= float(places[place].r) + minf(acc, 60.0)


func side(place: String) -> String:
	var d = offset(place)
	var names = ["на восток", "на северо-восток", "на север", "на северо-запад", "на запад", "на юго-запад", "на юг", "на юго-восток"]
	return names[posmod(roundi(atan2(d.y, d.x) / (PI / 4.0)), 8)]
