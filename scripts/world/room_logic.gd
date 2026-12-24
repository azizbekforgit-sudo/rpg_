class_name RoomLogic
## Чистые правила заведений: перенос shared/Rooms/RoomLogic.luau. Расстояния здесь в studs, как в старом коде.

const HALF := { # половина ширины (x) и глубины (z) вместе с крыльцом, вход = +Z
	"FoodShop": Vector2(28, 22), "Cafe": Vector2(25, 20), "Laundry": Vector2(25, 18), "CarWash": Vector2(26, 43),
	"CarShowroom": Vector2(45, 31), "Mansion": Vector2(58, 75), "NewYearSquare": Vector2(46, 48),
	"Farhod": Vector2(180, 230), "SportPalace": Vector2(139, 165), "SportSquare": Vector2(443, 233), "Tsum": Vector2(276, 90),
}
const INNER := { # внутренняя половина стен: что доходит до неё, видно снаружи
	"FoodShop": Vector2(27, 21), "Cafe": Vector2(24, 19), "Laundry": Vector2(24, 17), "CarWash": Vector2(23.4, 38),
	"CarShowroom": Vector2(44, 30), "Mansion": Vector2(42, 28),
	"Farhod": Vector2(148, 76), "SportPalace": Vector2(118, 105), "SportSquare": Vector2.ZERO, "Tsum": Vector2(268, 78),
}
const WALLS := { ## где человек «внутри» (at): только стены, без крыльца и площади; ZERO = внутри не бывает
	"Farhod": Vector2(148, 78), "SportPalace": Vector2(118, 108), "SportSquare": Vector2.ZERO, "Tsum": Vector2(268, 82),
}
const OPEN := ["Plaza", "Wing"] ## группы под открытым небом: стоят всегда
const M := 1.0 / 0.28 ## studs в метре, как в старом коде
const SLEEP := 60.0 * M
const FURNISH_NEAR := 80.0 * M
const FURNISH_FAR := 135.0 * M
const LIGHTS := 4
const LIGHTS_BY := {"Mansion": 16, "NewYearSquare": 16, "Farhod": 6, "SportPalace": 8, "Tsum": 6}
const GOODS := {
	"Coffee": {name = "Кофе", price = 15000, heal = 10},
	"Juice": {name = "Сок", price = 15000, heal = 10},
	"Cake": {name = "Торт", price = 30000, heal = 20},
	"Tea": {name = "Чай", price = 10000, heal = 8},
	"Novvot": {name = "Новвот", price = 15000, heal = 10},
}
const PRODUCT := 20000
const PRODUCT_HEAL := 15
const BASKET := 10
const PEOPLE_NEAR := 90.0 * M
const PEOPLE_FAR := 130.0 * M
const PEOPLE_MAX := 12
const WASH_PRICE := 40000
const WASH_STATIONS := 3
const SHAPES := {"B": "Block", "C": "Cylinder", "S": "Sphere", "W": "Wedge"}


## "Bpn" -> [форма, буква материала, твёрдая ли]
static func kind(code: String) -> Array:
	return [SHAPES[code.substr(0, 1)], code.substr(1, 1), code.substr(2, 1) != "n"]


## расстояние по земле от точки до стен, 0 внутри. place: {kind, x, z, yaw} в studs и градусах
static func gap(place: Dictionary, x: float, z: float, sizes := HALF) -> float:
	var half: Vector2
	if place.has("half"): # новые места города: размер лежит в places.json
		half = Vector2(place.half[0], place.half[1])
	elif sizes.has(place.kind):
		half = sizes[place.kind]
	else:
		return INF
	var a := deg_to_rad(float(place.yaw))
	var dx := x - float(place.x)
	var dz := z - float(place.z)
	var lx := dx * cos(a) - dz * sin(a)
	var lz := dx * sin(a) + dz * cos(a)
	return Vector2(maxf(absf(lx) - half.x, 0), maxf(absf(lz) - half.y, 0)).length()


