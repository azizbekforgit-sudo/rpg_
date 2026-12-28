extends PoliceTask
## Карманник: пеший патруль по базару, крик «O'g'ri!», вор бежит между рядами. Догнать, наручники, кошелёк бабушке.

# ===== что можно крутить =====
const NEAR := 9.0 ## м до точки обхода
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
	phase = "go"
	_granny_at = spot(data.at)
	granny = actor("Grandma Rose", _granny_at)
	stage("go", 420.0)
	work.aim(spot(data.walk[0]), "g_bazaar")


func act(dt: float) -> void:
	match phase:
		"go", "patrol":
			if game.sys("player").seated() or not near(spot(data.walk[walked]), NEAR):
				return
			walked += 1
			if walked < data.walk.size():
				phase = "patrol"
				part = 0.1 * walked
				stage("patrol", 180.0)
				work.aim(spot(data.walk[walked]), "g_patrol")
			else:
				_steal()
		"cry":
			_cry -= dt
			if _cry <= 0.0:
				phase = "run"
				stage("run", 120.0)
				run_away(thief, randf_range(FLEE[0], FLEE[1]))
		"run":
			var n: Variant = npc(thief)
			if n != null:
				_aim(n.pos, "g_thief")


func _steal() -> void:
	phase = "cry"
	_cry = CRY
	stage("cry", 30.0)
	var away := _granny_at - hero()
	away.y = 0.0
	away = away.normalized() if away.length() > 0.5 else Vector3.FORWARD
	thief = actor("Pickpocket", _granny_at + away * HEAD_START, {safe = false, stat = "criminal", hp = 60.0})
	arrest.watch(thief)
	gentle = false
	game.sys("people").face(granny, npc(thief).pos)
	game.sys("people").play(granny, "wave")
	work.say(str(granny), "thief_cry")


func caught(id_: int, beaten: bool) -> void:
	super(id_, beaten)
	phase = "caught"
	part = 0.4
	if not beaten:
		work.say(str(id_), "thief_got")
	_aimed = ""
	_aim(npc(id_).pos, "g_cuff")


func _on_cuffed(_id: int) -> void:
	phase = "wallet"
	part = 0.5
	stage("wallet", 180.0)
	work.aim(npc(granny).pos if npc(granny) != null else _granny_at, "g_wallet")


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
