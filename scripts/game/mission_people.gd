extends Node
## Люди у построек миссий: продавцы за лотками, диктор в радио, гости свадьбы. Появляются, когда игрок рядом, и пропадают вдали.
## У лотка по E можно купить то, что написано на вывеске. Ставит story.gd, сами постройки в mission_props.gd.

const Props := preload("res://scripts/game/mission_props.gd")
const Words := preload("res://scripts/game/words.gd")
const CrewLogic := preload("res://scripts/game/crew_logic.gd")
const NEAR := 90.0 ## м: отсюда люди уже стоят
const FAR := 130.0 ## м: дальше их нет
const REACH := 2.4 ## м до прилавка: можно купить
const HELD := 60.0 ## с: букет и подарок в руке
const PASS := 1.1 ## с: вещь летит из рук в руки
## у постройки: [вид человека из people.json, x, z, куда смотрит x, z (метры в осях постройки), занятие]
const FOLK := {
	"flowers": [["gul_sotuvchi", 0.0, 1.0, 0.0, -3.0, ""]],
	"cakes": [["Chef Antonio", 0.0, 1.0, 0.0, -3.0, ""]],
	"gifts": [["Shopkeeper Marie", 0.0, 1.0, 0.0, -3.0, ""]],
	"osh": [["osh_paz", 0.0, 1.0, 0.0, -3.0, "arrange"]],
	"radio": [["ofis_xodimi", -1.7, 0.1, -1.7, -3.0, "sit"]],
	"wedding": [
		["kuyov", -0.5, 2.1, -0.5, -4.0, ""], ["kelin", 0.5, 2.1, 0.5, -4.0, ""],
		["Hassan", -3.4, 2.0, -3.4, -4.0, "sit"], ["atlas_buvi", -2.5, 2.0, -2.5, -4.0, "sit"], ["Gus", -1.6, 2.0, -1.6, -4.0, "sit"],
		["Beatrix", 1.6, 2.0, 1.6, -4.0, "sit"], ["Noah", 2.5, 2.0, 2.5, -4.0, "sit"], ["Hana", 3.4, 2.0, 3.4, -4.0, "sit"],
		["karnay_chi", -5.0, 0.6, 0.0, -1.0, "music"], ["doira_chi", -5.0, 1.7, 0.0, -1.0, "music"],
		["raqqosa", 3.6, -0.9, 0.0, 1.0, "clap"], ["talaba", 4.8, -0.3, 0.0, 1.0, "clap"], ["Isabella", 5.0, 0.9, 0.0, 1.0, "clap"]]}
## вещь: [название, цена, лечит]; плов по цене и силе из economy.ITEMS
const GOODS := {"flowers": ["букет", 20000, 0], "cakes": ["торт", 60000, 100], "gifts": ["подарок", 40000, 0]}
const LOOKS := {"flowers": "bouquet", "cakes": "cake", "gifts": "gift"} ## товар -> вещь из mission_props

var game: Game
var party := 0.0 ## с: сколько ещё гуляет свадьба после миссии
var feast := false ## миссия со свадьбой идёт
var _posts: Array = [] ## {kind, node, ids}
var _since := 0.0
var _held: Node3D ## что купил и несёт
var _held_for := 0.0
var _bags: Array = [] ## покупки миссии в машине


func add(kind: String, node: Node3D) -> void:
	if FOLK.has(kind):
		_posts.append({kind = kind, node = node, ids = []})


func _process(dt: float) -> void:
	party -= dt
	_held_for -= dt
	if _held and (_held_for <= 0.0 or game.sys("enter") and game.sys("enter").car_of_player()):
		_held.queue_free()
		_held = null
	_since += dt
	if _since < 0.5 or game == null or not game.is_ready or game.focus() == null:
		return
	_since = 0.0
	var me := game.focus().global_position
	for p: Dictionary in _posts:
		var far: float = p.node.global_position.distance_to(me)
		var wanted: bool = p.kind != "wedding" or feast or party > 0.0
		if p.ids.is_empty() and wanted and far < NEAR:
			_open(p)
		elif not p.ids.is_empty() and (far > FAR or not wanted):
			_shut(p, far > FAR)


func _open(p: Dictionary) -> void:
	var people := game.sys("people")
	var brain := game.sys("brain")
	if people == null:
		return
	PersonMesh.data(1)
	for f: Array in FOLK[p.kind]:
		var at: Vector3 = _ground(p.node.to_global(Vector3(f[1], 0, f[2])))
		var id: int = people.spawn(CrewLogic.model_id(PersonMesh.people, f[0]), at, {keep = true, story = true, safe = true})
		if id == 0:
			continue
		if brain:
			brain.hold(id)
		people.face(id, p.node.to_global(Vector3(f[3], 0, f[4])))
		people.play(id, f[5])
		p.ids.append(id)


