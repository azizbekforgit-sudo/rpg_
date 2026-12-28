class_name ShopBuyer
extends ShopWalker
## Покупатель: список, тележка, полки, касса, дом. Берёт тем же ShopCart, что герой, вещь правда пропадает с полки.
## Шаги (job): cart, next, lane, step, look, take, put, back, till, home, out. Каждому есть предел времени, застрять нельзя.

const GRAB := [0.5, 1.1] ## с: рука дошла, клип take_* кончился
const DROP := {cart = [0.45, 0.7], basket = [0.32, 0.6]}
const LOOK := [0.8, 2.5] ## с: рассматривает
const CHOOSE := 0.22 ## доля полок, где говорит
const TOSS := 0.12 ## доля: взял и положил обратно
const POOR := 1.0 / 12.0
const TILL_WAIT := 150.0 ## с без движения у кассы: уходит

## что берут. list: из чего выбирает, must: что обязательно, count: сколько названий, money: тысяч сум
const KINDS := {
	student = {cart = "basket", count = [2, 4], money = [60, 160], must = ["chips", "kola"], list = ["chips2", "limonad", "pechenye", "muzqaymoq", "pista", "somsa", "shokolad"]},
	granny = {cart = "basket", count = [3, 5], money = [90, 220], must = ["non", "sut", "konfet"], list = ["qatiq", "choy_k", "tuxum", "pechenye", "sovun", "patir"]},
	dad = {cart = "cart", count = [5, 8], money = [350, 800], must = ["gosht", "guruch", "piyoz", "sabzi"], list = ["yog", "noxat", "non", "kartoshka", "pomidor", "kola", "choy_q", "tarvuz"]},
	mom = {cart = "cart", count = [4, 9], money = [300, 700], must = ["olma", "mandarin", "poroshok"], list = ["banan", "yogurt", "tovuq", "bodring", "pomidor", "sut", "tuxum", "makaron", "shampun", "qogoz", "sharbat", "pishloq"]},
}

var kind := "mom"
var job := "cart"
var list: Array = [] ## [{id, n}]
var money := 0
var who := {} ## запись для кассы
var run := -1
var lane := Vector3.ZERO ## точка прохода напротив полки, здесь ждёт тележка
var scared := false
var bought := false ## несёт пакет
var stage := "" ## последнее слово кассы
var _t := 0.0
var _done := false ## событие клипа уже сделано
var _toss := false
var _left := 0 ## сколько ещё взять с этой полки
var _item: Node3D = null
var _got := {} ## что взял: {id, from}
var _spot := Vector3.INF
var _quiet := 0.0
var _poor := false


static func kind_of(model: int, role: String) -> String:
	if role == "student":
		return "student"
	if role == "pensioner":
		return "granny"
	return "mom" if ShopTalk.Sounds.sex(model) == "f" else "dad"


## список на 2–9 названий: сначала обязательное, потом что захочется
static func make_list(kind_: String, known: Dictionary) -> Array:
	var k: Dictionary = KINDS[kind_]
	var most := randi_range(k.count[0], k.count[1])
	var extra: Array = k.list.duplicate()
	extra.shuffle()
	var out := []
	for g: String in k.must + extra:
		if out.size() < most and known.has(g):
			out.append({id = g, n = 2 if randf() < 0.25 else 1})
	return out


func setup(owner_: Node, npc_id: int, kind_: String) -> void:
	folk = owner_
	id = npc_id
	kind = kind_
	list = make_list(kind, folk.shop.data.goods)
	money = randi_range(KINDS[kind].money[0], KINDS[kind].money[1]) * 1000
	_poor = randf() < POOR
	_begin("cart")


func _begin(next: String) -> void:
	job = next
	_t = 0.0
	_done = false
	var n: Variant = npc()
	if n == null:
		return
	match job:
		"cart":
			go(folk.route(n.base, folk.cart_place(KINDS[kind].cart)))
		"lane":
			go(folk.route(n.base, lane))
		"step":
			if cart and cart.kind == "cart": # тележка ждёт в проходе, корзинка остаётся на руке
				pushing = false
				pose("")
				hands(null)
				cart.release()
			go([folk.stand(run)])
		"back":
			go([lane])
		"home":
			go(folk.route(n.base, folk.return_place()) if cart else folk.route(n.base, folk.street()))
		"out":
			go(folk.route(n.base, folk.street()))