## кому держать людей: list = [{id, dist, size, have}], ближние первые, всего не больше PEOPLE_MAX
static func choose(list: Array) -> Dictionary:
	var order := list.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dist < b.dist)
	var keep := {}
	var total := 0
	for item: Dictionary in order:
		var reach := PEOPLE_FAR if item.have else PEOPLE_NEAR
		if item.dist <= reach and total + int(item.size) <= PEOPLE_MAX:
			keep[item.id] = true
			total += int(item.size)
	return keep


## коробка (стоит всегда) или начинка (только вблизи). d = деталь из данных
static func shell(place_kind: String, group: String, d: Array) -> bool:
	var sx := float(d[0])
	var sy := float(d[1])
	var sz := float(d[2])
	if place_kind == "NewYearSquare": # под открытым небом: издали видно крупное и высокое
		var biggest := maxf(sx, maxf(sy, sz))
		var middle := sx + sy + sz - biggest - minf(sx, minf(sy, sz))
		var portal := absf(float(d[5]) - 41) <= 4 and biggest >= 1.5 and middle >= 1
		var mass := middle >= 2.5 and float(d[4]) + sy / 2 >= 3
		var pine := int(d[6]) >= 20 and int(d[6]) <= 23 and biggest >= 1
		var stall := absf(absf(float(d[3])) - 28) <= 7 and absf(float(d[5]) + 13) <= 7 and float(d[4]) >= 6.5 and biggest >= 2
		return group == "Star" or group == "Room" and (middle >= 5 or float(d[4]) >= 22 or portal or mass or pine or stall)
	if group == "Roof" or (group.begins_with("Door") and group.length() == 5) or group.begins_with("FrontDoor"):
		return true
	elif group in OPEN:
		return true
	elif group != "Room" and not (place_kind == "Mansion" and group == "Upper"):
		return false
	var inner: Vector2 = INNER[place_kind]
	var big := (sx >= 10 and sy >= 10) or (sx >= 10 and sz >= 10) or (sy >= 10 and sz >= 10)
	return big or absf(float(d[3])) + sx / 2 > inner.x + 0.05 or absf(float(d[5])) + sz / 2 > inner.y + 0.05


static func take(baskets: Dictionary, player: Variant) -> int:
	baskets[player] = mini(int(baskets.get(player, 0)) + 1, BASKET)
	return baskets[player]


## ["empty" | "paid" | "poor", цена]. spend(player, price) -> bool
static func pay(baskets: Dictionary, player: Variant, spend: Callable) -> Array:
	var count := int(baskets.get(player, 0))
	if count == 0:
		return ["empty", 0]
	var price := count * PRODUCT
	baskets.erase(player) # до оплаты: второе нажатие не спишет ещё раз
	if spend.call(player, price):
		return ["paid", price]
	baskets[player] = count
	return ["poor", price]


static func reach(distance: float, activation: float) -> bool:
	return distance <= activation + 4


## "clean" (вмятин нет) | "fixed" | "poor"
static func wash(dents: int, spend: Callable) -> String:
	if dents == 0:
		return "clean"
	return "fixed" if spend.call() else "poor"


## seen = что проехала машина; true ровно один раз, когда набралось
static func wash_step(seen: Dictionary, station: String) -> bool:
	seen[station] = true
	if seen.has("done"):
		return false
	if seen.size() < WASH_STATIONS:
		return false
	seen["done"] = true
	return true


## id места, внутри которого точка (studs), или ""
static func at(places: Array, x: float, y: float, z: float) -> String:
	for place: Dictionary in places:
		var sizes: Dictionary = WALLS if WALLS.has(place.kind) else HALF
		if place.has("half") or sizes.get(place.kind) == Vector2.ZERO: # парк и площади не «внутри»
			continue
		if y > float(place.y) - 2 and y < float(place.y) + 22 and gap(place, x, z, sizes) == 0.0:
			return place.id
	return ""
