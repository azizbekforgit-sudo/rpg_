extends PoliceTask
## Драка у магазина: 3–4 грабителя в масках выходят на крыльцо, герой один. Бьёт один, остальные обходят: очередь держит
## npc_brain.take_slot. Упавшему E: наручники. Все в наручниках: фургон, продавец благодарит.

# ===== что можно крутить =====
const SEE := 38.0 ## м: выходят
const ATTACK := 13.0 ## м пешком: нападают
const HP := {3: 75.0, 4: 60.0}
const PUNCH := 0.8 ## сила их удара
const OUT := [Vector2(-1.8, 3.0), Vector2(1.6, 3.4), Vector2(-0.2, 4.6), Vector2(3.4, 2.4)] ## м вправо и от двери
const LOOKS := ["Thug", "Pickpocket", "Carjacker", "Thug"]
# ==============================

var gang: Array = []
var seller := 0
var _door := Vector3.ZERO
var _out := Vector3.FORWARD
var _angry := false
var _next := 0 ## на кого сейчас надевать наручники


func begin() -> void:
	setup()
	steps(5)
	gentle = false
	phase = "go"
	_door = spot(data.at)
	_out = Vector3(data.out[0], 0, data.out[1]).normalized()
	drive_to(1, "g_shop", _door + _out * 3.0)


func act(_dt: float) -> void:
	match phase:
		"go":
			if arrived(_door, SEE):
				_come_out()
		"wait":
			if near(_door + _out * 3.0, ATTACK) and not game.sys("player").seated():
				_attack()
		"fight":
			var down := gang.filter(func(id_: int) -> bool: return arrest.in_hand(id_) or arrest.can_cuff(id_)).size()
			if down < gang.size():
				guide(3, "g_fight", _door + _out * 3.0, 240.0, true)
				work.goal("g_fight", down, gang.size())
			else: # все лежат: круг у каждого по очереди, сначала у ближнего
				if arrest.in_hand(_next) or npc(_next) == null:
					_next = _nearest()
				if npc(_next) != null:
					guide(4, "g_cuff_all", npc(_next).pos)
				work.goal("g_cuff_all", gang.filter(arrest.in_hand).size(), gang.size())
			part = 0.7 * down / gang.size()


## кто без наручников и ближе всех к герою
func _nearest() -> int:
	var best := 0
	for id_: int in gang:
		if not arrest.in_hand(id_) and npc(id_) != null and (best == 0 or flat(npc(id_).pos, hero()) < flat(npc(best).pos, hero())):
			best = id_
	return best


func _place_of(p: Vector2) -> Vector3:
	return _door + _out * p.y + _out.cross(Vector3.UP) * p.x


func _come_out() -> void:
	phase = "wait"
	part = 0.1
	guide(2, "g_gang", _door + _out * 5.0, 200.0)
	var many: int = clampi(int(data.get("gang", 3)), 3, 4)
	for i in many:
		var id_ := actor(LOOKS[i], _door + _out * 0.6 + _out.cross(Vector3.UP) * (i * 0.7 - 1.0), {safe = false, stat = "criminal", hp = HP[many], wear = "black"})
		if id_ == 0:
			continue
		gang.append(id_)
		arrest.watch(id_)
		var brain := game.sys("brain")
		if brain:
			brain.hold(id_, {punch = PUNCH})
		game.sys("people").move_to(id_, [_place_of(OUT[i])], 2.4)


func restored(id_: int) -> void:
	super(id_)
	if id_ in gang and _angry and not arrest.in_hand(id_):
		var brain := game.sys("brain")
		if brain:
			brain.attack(id_)


func _attack() -> void:
	phase = "fight"
	_angry = true
	if not gang.is_empty():
		work.say(str(gang[0]), "rob_%d" % randi_range(1, 3))
	var brain := game.sys("brain")
	for id_: int in gang:
		if brain:
			brain.attack(id_)


func backup() -> void:
	super()
	seller = actor(str(data.get("seller", "woman_40")), _door + _out * 0.5)
	if seller:
		game.sys("people").move_to(seller, [_door + _out * 2.0], 1.6)


func _on_taken() -> void:
	phase = "done"
	stage("thanks", 20.0)
	if seller == 0:
		finish(price)
		return
	game.sys("people").face(seller, hero())
	talk([[str(seller), "seller_thanks"]], finish.bind(price))


func bot_goal() -> Variant:
	return _door + _out * 3.0 if phase in ["go", "wait"] else super()


func win() -> void:
	for id_: int in gang:
		if not arrest.in_hand(id_) and phase == "fight":
			game.sys("people").hit(id_, 1000.0, {kind = "player", id = 1})
