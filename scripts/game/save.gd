extends Node
## Сохранение в user://save.json: деньги, банк, место, здоровье, этап главы, настройки, рейтинг (points), машины (garage). Старое: DataService, DataLogic.
## Другие системы: store(ключ, значение), take(ключ, по_умолчанию).

const PATH := "user://save.json"
const TEST_PATH := "user://save_test.json"
const ALBUM := preload("res://scripts/life/album.gd").DIR
const VERSION := 2
const START_CASH := 100000 ## = EconomyConfig.Start
const MAX_MONEY := 1e12
const EVERY := 60.0 ## с между автосохранениями
const ROOF := 2.0 ## м: выше это уже крыша, а не улица
const SUNK := preload("res://scripts/cars/cars.gd").SUNK ## м: такое место не сохраняем

var game: Game
var path := PATH
var data := {}
var temp := false ## файл новее игры: читать нечего, писать нельзя
var existed := false ## было ли сохранение при запуске (меню: «Продолжить»)

var _since := 0.0
var _kept := {} ## настройки из отложенного сохранения


# ---------- чистые функции ----------

static func money(x: Variant, fallback: int) -> int:
	if not (x is int or x is float) or is_nan(x) or is_inf(x):
		return fallback
	return int(clampf(floorf(x), 0.0, MAX_MONEY))


static func default_profile() -> Dictionary:
	return {v = VERSION, cash = START_CASH, bank = 0, missions = {}, stats = {}}


## любые числа и поля приводим к допустимым
static func sanitize(raw: Variant) -> Dictionary:
	var d: Dictionary = (raw as Dictionary).duplicate(true) if raw is Dictionary else {}
	var stats := {}
	var old_stats: Variant = d.get("stats")
	if old_stats is Dictionary:
		for k: Variant in old_stats:
			var n: Variant = old_stats[k]
			if k is String and (n is int or n is float) and not is_nan(n) and not is_inf(n):
				stats[k] = n
	var at: Variant = d.get("pos")
	if at is Array and at.size() == 3 and (at[1] is int or at[1] is float) and at[1] < SUNK:
		d.erase("pos") # место под картой из старого сохранения
	d.v = VERSION
	d.cash = money(d.get("cash"), START_CASH)
	d.bank = money(d.get("bank"), 0)
	d.missions = d.get("missions") if d.get("missions") is Dictionary else {}
	d.stats = stats
	var done: int = d.missions.values().filter(func(m: Variant) -> bool: return m is Dictionary and m.get("done") == true).size()
	d.points = money(d.get("points"), done * preload("res://scripts/game/economy.gd").MISSION_POINTS) # рейтинг такси; старому сохранению очки за пройденные миссии
	return d


## {data, temp, broken}
static func read_file(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {data = default_profile(), temp = false, broken = false, existed = false}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file)) != OK or not json.data is Dictionary:
		return {data = default_profile(), temp = false, broken = true, existed = false}
	var d: Dictionary = json.data
	var v: Variant = d.get("v")
	if (v is int or v is float) and v > VERSION:
		return {data = default_profile(), temp = true, broken = false, existed = false}
	return {data = sanitize(d), temp = false, broken = false, existed = true}


## через временный файл: обрыв записи не портит старое сохранение
static func write_file(file: String, d: Dictionary) -> bool:
	var f := FileAccess.open(file + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(sanitize(d)))
	f.close()
	return DirAccess.rename_absolute(file + ".tmp", file) == OK


# ---------- узел ----------

## зовёт game.gd до запуска остальных систем
func open() -> void:
	if game and game.testing:
		path = TEST_PATH
		data = default_profile()
		return
	if OS.get_cmdline_user_args().has("--new"): # ИГРАТЬ.bat; ПРОДОЛЖИТЬ.bat запускает без ключа
		start_over()
	load_from(path)
	if not existed or data.get("played") == false: # открыл меню и вышел, не играя
		existed = false
		data.played = false


## «Новая игра» в меню: прогресс отложен, на его месте пустое сохранение с настройками. Дальше этот запуск ничего не пишет
func set_aside() -> bool:
	flush()
	start_over()
	if FileAccess.file_exists(path):
		return false
	var d := default_profile()
	d.settings = _kept
	d.played = false
	temp = true
	if not write_file(path, d):
		push_warning("[save] настройки не записались, новая игра начнётся с обычными")
	return true


## игра с нуля: старое сохранение и альбом отложены рядом с датой в имени, настройки остаются
func start_over() -> void:
	if not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	var old: Dictionary = json.data if json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary else {}
	if old.get("played") == false: # в нём одни настройки: откладывать нечего
		return
	var mark := Time.get_datetime_string_from_system().replace(":", "-")
	if DirAccess.rename_absolute(path, path.get_basename() + "_" + mark + ".json") != OK:
		push_warning("[save] старое сохранение не отложилось, игра продолжится с него")
		return
	if DirAccess.dir_exists_absolute(ALBUM):
		DirAccess.rename_absolute(ALBUM, ALBUM + "_" + mark)
	if old.get("settings") is Dictionary:
		_kept = old.settings


func load_from(file: String) -> void:
	path = file
	var r := read_file(file)
	if r.broken:
		push_warning("[save] файл битый, отложен в .bad")
		DirAccess.copy_absolute(file, file + ".bad")
	data = r.data
	temp = r.temp
	existed = r.existed
	if not _kept.is_empty():
		data.settings = _kept


func store(key: String, value: Variant) -> void:
	if key == "checkpoint" and value is Dictionary and value.get("player") is Array and value.player[1] < SUNK:
		return # провалился: остаётся прошлое место
	data[key] = value


func take(key: String, default: Variant = null) -> Variant:
	return data.get(key, default)


func flush() -> bool:
	if temp or data.is_empty():
		return false
	_remember_player()
	return write_file(path, data)


## место и здоровье: только вне главы. В главе место хранит checkpoint, его пишет story.gd
func _remember_player() -> void:
	if game == null or not game.is_ready or game.testing:
		return
	var menu := game.sys("menu")
	if menu and menu.mode == "main": # ещё не начал: игрок стоит на старте, прошлое место не трогаем
		return
	var story := game.sys("story")
	if story and story.has_method("busy") and story.busy():
		return
	var focus: Node3D = game.focus()
	var player := game.sys("player")
	if focus and focus.is_inside_tree() and focus.global_position.y >= SUNK:
		var p := focus.global_position
		if focus is Heli: # после запуска вертолёт дома, а игрок стоит на земле под ним
			p = (focus as Heli).under()
			if p.y > ROOF or player and player.has_method("_in_water") and player._in_water():
				p = Game.SPAWN
		data.pos = [p.x, p.y, p.z]
	if player and player.get("hp") != null:
		data.hp = player.hp


func _process(dt: float) -> void:
	_since += dt
	if _since >= EVERY:
		_since = 0.0
		if game and not game.testing:
			flush()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if game and not game.testing:
			flush()


func _exit_tree() -> void:
	if game and not game.testing:
		flush()
