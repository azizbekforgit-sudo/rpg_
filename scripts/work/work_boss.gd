extends Node
## Начальники трёх работ: стоят у места, смотрят на героя, по E открывают окно смены. Окно рисует hud.choose: 1–3 или палец.

const Words := preload("res://scripts/game/words.gd")
const W := preload("res://scripts/work/work_words.gd")
# ===== что можно крутить =====
const SHOW := 90.0 ## м: ближе начальник стоит на месте
const HIDE := 120.0
const LOOK := 9.0 ## м: поворачивается к герою
const REACH := 2.5 ## м: подсказка E
const SHUT := 5.0 ## м: отошёл, окно закрылось
# ==============================

var work: Work
var game: Game
var npc := 0 ## номер жителя: начальник, который сейчас стоит
var npc_job := ""

var _open := false
var _met := false ## уже кивнул в этот раз
var _left := 0.0
var _nod := 0.0


func spot(job: String) -> Vector3:
	return work.at(job, work.jobs[job].get("boss", {}).get("at", [0, 0, 6]))


func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready or game.focus() == null:
		return
	_left -= dt
	if _left <= 0.0:
		_left = 0.25
		look_around()
	if _nod > 0.0:
		_nod -= dt


func look_around() -> void:
	var people := game.sys("people")
	if people == null:
		return
	var me := game.focus().global_position
	if npc != 0 and (people.get_npc(npc) == null or me.distance_to(spot(npc_job)) > HIDE):
		_remove()
	if npc == 0:
		for job: String in work.jobs:
			if me.distance_to(spot(job)) < SHOW:
				_put(job)
				break
	if npc == 0:
		return
	var n: Variant = people.get_npc(npc)
	var home := work.ground(spot(npc_job))
	if n.hp > 0 and Vector2(n.pos.x - home.x, n.pos.z - home.z).length() > 1.0: # толкнули
		people.place(npc, home, n.yaw)
	var far: float = me.distance_to(n.pos)
	if far < LOOK:
		people.face(npc, me)
		people.look_at_point(npc, me + Vector3.UP * 1.5)
		if not _met:
			_met = true
			people.play(npc, "wave")
			_nod = 1.6
	elif far > LOOK * 2.0:
		_met = false
	if _nod <= 0.0 and n.anim == "wave":
		n.anim = ""
	if _open and far > SHUT:
		close()


func _put(job: String) -> void:
	var info: Dictionary = work.jobs[job].get("boss", {})
	var yaw := work.place(job).basis.get_euler().y + deg_to_rad(float(info.get("yaw", 180.0)))
	npc = work.person(str(info.get("look", "man_50")), work.ground(spot(job)), {story = true, safe = true, yaw = yaw, wear = str(info.get("wear", ""))})
	npc_job = job
	_met = false
	var brain := game.sys("brain")
	if npc != 0 and brain:
		brain.hold(npc)


func _remove() -> void:
	close()
	var brain := game.sys("brain")
	if brain:
		brain.release(npc)
	game.sys("people").despawn(npc)
	npc = 0


func ask(pos: Vector3) -> Dictionary:
	if npc == 0 or _open:
		return {}
	var n: Variant = game.sys("people").get_npc(npc)
	if n == null or n.pos.distance_to(pos) > REACH:
		return {}
	var other: bool = work.job != "" and work.job != npc_job
	var text: String = W.t("Сначала закончи смену") if other else W.t("Устроиться" if work.job == "" and not work._state.hired.get(npc_job, false) else "Поговорить с начальником")
	return {dist = n.pos.distance_to(pos), at = n.pos, text = text, call = (func() -> void: pass) if other else open, wait = other}


## строка сверху окна: работа, звание, сколько до следующего
func head(job: String) -> String:
	var book: Dictionary = work.jobs[job]
	var out := name_of(book.get("title", {}))
	var ranks: Array = book.get("ranks", [])
	var r := work.rank(job)
	if r <= ranks.size() and ranks[r - 1] is Dictionary and name_of(ranks[r - 1]) != "":
		out += " · " + name_of(ranks[r - 1])
	var needs := work.needs(job)
	if r < needs.size():
		out += " · " + W.f("до следующего %d", [int(needs[r]) - work.count(job)])
	return out


static func name_of(d: Dictionary) -> String:
	return str(d.get("uz" if Words.uz else "ru", ""))


func rows() -> Array: ## [[текст, что сделать]]
	if work.job == "":
		return [["Начать смену", _hire], ["Уйти", close]]
	if work.busy():
		return [["Отказаться от задачи", _refuse], ["Закончить смену", _stop], ["Уйти", close]]
	return [["Дай работу", _more], ["Закончить смену", _stop], ["Уйти", close]]


func open() -> void:
	var hud := game.sys("hud")
	if npc == 0 or hud == null:
		return
	_open = true
	var list := rows()
	hud.choose(self, head(npc_job), list.map(func(r: Array) -> String: return W.t(r[0])), func(i: int) -> void:
		close()
		list[i][1].call())


func close() -> void:
	_open = false
	var hud := game.sys("hud")
	if hud:
		hud.choose_off(self)


func _hire() -> void:
	var why := work.why_not(npc_job)
	if why == "" and work.begin_shift(npc_job):
		return
	var hud := game.sys("hud")
	if why == "rest":
		if hud:
			hud.say(work.boss_name(npc_job), W.f("Рано. Приходи через %s", [work.ui.time_text(work.ban_left(npc_job))]))
		return
	var line: Variant = work.jobs[npc_job].get("lines", {}).get(why)
	if hud:
		hud.say(work.boss_name(npc_job), name_of(line) if line is Dictionary else W.t({ban = "Сначала разберись с полицией", busy = "Сначала закончи другое дело"}.get(why, "Сейчас нельзя")))


func _more() -> void:
	work.give()


func _refuse() -> void:
	work.refuse()


func _stop() -> void:
	work.end_shift()
