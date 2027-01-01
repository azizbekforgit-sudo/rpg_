class_name ShopBag
extends Node
## Пакет игрока: в правой руке или в своей машине. E: список еды. Живёт в сохранении, ключ shop_bag {hand: [код], car: [код]}.

const KEY := "shop_bag"
# ===== что можно крутить =====
const MOST := 40 ## вещей в одном пакете
const FOODS := 3 ## строк еды на странице
const TRUNK := 1.5 ## м до багажника
const EAT_TIME := 1.6
const FAR := 50.0 ## расстояние подсказки пакета: любая другая подсказка важнее
const BY_CAR := 6.0 ## м: «Пакет» предлагаем только рядом со своей машиной или домом
const BY_HOME := 12.0
const LOOK := 0.2 ## с между проверками руки
const REST := 0.6 ## с после чужого движения рука снова держит пакет
# ==============================

var shop: Node
var game: Game
var till: ShopTill
var _own := {hand = [], car = []} ## пока нет сохранения
var _hand: BoneAttachment3D
var _open := false
var _page := 0
var _eat := 0.0
var _wait := 0.0
var _again := -1.0


## что бы ни лежало в сохранении: два списка известных товаров
static func clean(raw: Variant, goods: Dictionary) -> Dictionary:
	var out := {hand = [], car = []}
	if raw is Dictionary:
		for place: String in out:
			var list: Variant = raw.get(place)
			if list is Array:
				for id: Variant in list:
					if id is String and goods.has(id) and out[place].size() < MOST:
						out[place].append(id)
	return out


## готовая еда: [[код, сколько, прибавка]], сытная первой
static func foods(list: Array, goods: Dictionary) -> Array:
	var count := {}
	for id: String in list:
		if int(goods[id].get("heal", 0)) > 0:
			count[id] = count.get(id, 0) + 1
	var out := count.keys().map(func(id: String) -> Array: return [id, count[id], int(goods[id].heal)])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2] if a[2] != b[2] else a[0] < b[0])
	return out


func _ready() -> void:
	var save := game.sys("save") if game else null
	if save:
		save.store(KEY, clean(save.take(KEY), shop.data.goods))
	var clips: Variant = shop.get("clips")
	if clips and clips.has_signal("ended"):
		clips.ended.connect(_on_ended)


func _data() -> Dictionary:
	var save := game.sys("save") if game else null
	var got: Variant = save.take(KEY) if save else null
	return got if got is Dictionary and got.has("hand") and got.has("car") else _own


func items() -> Array:
	return _data().hand


func room() -> int:
	return MOST - items().size()


## оплаченное: [{id, run}]
func take(list: Array) -> void:
	for it: Dictionary in list:
		if room() > 0:
			items().append(it.id)
	_keep()


func _keep() -> void:
	var save := game.sys("save") if game else null
	if save:
		save.store(KEY, _data())
		if not game.testing:
			save.flush()


# ---------- рука ----------

func _on_ended(sk: Skeleton3D, clip: String) -> void:
	var player := game.sys("player") if game else null
	if player and sk == player.person and clip != "carry_bag":
		_again = REST


func _armed() -> bool:
	var combat := game.sys("combat")
	return combat != null and combat.weapons != null and combat.weapons.armed


func _process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	var player := game.sys("player")
	if player == null:
		return
	if _eat > 0.0:
		_eat -= dt
		if _eat <= 0.0:
			_mouth(null)
	if _open:
		_menu(player)
	if _again > 0.0:
		_again -= dt
		if _again <= 0.0:
			_arm(player)
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = LOOK
	var want: bool = not items().is_empty() and not player.seated() and player.hp > 0 and not _armed() and _eat <= 0.0
	if want == is_instance_valid(_hand):
		return
	if want:
		var mesh: Mesh = shop.part("bag") if shop.has_method("part") else null
		if mesh:
			_hand = ShopTill.hang(player.person, mesh)
			_arm(player)
	else:
		_hand.queue_free()
		_hand = null
		if shop.get("clips") and _free_hands():
			shop.clips.stop(player.person)


## руки не заняты тележкой, корзинкой и вещами
func _free_hands() -> bool:
	var hero: Variant = shop.get("hero")
	return hero == null or hero.get("cart") == null


func _arm(player: Node) -> void:
	if is_instance_valid(_hand) and shop.get("clips") and _free_hands() and till.hero_bill().is_empty():
		shop.clips.play(player.person, "carry_bag")


# ---------- еда ----------

func open() -> void:
	_open = true
	_page = 0


