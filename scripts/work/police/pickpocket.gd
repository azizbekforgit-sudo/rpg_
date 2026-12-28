extends PoliceTask
## Карманник: пеший патруль по базару, крик «O'g'ri!», вор бежит между рядами. Догнать, наручники, кошелёк бабушке.

# ===== что можно крутить =====
const SEE := 30.0 ## м: пришёл на базар
const NEAR := 2.5 ## м до точки обхода
const CRY := 1.6 ## с от крика до погони
const HEAD_START := 7.0 ## м
const FLEE := [80.0, 125.0] ## м бежит
# ==============================

var granny := 0
var thief := 0
var walked := 0
var _granny_at := Vector3.ZERO
var _wallet: Node3D
var _returned := false
var _cry := 0.0


func begin() -> void:
	setup()
	steps(9)
	cuff_at = 4
	car_at = 6
	phase = "go"
	_granny_at = spot(data.at)
	granny = actor("Grandma Rose", _granny_at)
	on_ground(granny)
	drive_to(1, "g_bazaar", spot(data.walk[0]))


func act(dt: float) -> void:
	match phase:
		"go":
			if arrived(spot(data.walk[0]), SEE):
				phase = "patrol"
				_patrol()
		"patrol":
			if game.sys("player").seated() or not near(spot(data.walk[walked]), NEAR):
				return
			walked += 1
			if walked < data.walk.size():
				part = 0.1 * walked
				_patrol()
			else:
				_steal()
		"cry":
			_cry -= dt
			if _cry <= 0.0:
				phase = "run"
				run_away(thief, randf_range(FLEE[0], FLEE[1]))
		"run":
			var n: Variant = npc(thief)
			if n != null:
				guide(3, "g_thief", n.pos, 120.0, true)
		"wallet":
			if not _returned:
				guide(5, "g_wallet", npc(granny).pos if npc(granny) != null else _granny_at)


func _patrol() -> void:
	guide(2, "g_patrol", spot(data.walk[walked]))
	work.goal("g_patrol", walked, data.walk.size())


func _steal() -> void:
	phase = "cry"
	_cry = CRY
	var away := _granny_at - hero()
	away.y = 0.0
	away = away.normalized() if away.length() > 0.5 else Vector3.FORWARD
	thief = actor("Pickpocket", _granny_at + away * HEAD_START, {safe = false, stat = "criminal", hp = 60.0})
	arrest.watch(thief)
	guide(3, "g_thief", npc(thief).pos, 120.0, true)
	gentle = false
	game.sys("people").face(granny, npc(thief).pos)
	game.sys("people").play(granny, "wave")
	work.say(str(granny), "thief_cry")


func caught(id_: int, beaten: bool) -> void:
	super(id_, beaten)
	part = 0.4
	if not beaten:
		work.say(str(id_), "thief_got")


func _on_cuffed(_id: int) -> void:
	phase = "wallet"
	part = 0.5


## посадил вора раньше, чем отдал кошелёк: сначала кошелёк
func _on_seated(id_: int) -> void:
	if phase != "wallet":
		super(id_)


func mine(pos: Vector3) -> Dictionary:
	if phase != "wallet" or _returned:
		return {}
	var n: Variant = npc(granny)
	var at: Vector3 = n.pos if n != null else _granny_at
	var far := flat(at, pos)
	return {dist = far, at = at, text = work.text_of("e_wallet"), call = _give_back} if far < 2.4 else {}


func _give_back() -> void:
	_returned = true
	_wallet = part_mesh("wallet")
	var things := game.sys("things")
	if _wallet and things and things.get("hands") and granny:
		own(_wallet)
		things.hands.follow(_wallet, granny, Vector3(0.12, 0.3, 1.05))
	game.sys("people").face(granny, hero())
	talk([[str(granny), "thief_thanks"]], to_station)


func bot_goal() -> Variant:
	if phase == "wallet":
		return npc(granny).pos
	return super()