## ушли: вдали сразу, на виду расходятся пешком, дальше обычные прохожие
func _shut(p: Dictionary, now: bool) -> void:
	for id: int in p.ids:
		if now:
			if game.sys("brain"):
				game.sys("brain").release(id)
			game.sys("people").despawn(id)
		else:
			let_go(game, id)
	p.ids = []


## человек миссии снова живёт сам; пропадёт он, как все прохожие, когда никто не видит
static func let_go(game_: Game, id: int) -> void:
	var people := game_.sys("people")
	var npc: Variant = people.get_npc(id) if people else null
	if npc == null:
		return
	people.play(id, "")
	people.look_at_point(id)
	npc.life = {}
	npc.story = false
	npc.keep = false
	if game_.sys("brain"):
		game_.sys("brain").release(id)


func _ground(at: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 3.0, Layers.CITY)
	var hit: Dictionary = get_viewport().find_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else at


# ---------- покупка ----------

static func goods(kind: String) -> Array:
	if kind != "osh":
		return GOODS.get(kind, [])
	var plov: Dictionary = preload("res://scripts/game/economy.gd").shop_item("plov")
	return ["плов", plov.price, plov.heal]


func ask(pos: Vector3) -> Dictionary:
	for p: Dictionary in _posts:
		var what := goods(p.kind)
		if what.is_empty() or p.ids.is_empty():
			continue
		var at: Vector3 = p.node.to_global(Vector3(0, 0, -1.3))
		var d := Vector2(pos.x - at.x, pos.z - at.z).length()
		if d < REACH and absf(pos.y - at.y) < 2.5:
			return {dist = d, at = at, text = Words.f("купить %s · %s сум", [Words.t(what[0]), game.sys("economy").format_sum(what[1])]), call = _buy.bind(p, what)}
	return {}


func _buy(p: Dictionary, what: Array) -> void:
	var hud := game.sys("hud")
	var player: Node3D = game.sys("player")
	if not game.sys("economy").spend(what[1], "shop"):
		if hud:
			hud.toast(Words.t("Не хватает денег"))
		return
	if what[2] > 0:
		player.heal(what[2])
	else:
		_take(Props.build(LOOKS[p.kind], "", str(randi() % 3)), player)
	_serve(p)
	if hud:
		hud.toast(Words.f("%s куплено", [Words.t(what[0])]))


func _serve(p: Dictionary) -> void:
	if not p.ids.is_empty():
		game.sys("people").play(p.ids[0], "pull") # протянул через прилавок


## купленное в правой руке героя
func _take(node: Node3D, player: Node3D) -> void:
	if _held:
		_held.queue_free()
	var hand := BoneAttachment3D.new()
	hand.bone_name = "RightWrist"
	player.person.add_child(hand)
	hand.add_child(node)
	node.scale = Vector3.ONE / player.person.scale.x
	node.position = Vector3(0, -0.1, -0.5)
	_held = hand
	_held_for = HELD


## в миссии: продавец передаёт покупку в окно машины, дальше она едет в салоне. pick: какой из трёх вариантов выбрали
func give(kind: String, pick: int, car: Node3D) -> void:
	var best := {}
	for p: Dictionary in _posts:
		if p.kind == kind and (best.is_empty() or p.node.global_position.distance_to(car.global_position) < best.node.global_position.distance_to(car.global_position)):
			best = p
	if best.is_empty():
		return
	_serve(best)
	var node := Props.build(LOOKS[kind], "", str(pick))
	add_child(node)
	_bags.append(node)
	var from: Vector3 = best.node.to_global(Vector3(0, 1.3, 0.4))
	var seat: Vector3 = car.seats[car.seats.size() - 1].pos
	var inside := Vector3([-0.35, 0.0, 0.35][_bags.size() % 3], seat.y, seat.z)
	node.global_position = from
	var tween := node.create_tween()
	tween.tween_method(func(k: float) -> void:
		if is_instance_valid(car):
			node.global_position = from.lerp(car.to_global(inside), k) + Vector3.UP * sin(k * PI) * 0.5, 0.0, 1.0, PASS)
	tween.tween_callback(func() -> void:
		if is_instance_valid(car):
			node.reparent(car, false)
			node.transform = Transform3D(Basis(), inside))


## покупки из машины убраны: их показывает финальная сценка или миссия кончилась
func clear_bags() -> void:
	for node: Variant in _bags:
		if is_instance_valid(node):
			node.queue_free()
	_bags = []
