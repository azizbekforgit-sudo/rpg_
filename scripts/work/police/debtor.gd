extends PoliceTask
## Должник: телефон нашли по GPS, человек гуляет у подъезда. Разговор, потом по варианту (data.mode):
## goes идёт сам, argues спорит до второго E, runs убегает по тротуарам.

# ===== что можно крутить =====
const SEE := 45.0 ## м: приехали
const TALK := 2.4 ## м
const STROLL := 6.0 ## м туда и обратно
# ==============================

var man := 0
var _home := Vector3.ZERO
var _side := 1.0
var _wait := 0.0
var _hit := false


func begin() -> void:
	setup()
	phase = "go"
	_home = spot(data.at)
	man = actor(str(data.look), _home, {safe = false})
	arrest.watch(man)
	stage("go", 420.0)
	work.aim(_home, "g_go")


func act(dt: float) -> void:
	var n: Variant = npc(man)
	if n == null:
		return
	if n.hp < 100.0 and not _hit: # ударил человека
		_hit = true
		price = 0.5
	if phase in ["go", "meet", "talk"] and (n.state == "Down" or n.hp <= 0):
		phase = "caught"
		stage("cuffs", 120.0)
		work.goal("g_cuff")
		return
	match phase:
		"go":
			_stroll(dt)
			if near(_home, SEE):
				phase = "meet"
				part = 0.2
				stage("meet", 150.0)
				work.aim(_home, "g_meet")
		"meet":
			if flat(hero(), n.pos) > 7.0:
				_stroll(dt)
			else:
				game.sys("people").stop(man)
				game.sys("people").face(man, hero())


## гуляет у подъезда, поглядывает в телефон
func _stroll(dt: float) -> void:
	var people := game.sys("people")
	_wait -= dt
	if _wait > 0.0 or people.moving(man):
		return
	if _wait > -1.0 and _wait <= 0.0:
		_side = -_side
		var along := Vector3(cos(float(data.get("yaw", 0.0))), 0, sin(float(data.get("yaw", 0.0))))
		people.move_to(man, [_home + along * STROLL * 0.5 * _side], 1.2)
		_wait = -2.0
	else:
		people.play(man, "phone")
		_wait = randf_range(3.0, 6.0)


func mine(pos: Vector3) -> Dictionary:
	var n: Variant = npc(man)
	if n == null or talking():
		return {}
	var far := flat(n.pos, pos)
	if far > TALK:
		return {}
	if phase == "meet":
		return {dist = far, at = n.pos, text = work.text_of("e_talk"), call = _start}
	if phase == "argue":
		return {dist = far, at = n.pos, text = work.text_of("e_insist"), call = _insist}
	return {}


func _start() -> void:
	phase = "talk"
	stage("talk", 60.0)
	var people := game.sys("people")
	people.stop(man)
	people.face(man, hero())
	work.goal("g_talk")
	var me := str(man)
	var key := "debt_" + str(data.id)
	talk([["player", "debt_ask"], [me, key + "_1"], ["player", "debt_law"]], _decide)


func _decide() -> void:
	var key := "debt_" + str(data.id)
	match str(data.mode):
		"goes":
			talk([[str(man), key + "_2"]], _agree)
		"argues":
			talk([[str(man), key + "_2"]], func() -> void:
				phase = "argue"
				stage("argue", 60.0)
				work.goal("g_insist"))
		_:
			work.say(str(man), key + "_2")
			phase = "run"
			stage("run", 90.0)
			npc(man).safe = false
			run_away(man)
			work.goal("g_run")


func _insist() -> void:
	phase = "talk"
	talk([["player", "debt_insist"], [str(man), "debt_" + str(data.id) + "_3"]], _agree)


func _agree() -> void:
	phase = "caught"
	arrest.yields(man, true, true)
	stage("cuffs", 120.0)
	work.aim(npc(man).pos, "g_cuff")


func caught(id_: int, beaten: bool) -> void:
	super(id_, beaten)
	phase = "caught"
	work.aim(npc(id_).pos, "g_cuff")
	if not beaten:
		work.say(str(id_), "debt_" + str(data.id) + "_3")


func to_station() -> void:
	super()
	part = 0.4


func bot_goal() -> Variant:
	return npc(man).pos if phase in ["go", "meet", "argue"] and npc(man) != null else super()