# ---------- ход ----------

## false: больше не покупатель
func tick(dt: float) -> bool:
	var n: Variant = npc()
	if n == null:
		drop_all()
		return false
	if n.hp <= 0 or n.state == "Down":
		drop_all()
		n.keep = false # дальше его дело с медиками
		return false
	if n.state != "Walk":
		return _upset(n, dt)
	if scared: # отошёл от испуга: домой без покупок
		scared = false
		_begin("out")
	_t += dt
	match job:
		"cart": _cart(dt)
		"next": _next(n)
		"lane":
			if arrived(dt):
				_begin("step")
		"step":
			if arrived(dt):
				_begin("look")
				_shelf()
		"look": _look()
		"take": _take()
		"put": _put()
		"back":
			if arrived(dt):
				pushing = cart != null
				_begin("next")
		"till": _till(n, dt)
		"home": _home(dt)
		"out":
			if arrived(dt):
				folk.release(id)
				return false
	if cart and pushing and job not in ["take", "put"] and not beside():
		pose("push_cart" if cart.kind == "cart" else "carry_basket")
		hands(cart if cart.kind == "cart" else null)
	return true


## не до покупок: испуг, драка, разговор
func _upset(n: Variant, dt: float) -> bool:
	if n.state in SCARY and not scared:
		scared = true
		drop_all()
		still()
	if scared and n.state == "Flee":
		if at(folk.street(), 2.0) or not folk.shop.inside(n.pos) and flat(n.pos, folk.street()) < 6.0:
			folk.release(id, true)
			return false
		if not folk.people.moving(id) or walk_t == 0.0: # бежит к выходу, а не сквозь стены
			points = folk.route(n.base, folk.street())
			folk.people.move_to(id, points, folk.brain.run_speed(n) if folk.brain else 4.2)
		walk_t += dt
	return true


## всё, что держал: тележка остаётся в зале, касса забывает
func drop_all() -> void:
	folk.free_stand(id)
	if not who.is_empty():
		if folk.till():
			folk.till().leave(who)
		who = {}
	_let_go()
	if is_instance_valid(cart):
		cart.release()
		folk.litter(cart)
		cart = null
	pushing = false
	walk_t = 0.0


func _let_go() -> void:
	var clips: Node = folk.clips()
	var sk := skeleton()
	if clips and sk and clips.has_method("let_go"):
		clips.let_go(sk)
	if is_instance_valid(_item):
		_item.queue_free()
	_item = null
	if not _got.is_empty() and run >= 0: # не донёс: вещь снова на полке
		folk.shop.put_back(run)
	_got = {}


# ---------- тележка ----------

func _cart(dt: float) -> void:
	if not points.is_empty():
		if arrived(dt):
			_t = 0.0
			act("take_mid" if KINDS[kind].cart == "cart" else "take_low")
		return
	if _t < 0.6:
		return
	cart = folk.lend(KINDS[kind].cart)
	if cart == null: # всё разобрали
		_begin("out")
		return
	pushing = true
	folk.talk.sound("cart_take", cart.global_position, 0.6)
	_begin("next")


# ---------- полки ----------

func _next(n: Variant) -> void:
	if list.is_empty() or cart == null or cart.room() <= 0 or not folk.open():
		_to_till()
		return
	var got: Dictionary = folk.find_run(list, n.base, id)
	if got.is_empty(): # все полки заняты другими: подождёт
		if _t > 6.0:
			list.pop_front()
			_t = 0.0
		return
	if got.has("none"): # товара нет нигде: ворчит и берёт похожий
		var gone: Dictionary = list.pop_at(got.none)
		folk.talk.say(id, "s_none")
		var other: String = folk.similar(gone.id)
		if other != "":
			list.push_front({id = other, n = 1, last = true})
		return
	var want: Dictionary = list.pop_at(got.at)
	run = got.run
	_left = want.n
	lane = folk.lane_point(run)
	folk.take_stand(id, run)
	_begin("lane")


## стоит у полки: повернуться и решить
func _shelf() -> void:
	var item: Vector3 = folk.item_place(run)
	turn(item - npc().pos)
	folk.people.look_at_point(id, item)
	_toss = randf() < TOSS
	_quiet = randf_range(LOOK[0], LOOK[1])
	if randf() < CHOOSE:
		folk.talk.say(id, "s_choose")


