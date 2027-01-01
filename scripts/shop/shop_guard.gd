class_name ShopGuard
extends Node
## Не заплатил: прошёл за кассы с неоплаченным, звенит тревога, охранник окликает, 6 секунд вернуться или отдать.
## Вышел на улицу или время вышло: обычный розыск города (wanted, "theft"). Заплатил до приезда полиции: прощают.

# ===== что можно крутить =====
const TIME := 6.0 ## с на то, чтобы одуматься
const PAST := 12.5 ## z в осях магазина: дальше касс
const LEFT := Vector2(-9.3, 7.9) ## левее этого x и ближе к двери этого z: место у тележек, перед выходом
const LOOK := 0.1
const ALARM := 2.2 ## с между повторами тревоги
const COPS := 25.0 ## м: полиция уже тут, прощать поздно
const HUNT := 15.0 ## с охранник гонится за вором
const HUNT_FAR := 40.0 ## м: дальше отстаёт
# ==============================

var shop: Node
var game: Game
var till: ShopTill
var _on := false ## идёт отсчёт
var _left := 0.0
var _wait := 0.0
var _alarm := 0.0
var _told := false ## уже сообщили в полицию, пока вещи не оплачены
var _was_in := false
var _hunt := 0.0


## за кассами, но ещё в магазине. p: в осях магазина
static func past(p: Vector3) -> bool:
	return p.z > PAST or (p.x < LEFT.x and p.z > LEFT.y)


func _hero_cart() -> Variant:
	var hero: Variant = shop.get("hero")
	return hero.get("cart") if hero else null


## сколько неоплаченных вещей у героя с собой. Тележка, которую он оставил, не в счёт
func unpaid() -> int:
	var cart: Variant = _hero_cart()
	if cart == null or not is_instance_valid(cart):
		return 0
	var at: Vector3 = game.sys("player").global_position
	if cart.is_inside_tree() and cart.global_position.distance_to(at) > 2.2:
		return 0
	if cart.kind == "basket" and not shop.inside(at): # корзинка остаётся в магазине (shop_hero)
		return 0
	return cart.items.size()


func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	_wait -= dt
	_hunt -= dt
	if _on:
		_left -= dt
		_alarm -= dt
	if _wait > 0.0:
		return
	_wait = LOOK
	var player := game.sys("player")
	if player == null:
		return
	var pos: Vector3 = player.global_position
	var inside: bool = shop.inside(pos)
	var n := unpaid() if (inside or _was_in or _told) and player.hp > 0 else 0
	if n == 0:
		if _told and till.hero_owes() == 0: # на ленте ещё не значит оплачено
			_told = false
			_settle(pos)
		_calm()
		_was_in = inside
		return
	if inside:
		_was_in = true
	if _told:
		return
	if not inside:
		if _was_in: # вышел на улицу
			_report(pos)
			_was_in = false
		return
	if not past(till._xf.affine_inverse() * pos):
		_calm()
		return
	if not _on:
		_on = true
		_left = TIME
		_ring()
		_say(3)
	if _left <= 0.0: # время вышло, а он стоит за кассами
		_report(pos)
		return
	if _alarm <= 0.0:
		_ring()
	_watch(pos)
	var hud := game.sys("hud")
	if hud:
		hud.info(ShopWords.t("theft", [ceili(_left)]))


func _ring() -> void:
	_alarm = ALARM
	var at: Array = shop.data.entrance.at
	till.sound("alarm", Vector3(at[0], till._floor + 2.2, at[1]))


func _calm() -> void:
	if not _on:
		return
	_on = false
	var hud := game.sys("hud")
	if hud:
		hud.info("")


func _report(pos: Vector3) -> void:
	_calm()
	_told = true
	_hunt = HUNT
	_ring()
	_say(1)
	var wanted := game.sys("wanted")
	if wanted:
		wanted.report("theft", pos)


## гнаться ли ещё за вором (shop_staff)
func chasing(from: Vector3) -> bool:
	return _told and _hunt > 0.0 and unpaid() > 0 and from.distance_to(game.sys("player").global_position) < HUNT_FAR


## товар оплачен или отдан: одну кражу прощают, если полиция ещё не приехала
func _settle(pos: Vector3) -> void:
	var wanted := game.sys("wanted")
	if wanted == null or wanted.stars == 0 or not shop.inside(pos) or not wanted._rec.story.is_empty() \
			or wanted._rec.points > wanted.POINTS.theft or _cops(pos):
		return
	wanted.clear()
	var hud := game.sys("hud")
	if hud:
		hud.toast(ShopWords.t("theft_free"))


func _cops(pos: Vector3) -> bool:
	var people := game.sys("people")
	return people != null and people.near(pos, COPS).any(func(n: Variant) -> bool: return n.stat == "cop")


# ---------- охранник ----------

## номер охранника; 0: его нет
func guard() -> int:
	var people := game.sys("people")
	if people == null:
		return 0
	for s: Dictionary in shop.data.staff:
		if s.role == "guard":
			for n: Variant in people.near(till._world(s.at), 4.0):
				if n.stat == "guard" or n.role == "guard":
					return n.id
	return 0


func _say(n: int) -> void:
	var id := guard()
	if id and shop.get("talk"):
		shop.talk.say(id, "g_guard", "m1", n)


func _watch(pos: Vector3) -> void:
	var id := guard()
	if id:
		game.sys("people").face(id, pos)


## подсказка E, пока идёт отсчёт или когда вернулся: отдать неоплаченное
func ask(pos: Vector3) -> Dictionary:
	if not (_on or (_told and shop.inside(pos) and past(till._xf.affine_inverse() * pos))) or unpaid() == 0:
		return {}
	return {dist = 0.1, at = pos, text = ShopWords.t("theft_give"), call = give}


func give() -> void:
	var cart: Variant = _hero_cart()
	while is_instance_valid(cart) and cart.items.size() > 0:
		var it: Dictionary = cart.pop()
		if it.is_empty():
			break
		shop.put_back(it.run)
	_calm()
