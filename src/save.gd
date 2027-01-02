extends Node
## Сохранение: главы, записи, жертвы, настройки. Всё лежит только на телефоне.

const PATH := "user://save.cfg"

var chapter := 1               # последняя открытая глава
var tapes := {}                # найденные записи
var kills := 0                 # сколько «охотников» убито
var visited := {}              # места, где игрок был по-настоящему
var haptics := true
var ending := ""
var cp := 0                    # точка внутри главы
var cp_ch := 0                 # к какой главе она относится


func _ready() -> void:
	var c = ConfigFile.new()
	if c.load(PATH) != OK:
		return
	chapter = c.get_value("g", "chapter", 1)
	tapes = c.get_value("g", "tapes", {})
	kills = c.get_value("g", "kills", 0)
	visited = c.get_value("g", "visited", {})
	haptics = c.get_value("g", "haptics", true)
	ending = c.get_value("g", "ending", "")
	cp = c.get_value("g", "cp", 0)
	cp_ch = c.get_value("g", "cp_ch", 0)
	# старое сохранение 0.3: в Ашане была непроходимая погоня, продолжаем прямо с неё
	if not c.has_section_key("g", "cp") and chapter == 4:
		cp_ch = 4
		cp = 5


## Глава, в которую играли последней (а не самая дальняя открытая).
func last() -> int:
	return cp_ch if cp_ch > 0 else chapter


func store() -> void:
	var c = ConfigFile.new()
	for k in ["chapter", "tapes", "kills", "visited", "haptics", "ending", "cp", "cp_ch"]:
		c.set_value("g", k, get(k))
	c.save(PATH)


func reach(n: int) -> void:
	if n > chapter:
		chapter = n
	store()


## Полный сброс: главы закрываются, точки, записи, отметки на карте и концовка стираются.
func new_game() -> void:
	chapter = 1
	visited = {}
	ending = ""
	kills = 0
	tapes = {}
	cp = 0
	cp_ch = 0
	store()