func _look() -> void:
	if _t < _quiet:
		return
	if folk.shop.left(run) <= 0: # разобрали, пока шёл
		_leave_shelf()
		return
	_grab()


func _grab() -> void:
	_begin("take")
	act("take_" + str(folk.shop.data.runs[run].tier), folk.item_place(run))


func _take() -> void:
	if not _done and _t >= GRAB[0]:
		_done = true
		_got = folk.shop.take(run)
		if _got.is_empty():
			_leave_shelf()
			return
		_item = folk.in_hand(self, _got)
		folk.talk.sound("take", _got.from.origin, 0.5)
	if _t < GRAB[1]:
		return
	if _toss: # повертел и положил обратно
		_toss = false
		_let_go()
		_quiet = 0.6
		_begin("look")
		return
	_begin("put")
	if cart.kind == "cart":
		turn(cart.global_position - npc().pos)
	act("to_cart" if cart.kind == "cart" else "to_basket")


func _put() -> void:
	var time: Array = DROP[cart.kind]
	if not _done and _t >= time[0]:
		_done = true
		var from: Transform3D = _item.global_transform if is_instance_valid(_item) else _got.from
		cart.add(_got.id, run, from)
		_got = {}
		_let_go()
		folk.talk.sound("put", cart.global_position, 0.4)
	if _t < time[1]:
		return
	_left -= 1
	if _left > 0 and cart.room() > 0 and folk.shop.left(run) > 0:
		_shelf()
		_toss = false
		_grab()
	else:
		_leave_shelf()


func _leave_shelf() -> void:
	folk.people.look_at_point(id, null)
	folk.free_stand(id)
	still()
	run = -1
	_begin("back")


# ---------- касса ----------

func _to_till() -> void:
	if cart == null or cart.items.is_empty():
		_begin("home")
		return
	if _poor:
		money = int(folk.cost(cart) * 0.75)
	else:
		money = maxi(money, folk.cost(cart)) # считал в уме, лишнего не набрал
	who = {kind = "npc", id = id, cart = cart, money = money}
	stage = ""
	_spot = Vector3.INF
	_begin("till")
	if folk.till():
		folk.till().join(who)
	else: # кассы ещё нет: просто оставляет покупки
		_give_up()


func _give_up() -> void:
	if folk.till():
		folk.till().leave(who)
	who = {}
	folk.empty(cart)
	_begin("home")


func _till(n: Variant, dt: float) -> void:
	if stage == "done":
		who = {}
		pushing = cart != null
		_begin("home")
		return
	if _t > TILL_WAIT:
		_give_up()
		return
	if stage == "" and folk.till().bill(who).is_empty(): # все кассы были закрыты: пробует снова
		folk.till().join(who)
		return
	var spot: Vector3 = folk.till().spot(who)
	if not _spot.is_finite() or flat(spot, _spot) > 0.15:
		_spot = spot
		_t = 0.0
		go([spot] if flat(n.base, spot) < 3.5 else folk.route(n.base, spot))
	if arrived(dt):
		var served := stage != ""
		if not at(_spot, 0.5): # вышло время пути: ещё раз
			go(folk.route(n.base, _spot))
			return
		pushing = cart != null and (not served or cart.kind == "basket")
		turn(folk.shop_dir(Vector3.RIGHT if served else Vector3.BACK))
		if not served and _t > 14.0 and randf() < dt * 0.03:
			folk.talk.say(id, "s_queue")


## от кассы: ShopTill.step
func heard(what: String) -> void:
	if stage == "": # руки с тележки: дальше ими двигает касса
		pose("")
		hands(null)
		if cart and cart.kind == "cart":
			cart.release()
	if what == "pack":
		bought = true
	stage = what
	_t = 0.0


## у ленты тележка стоит рядом вдоль прохода, а не в ленте
func beside() -> bool:
	return job == "till" and stage != ""


# ---------- домой ----------

func _home(dt: float) -> void:
	if not arrived(dt):
		return
	if cart:
		folk.empty(cart)
		folk.give_back(cart)
		cart = null
		pushing = false
		still()
		if bought:
			pose("carry_bag")
	_begin("out")
