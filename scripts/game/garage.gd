extends Node
## Гараж: какие машины у игрока, их цвет, гудок и улучшения. Всё лежит в сохранении, ключ garage.
## На улице стоит одна своя машина: story.own. Угнанную сюда не поставить.
## Покупает и берёт деньги car_shop.gd. Место машины на улице выбирают он и story.gd.

const PARTS := ["engine", "brakes", "tyres"]
const MOST := 3 ## ступеней у каждого улучшения

var game: Game
var list: Array: ## [{kind, color: "" заводской, horn, up: {engine, brakes, tyres}}]
	get:
		return _data().list
var now: int: ## номер текущей
	get:
		return _data().now

var _own := {} ## пока нет save


# ---------- чистые функции ----------

static func record(kind: String, color := "") -> Dictionary:
	return {kind = kind, color = color, horn = 0, up = {engine = 0, brakes = 0, tyres = 0}, health = 100}


static func _int(x: Variant, most: int) -> int:
	return clampi(int(x), 0, most) if x is int or x is float else 0


## что бы ни лежало в файле, получится гараж хотя бы со старым такси
static func clean(raw: Variant) -> Dictionary:
	var out := []
	var from: Variant = raw.get("list") if raw is Dictionary else null
	for one: Variant in (from if from is Array else []):
		if not one is Dictionary or not one.get("kind") in Car.KINDS:
			continue
		var color: Variant = one.get("color")
		var r := record(one.kind, color if color is String and Color.html_is_valid(color) else "")
		r.horn = _int(one.get("horn"), 99)
		r.health = _int(one.get("health", 100), 100)
		var up: Variant = one.get("up")
		if up is Dictionary:
			for part: String in PARTS:
				r.up[part] = _int(up.get(part), MOST)
		out.append(r)
	if out.is_empty():
		out.append(record("taxi"))
	return {list = out, now = _int(raw.get("now") if raw is Dictionary else 0, out.size() - 1)}


# ---------- гараж ----------

func start() -> void:
	var save := game.sys("save")
	if save:
		save.store("garage", clean(save.take("garage")))


func _data() -> Dictionary:
	var save := game.sys("save") if game else null
	var got: Variant = save.take("garage") if save else null
	if got is Dictionary and got.has("list"):
		return got
	if _own.is_empty():
		_own = clean(null)
	return _own


func _keep() -> void:
	var save := game.sys("save")
	if save:
		save.store("garage", _data())
		if not game.testing:
			save.flush()


## купленная ждёт в гараже, на улицу её выкатывает pick
func add(kind: String, color := "") -> int:
	list.append(record(kind, color))
	_keep()
	return list.size() - 1


## своя машина на улице или null
func car() -> Car:
	var story := game.sys("story")
	return story.own_car() as Car if story else null


## выкатить машину i в точку pos (м, на дороге). Прежняя уходит в гараж. null: идёт миссия или нет такой
func pick(i: int, pos: Vector3, yaw: float) -> Car:
	var story := game.sys("story")
	var cars := game.sys("cars")
	if i < 0 or i >= list.size() or story == null or cars == null or story.busy():
		return null
	var taxi := game.sys("taxi")
	if taxi:
		taxi.drop() # машину заказа меняют: заказа больше нет
	var old := car()
	var enter := game.sys("enter")
	if old and enter and enter.car_of_player() == old:
		enter.eject()
	if old and i == now: # та же самая: просто подогнать, поломки остаются
		old.place(Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, old.height, 0)))
		return old
	if old:
		list[now].health = ceili(old.health) # поломки остаются с машиной, гараж не чинит
		story.own = null
		cars.remove(old)
	_data().now = i
	story.own = make(pos, yaw)
	if int(list[i].get("health", 100)) < 100:
		story.own._set_health(float(list[i].health))
	_keep()
	return story.own


## текущая машина игрока, новая на улице. Хозяин места: story.own
func make(pos: Vector3, yaw: float) -> Car:
	return game.sys("cars").spawn(list[now].kind, pos, yaw, {})


## цвет, гудок и улучшения на машину. story.gd зовёт, когда машина становится своей
func dress(it: Car) -> void:
	var r: Dictionary = list[now]
	if it == null or it.kind != r.kind:
		return
	if r.color != "":
		it.paint(Color.html(r.color))
	it.set_horn(r.horn)
	for part: String in PARTS:
		it.set_upgrade(part, r.up[part])


func level(part: String) -> int:
	return list[now].up.get(part, 0)


## следующая ступень текущей машины; false: выше некуда
func upgrade(part: String) -> bool:
	if not part in PARTS or level(part) >= MOST:
		return false
	list[now].up[part] = level(part) + 1
	_dress_own()
	return true


func paint(color: String) -> void:
	list[now].color = color
	_dress_own()


func set_horn(n: int) -> void:
	list[now].horn = maxi(0, n)
	_dress_own()


func _dress_own() -> void:
	dress(car())
	_keep()
