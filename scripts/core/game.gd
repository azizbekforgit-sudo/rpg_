class_name Game
extends Node3D
## Сборка игры. Каждая система: отдельный узел со своим файлом. Файла нет или он сломан: остальные работают.
## Система получает `game` и, если есть, функцию start(). Другую систему берёт через game.sys("имя") и проверяет на null.

signal started ## город вокруг игрока загружен

## порядок запуска. Правит только A2 (команда 5)
const SYSTEMS := {
	state = "res://scripts/core/state.gd",
	look = "res://scripts/world/world_look.gd",
	city = "res://scripts/world/city.gd",
	props = "res://scripts/world/props.gd",
	signal_posts = "res://scripts/world/signal_posts.gd",
	road_paint = "res://scripts/world/road_paint.gd",
	bike_parking = "res://scripts/world/bike_parking.gd",
	film = "res://scripts/world/film_street.gd",
	rooms = "res://scripts/world/rooms.gd",
	shop = "res://scripts/shop/shop.gd",
	objects = "res://scripts/world/objects.gd",
	night = "res://scripts/world/night.gd",
	player = "res://scripts/people/player.gd",
	people = "res://scripts/people/people.gd",
	riders = "res://scripts/people/riders.gd",
	combat = "res://scripts/people/combat.gd",
	brain = "res://scripts/people/npc_brain.gd",
	cars = "res://scripts/cars/cars.gd",
	helis = "res://scripts/cars/helis.gd",
	enter = "res://scripts/cars/enter.gd",
	traffic = "res://scripts/cars/traffic.gd",
	signals = "res://scripts/cars/signals.gd",
	registry = "res://scripts/core/registry.gd",
	crash = "res://scripts/cars/crash.gd",
	camera = "res://scripts/cars/game_camera.gd",
	economy = "res://scripts/game/economy.gd",
	wanted = "res://scripts/game/wanted.gd",
	garage = "res://scripts/game/garage.gd",
	jobs = "res://scripts/game/jobs.gd",
	passengers = "res://scripts/game/passengers.gd",
	ride_talk = "res://scripts/people/ride_talk.gd",
	clients = "res://scripts/game/clients.gd",
	street_fare = "res://scripts/game/street_fare.gd",
	taxi = "res://scripts/game/taxi.gd",
	things = "res://scripts/life/things.gd",
	life = "res://scripts/life/cases.gd",
	work = "res://scripts/work/work.gd",
	story = "res://scripts/game/story.gd",
	hud = "res://scripts/game/hud.gd",
	touch = "res://scripts/game/touch.gd",
	bigmap = "res://scripts/game/bigmap.gd",
	radio = "res://scripts/game/radio.gd",
	phone = "res://scripts/game/phone.gd",
	menu = "res://scripts/game/menu.gd",
	sounds = "res://scripts/game/sounds.gd",
	save = "res://scripts/game/save.gd",
	check = "res://scripts/core/check.gd",
	perf = "res://scripts/core/perf.gd",
}
const SPAWN := Vector3(30.58, 1.0, 3.5) ## SpawnLocation старой карты, у хокимията
const FIRST := "chapter_one" ## пока она не пройдена, игрок появляется у её такси

static var quality := "pc" ## pc или phone
static var testing := false ## снимки и тесты: без меню и заставок
static var spawn_override := Vector3.INF

var is_ready := false
var _systems := {}
var _state := {}
var _focus: Node3D
var _first := {} ## место spawn из данных сюжета


func _ready() -> void:
	if not testing and OS.has_feature("editor"): # собирают карту только на компьютере разработчика
		add_child(MapLock.new())
		if MapLock.busy():
			return
	if not testing and OS.has_feature("mobile"):
		quality = "phone"
	for n: String in SYSTEMS:
		if not ResourceLoader.exists(SYSTEMS[n]):
			_state[n] = "нет файла"
			continue
		var s := load(SYSTEMS[n]) as GDScript
		if s == null or not s.can_instantiate():
			_state[n] = "СЛОМАН"
			push_error("[Game] не открылся " + SYSTEMS[n])
			continue
		var node: Node = s.new()
		node.name = n.capitalize()
		if "game" in node:
			node.game = self
		_systems[n] = node
		_state[n] = "ok"
	if sys("save"): # раньше всех: где появиться игроку, зависит от сохранения
		sys("save").open()
	var city: City = sys("city")
	if quality == "phone":
		city.far = 230.0
		city.mid = 80.0
		city.near = 30.0
		city.solid = 60.0
		city.dfar = 200.0
		city.dmid = 100.0
		city.dnear = 45.0
		city.dout = 50.0
	if sys("player") == null: # пока персонажа нет, город грузится вокруг пустой точки
		_focus = Node3D.new()
		add_child(_focus)
		_focus.position = spawn_point()
		var cam := Camera3D.new()
		cam.far = 1500
		_focus.add_child(cam)
		cam.position = Vector3(0, 3, 8)
	city.target = focus()
	city.ready_around.connect(_on_city, CONNECT_ONE_SHOT)
	for n: String in _systems:
		add_child(_systems[n])
	for n: String in _systems:
		if _systems[n].has_method("start"):
			_systems[n].start()


func _on_city() -> void:
	is_ready = true
	started.emit()


## система по имени или null
func sys(n: String) -> Node:
	return _systems.get(n)


## вокруг кого живёт мир: персонаж или его машина. Меняет enter.gd
func focus() -> Node3D:
	return _focus if _focus else sys("player") as Node3D


func set_focus(node: Node3D) -> void:
	_focus = node
	sys("city").target = node


func spawn_point() -> Vector3:
	if spawn_override != Vector3.INF:
		return spawn_override
	var first := _first_place()
	return SPAWN if first.is_empty() else Vector3(first.x, first.y, first.z) * U.STUD + Vector3.UP


func spawn_yaw() -> float:
	return _first_place().get("yaw", 0.0) if spawn_override == Vector3.INF else 0.0


## тротуар у такси главы 1 (story_places.json, spawn); {}: глава пройдена, снимок или тест
func _first_place() -> Dictionary:
	var save := sys("save")
	if testing or save == null:
		return {}
	var mission: Variant = save.data.get("missions", {}).get(FIRST)
	if mission is Dictionary and mission.get("done") == true:
		return {}
	if _first.is_empty():
		var all: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/story_places.json"))
		_first = all.get("spawn", {}) if all is Dictionary else {}
	return _first


func report() -> String:
	return ", ".join(_state.keys().map(func(k: String) -> String: return k + "=" + _state[k]))
