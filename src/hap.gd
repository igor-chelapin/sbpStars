extends Node
## Вибрация iPhone (Taptic Engine через Input.vibrate_handheld).

var log_count := 0             # для проверки на компьютере
var _busy := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func buzz(ms: int, power: float) -> void:
	if not Save.haptics:
		return
	log_count += 1
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, clampf(power, 0.05, 1.0))


## Рисунок: [[мс, сила, пауза_мс], ...]
func pattern(list: Array) -> void:
	_busy += 1
	var me = _busy
	for p in list:
		if me != _busy:
			return
		buzz(p[0], p[1])
		await get_tree().create_timer((p[0] + p[2]) / 1000.0, true, false, true).timeout


func tick() -> void: buzz(10, 0.35)
func tap() -> void: buzz(18, 0.55)
func hit() -> void: buzz(45, 0.8)
func heavy() -> void: buzz(140, 1.0)
func scare() -> void: pattern([[220, 1.0, 40], [90, 0.7, 30], [260, 1.0, 50], [60, 0.5, 0]])
func heart(power: float) -> void: pattern([[28, 0.35 + power * 0.5, 110], [40, 0.25 + power * 0.6, 0]])
func phone() -> void: pattern([[160, 0.6, 90], [160, 0.6, 0]])
func steps_far() -> void: buzz(60, 0.5)