func _close() -> void:
	_open = false
	var hud := game.sys("hud")
	if hud:
		hud.choose_off(self)


func _menu(player: Node) -> void:
	var hud := game.sys("hud")
	if hud == null or items().is_empty() or player.seated() or player.hp <= 0 or not till.hero_bill().is_empty():
		_close()
		return
	var rows := _rows()
	var head := ShopWords.t("bag_head", [items().size()])
	if foods(items(), shop.data.goods).is_empty():
		head += ". " + ShopWords.t("bag_no_food")
	hud.choose(self, head, rows.map(func(r: Array) -> String: return r[0]), pick)


## [[надпись, код еды | "more" | "close"]]
func _rows() -> Array:
	var goods: Dictionary = shop.data.goods
	var list := foods(items(), goods)
	if _page * FOODS >= list.size():
		_page = 0
	var out := list.slice(_page * FOODS, (_page + 1) * FOODS).map(func(f: Array) -> Array:
		return [ShopWords.t("bag_eat", [ShopWords.goods(goods[f[0]]), f[1], f[2]]), f[0]])
	if list.size() > FOODS:
		out.append([ShopWords.t("bag_more"), "more"])
	out.append([ShopWords.t("bag_close"), "close"])
	return out


func pick(i: int) -> void:
	var rows := _rows()
	if i >= rows.size():
		return
	match rows[i][1]:
		"more":
			_page += 1
		"close":
			_close()
		_:
			eat(rows[i][1])


func eat(id: String) -> bool:
	var player := game.sys("player")
	if _eat > 0.0 or not items().has(id) or player == null or player.hp <= 0:
		return false
	if player.hp >= FightModel.HP:
		_toast(ShopWords.t("not_hungry"))
		return false
	items().erase(id)
	player.heal(float(shop.data.goods[id].heal))
	_eat = EAT_TIME
	_mouth(shop.mesh(id) if shop.has_method("mesh") else null)
	_toast(ShopWords.t("ate", [ShopWords.goods(shop.data.goods[id])]))
	_keep()
	return true


## еда у рта: руки общие со скамейками (things.gd)
func _mouth(mesh: Mesh) -> void:
	var things := game.sys("things")
	if things == null or things.hands == null:
		return
	if mesh == null:
		things.hands.drop()
		return
	if is_instance_valid(_hand):
		_hand.queue_free()
		_hand = null
	if shop.get("clips") and _free_hands():
		shop.clips.stop(game.sys("player").person)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	things.hands.bite(node)


func _toast(text: String) -> void:
	var hud := game.sys("hud") if game else null
	if hud:
		hud.toast(text)


# ---------- своя машина ----------

func ask(pos: Vector3) -> Dictionary:
	var kept: Array = _data().car
	if not items().is_empty() or not kept.is_empty():
		var garage := game.sys("garage")
		var car: Car = garage.car() if garage else null
		if is_instance_valid(car) and car.is_inside_tree():
			var trunk := car.to_global(Vector3(0, 0, car.half.z + 0.3))
			var far := Vector2(trunk.x - pos.x, trunk.z - pos.z).length()
			if far < TRUNK and absf(trunk.y - pos.y) < 2.0:
				var out := {dist = far * 0.4, at = trunk}
				if not items().is_empty():
					out.text = ShopWords.t("bag_put_car")
					out.call = move.bind("hand", "car")
				else:
					out.text = ShopWords.t("bag_get_car", [kept.size()])
					out.call = move.bind("car", "hand")
				return out
	if items().is_empty() or _open or _eat > 0.0 or not till.hero_bill().is_empty() or not _at_home(pos):
		return {}
	return {dist = FAR, text = ShopWords.t("bag_open", [items().size()]), call = open}


## рядом своя машина или дом
func _at_home(pos: Vector3) -> bool:
	var garage := game.sys("garage")
	var car: Car = garage.car() if garage else null
	if is_instance_valid(car) and car.is_inside_tree() and car.global_position.distance_to(pos) < BY_CAR:
		return true
	var economy := game.sys("economy")
	return economy != null and economy.home_spot() != Vector3.INF and economy.home_spot().distance_to(pos) < BY_HOME


func move(from: String, to: String) -> void:
	var d := _data()
	if d[from].size() + d[to].size() > MOST:
		_toast(ShopWords.t("bag_full"))
		return
	d[to].append_array(d[from])
	d[from] = []
	_close()
	if to == "car":
		_toast(ShopWords.t("bag_kept"))
	_keep()
