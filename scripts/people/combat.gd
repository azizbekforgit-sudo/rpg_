extends Node3D
## Драка: управление и движения игрока (client/Combat.client.luau) и настоящий мир для CombatRules.
## Клик/R2: удар сразу, удержать 0,3 с: за ним сильный. Правая кнопка/L2: блок. Q/B: уклон.

signal npc_down(id: int, by_player: bool)
signal player_down
signal effect(fx: Dictionary) ## всё, что произошло: ощущениям и мозгу

const Feel := preload("res://scripts/people/feel.gd")
const TAP_RANGE := 3.5 ## тап бьёт, если кто-то ближе
const TAP_MOVE := 12.0
const TAP_TIME := 0.2
const FIGHT_HOLD := 5.0 ## с после последнего удара стойка и кнопки
const STEPS := ["Step_F", "Step_B", "Step_L", "Step_R"]
# сколько едет тело: м и с. Лежащее не едет никогда
const DODGE_SLIDE := 0.22 ## с: уклон шагает в начале клипа, дальше ноги стоят
const FLINCH_MOST := 0.3
const FLINCH_TIME := 0.2
const KNOCK_MOST := 0.6
const KNOCK_TIME := 0.35 ## с: пока клип падения в воздухе
const EASE_OUT := 0.05 ## с: за столько до конца подъёма начинаем переход в стойку
const BACK_TIME := 0.5 ## с: пнул и шагнул назад
const WIN_WAIT := 0.6 ## с: последний упал, герой переводит дух
const WIN_LATE := 2.0 ## с: всё ещё занят, значит уже не отдыхает
const FOE := ["Fight", "Stagger", "Dodge", "Fall", "Duty"] ## житель ещё в драке
const STEP_PART := 0.9 ## подшаг кончается до касания: доля времени до него

var game: Game
var rules: CombatRules
var clips: ClipPlayer ## клипы игрока
var feel: Node
var weapons: Node ## оружие: пока в руке, удара и блока нет
var _player: CharacterBody3D
var _people: Node
var _pressed_at := -1.0
var _blocking := false
var _guard := false ## блок игрока виден
var _shame_at := 0.0
var _fight_until := 0.0
var _down_until := 0.0
var _slide := Vector3.ZERO
var _slide_at := 0.0 ## с от начала сдвига
var _slide_time := 0.0
var _shoves := {} ## id жителя -> {way, at, time}: сдвиг с затуханием
var _lock_until := 0.0 ## до этого времени идёт приём: ноги стоят
var _rise := "" ## каким клипом встанет
var _ease_at := 0.0
var _out := false ## нокаут: клип падения держится, пока не очнётся
var _foes := {} ## id тех, кто дрался с героем
var _win_at := 0.0
var _win_until := 0.0
var _touches := {}
var aimed := {} ## кого ударит кнопка сейчас: {key, pos, hostile}; метку рисует feel.gd
var _aim_left := 0.0


func _init() -> void:
	rules = CombatRules.new(self)


func start() -> void:
	_player = game.sys("player")
	_people = game.sys("people")
	if _player:
		clips = ClipPlayer.new(_player.person)
		_player.died.connect(_on_died)
	feel = Feel.new()
	feel.combat = self
	add_child(feel)
	weapons = preload("res://scripts/weapons/weapons.gd").new()
	weapons.game = game
	weapons.combat = self
	add_child(weapons)
	weapons.start()


func busy() -> bool:
	return rules.busy()


## идёт приём (уклон, удар, качнуло, лежит, встаёт): тело двигает только slide(), ввод ноги не двигает
func locked() -> bool:
	return now() < _lock_until and _on_foot()


## подсказка E: пока только оружейный магазин
func ask(pos: Vector3) -> Dictionary:
	return weapons.ask(pos) if weapons else {}


## идёт драка: кнопки «блок» и «уклон» на телефоне показывать
func fighting() -> bool:
	return now() <= _fight_until or aimed.get("hostile", false)


## где враг, с которым дерёмся; null: такого нет. Для камеры и метки
func enemy_pos() -> Variant:
	var r: Dictionary = rules.recs.get("p1", {})
	if aimed.get("hostile", false):
		return aimed.pos
	if r.is_empty():
		return null
	var key: String = r.target if now() <= r.target_until else (r.hit_by if now() <= r.hit_by_until else "")
	var b := body(key) if key.begins_with("n") else {}
	return null if b.is_empty() or b.hp <= 0 else b.pos


func npc_swing(id: int, heavy: bool, windup: float) -> void:
	rules.npc_swing(id, heavy, windup)


func npc_strike(id: int, amount: float) -> bool:
	return rules.npc_strike(id, amount)


func npc_ready(id: int) -> bool:
	return rules.npc_ready(id)


func npc_show(id: int, clip: String) -> void:
	rules.npc_show(id, clip)


func npc_guard(id: int, on: bool) -> void:
	rules.npc_guard(id, on)


func npc_free_at(id: int) -> float:
	return rules.npc_free_at(id)


## через сколько секунд доиграет. Часы драки (с запуска игры) и жителей (с начала уличной жизни) разные: время одних с другими не сравнивать
func npc_free_in(id: int) -> float:
	return maxf(0.0, rules.npc_free_at(id) - now())


## в руках у героя ствол
func armed() -> bool:
	return _armed()


func npc_taunt(id: int) -> bool:
	return rules.npc_taunt(id)


## житель сбит с ног и ещё не встал
func npc_floored(id: int) -> bool:
	return rules.down("n%d" % id)


## герой сбит с ног и ещё не встал
func hero_down() -> bool:
	return rules.down("p1")


func can_kick() -> bool:
	return rules.can_kick()


func npc_kick(id: int) -> bool:
	return rules.npc_kick(id)


## пнул: шаг назад и «вставай»
func npc_back(id: int) -> void:
	var n: Variant = _people.get_npc(id)
	if n == null:
		return
	_people.stop(id)
	rules.npc_show(id, "Step_B")
	rules.npc_show(id, "Taunt_Come", BACK_TIME)
	_shove(id, CombatRules.flat(n.pos - _player.global_position).normalized() * CombatRules.STEP_MOST, BACK_TIME)


# ---------- мир для правил ----------

func now() -> float:
	return ClipPlayer.now()


static func _npc_id(key: String) -> int:
	return int(key.substr(1))


func body(key: String) -> Dictionary:
	if key.begins_with("n"):
		var n: Variant = _people.get_npc(_npc_id(key)) if _people else null
		if n == null:
			return {}
		var stat: Dictionary = NpcStats.LIST.get(n.stat, {})
		return {pos = n.pos + Vector3.UP * 3.0 * U.STUD, look = Vector3(-sin(n.yaw), 0, -cos(n.yaw)), hp = 0.0 if n.state == "Down" else n.hp,
			seated = n.seat >= 0, child = n.role == "child", running = false, hostile = _hostile(n), weakness = stat.get("weakness", 1.0), stat = n.stat}
	if not _player:
		return {}
	return {pos = _player.global_position + Vector3.UP * 3.0 * U.STUD, look = Vector3(-sin(_player.yaw), 0, -cos(_player.yaw)), hp = _player.hp,
		seated = _player.seated(), running = Vector2(_player.velocity.x, _player.velocity.z).length() > 14.0 * U.STUD, weakness = 1.0, stat = ""}


## дерётся именно с игроком
func _hostile(n: Variant) -> bool:
	if n.state != "Fight":
		return false
	var brain := game.sys("brain") if game else null
	var r: Dictionary = brain._recs.get(n.id, {}) if brain else {}
	return r.get("data", {}).get("enemy", {}).get("kind", "") == "player"


func near(pos: Vector3, r: float) -> Array:
	var out := []
	if _people:
		for n: Variant in _people.near(pos - Vector3.UP * 3.0 * U.STUD, r):
			out.append("n%d" % n.id)
	if _player and body("p1").pos.distance_to(pos) <= r:
		out.append("p1")
	return out


func blocked(from: Vector3, to: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.SOLID_MASK)
	if _player:
		q.exclude = [_player.get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## отлёт; true: впечатался в стену. Сам сдвиг начинает emit(): у игрока и у жителя одинаково
func push(key: String, dir: Vector3, dist: float) -> bool:
	var b := body(key)
	if b.is_empty():
		return false
	if key.begins_with("n"):
		_people.stop(_npc_id(key))
	return blocked(b.pos, b.pos + dir * (minf(dist, KNOCK_MOST) + U.STUD))


## [на сколько метров, за сколько секунд] отбросило
static func shove_of(fx: Dictionary) -> Array:
	var push: float = fx.get("push", 0.0)
	return [minf(push, KNOCK_MOST), KNOCK_TIME] if fx.react in ["knock", "fall", "down"] else [minf(push, FLINCH_MOST), FLINCH_TIME]


## доля пути за долю времени: в конце скорость ноль
static func eased(k: float) -> float:
	return 1.0 - (1.0 - k) * (1.0 - k)


func _shove(id: int, way: Vector3, time: float) -> void:
	if way.length() > 0.01:
		_shoves[id] = {way = way, at = 0.0, time = time}


func _slides(dt: float) -> void:
	if ClipPlayer.stopped():
		return
	if _slide_at < _slide_time:
		var was := eased(_slide_at / _slide_time)
		_slide_at = minf(_slide_at + dt, _slide_time)
		if _slide != Vector3.ZERO and _on_foot():
			_player.move_and_collide(_slide * (eased(_slide_at / _slide_time) - was))
	for id: int in _shoves.keys():
		var s: Dictionary = _shoves[id]
		var n: Variant = _people.get_npc(id) if _people else null
		if n == null or n.seat >= 0:
			_shoves.erase(id)
			continue
		var was := eased(s.at / s.time)
		s.at = minf(s.at + dt, s.time)
		_people._shift(n, s.way * (eased(s.at / s.time) - was)) # сквозь дом не пускает
		if s.at >= s.time:
			_shoves.erase(id)


func hurt(key: String, dmg: float, from_key: String) -> void:
	var from := {kind = "npc" if from_key.begins_with("n") else "player", id = _npc_id(from_key)}
	if key.begins_with("n"):
		var id := _npc_id(key)
		var was: String = _people.get_npc(id).state
		_people.hit(id, dmg, from) # событие "hit" шлёт сам people
		if _player and from.kind == "player":
			_player.landed_hit.emit(id)
		if was != "Down" and _people.get_npc(id).state == "Down":
			npc_down.emit(id, from.kind == "player")
		return
	_player.hurt(dmg, from)
	# удар человека главы прохожие и полиция не слышат
	if _people and not (from.kind == "npc" and _people.is_story(from.id)):
		_people.stimulus.emit("hit", _player.global_position, {source = from, victim = {kind = "player", id = 1}, power = dmg})


func emit(fx: Dictionary) -> void:
	if fx.what == "react" and fx.get("damage", 0.0) > 0 and (fx.key == "p1" or fx.get("by", "") == "p1"):
		ClipPlayer.hit_stop()
	if fx.key == "p1":
		if fx.what == "swing" and fx.target == "":
			_shame()
		_play_mine(fx)
	elif _people:
		var foe: Variant = _people.get_npc(_npc_id(fx.key))
		if foe != null and _hostile(foe):
			_foes[foe.id] = true
			_win_at = 0.0
		if fx.what == "react" and fx.react == "fall": # падает там, где ударили, а не на бегу
			_people.stop(_npc_id(fx.key))
		if fx.what == "react" and fx.get("push", 0.0) > 0:
			var far := shove_of(fx)
			_shove(_npc_id(fx.key), fx.dir * far[0], far[1])
		if _people.view:
			_people.view.fx(_npc_id(fx.key), fx)
	if fx.get("by", "") == "p1":
		_fight_until = now() + FIGHT_HOLD
	effect.emit(fx)


## замахнулся на ребёнка: удара нет, а взрослый рядом кричит
func _shame() -> void:
	if _people == null or now() < _shame_at:
		return
	var me := body("p1")
	var kid: Variant = null
	var adult: Variant = null
	for n: Variant in _people.near(_player.global_position, 20.0):
		if n.hp <= 0 or n.state == "Down" or n.seat >= 0:
			continue
		if n.role == "child":
			var d := CombatRules.flat(n.pos - _player.global_position)
			if d.length() < 2.2 and d.normalized().dot(me.look) > 0.3:
				kid = n
		elif adult == null or n.pos.distance_to(_player.global_position) < adult.pos.distance_to(_player.global_position):
			adult = n
	if kid == null or adult == null:
		return
	_shame_at = now() + 6.0
	_people.face(adult.id, _player.global_position)
	_people.tell(adult.id, "Hoy! Bolaga tegma, uyat emasmi!", "Эй! Ребёнка не трогай, не стыдно?!")


# ---------- игрок ----------

func _play_mine(fx: Dictionary) -> void:
	_fight_until = now() + FIGHT_HOLD
	if not clips:
		return
	if fx.what != "block":
		_win_until = 0.0
	match fx.what:
		"swing":
			if fx.run > 0.0: # далеко: шаг к цели, за ним удар
				clips.play("Step_F", 2, fx.at - fx.run, 0.06, 0.25 / fx.run)
			clips.play(fx.clip, 2, fx.at, 0.06, fx.speed)
			_lock_until = fx.at + Clips.get_clip(fx.clip).len / fx.speed
			var ahead := CombatRules.flat(fx.turn - _player.global_position) if fx.turn != null else Vector3.ZERO
			slide(ahead.normalized() * fx.step if ahead.length() > 0.5 * U.STUD else Vector3.ZERO, fx.contact * STEP_PART, fx.turn)
		"block":
			_guard = fx.on
		"dodge":
			clips.play("Dodge_" + fx.dir, 2, fx.at, 0.08)
			_lock_until = fx.at + FightModel.DODGE_TIME
			var basis := Basis(Vector3.UP, _player.yaw)
			var dir: Vector3 = -basis.x if fx.dir == "L" else (basis.x if fx.dir == "R" else basis.z)
			slide(dir * FightModel.DODGE_STEP * U.STUD, DODGE_SLIDE)
		"react":
			var clip := ReactClip.pick(fx, fx.get("back", false))
			if clip != "":
				clips.play(clip, 2, fx.at, 0.1)
				_lock_until = fx.at + maxf(fx.get("stun", 0.0), Clips.get_clip(clip).len)
				_slide_time = 0.0 # свой подшаг сорван
				if fx.react == "fall":
					_rise = fx.get("rise", "GetUp_Fast") + ("_Spin" if clip == "Fall_Spin" else "")
					_down_until = fx.at + FightModel.DOWN_TIME
					_lock_until = _down_until + Clips.get_clip(_rise).len
				elif fx.react == "down":
					_out = true
			if fx.get("push", 0.0) > 0:
				var far := shove_of(fx)
				slide(fx.dir * far[0], far[1])


## своё тело: доворот к цели, подшаг, отлёт, уклон (сквозь стену не идёт). К концу скорость падает до нуля
func slide(offset: Vector3, time: float, face: Variant = null) -> void:
	if not _on_foot():
		return
	if face != null:
		var to := CombatRules.flat(face - _player.global_position)
		if to.length() > 0.5 * U.STUD:
			_player.yaw = atan2(-to.x, -to.z)
			_player.rotation.y = _player.yaw
	_slide = offset if offset.length() > 0.05 * U.STUD else Vector3.ZERO
	_slide_at = 0.0
	_slide_time = time


func _on_foot() -> bool:
	return _player != null and _player.hp > 0 and not _player.seated() and not _player.wading()


func _want_stance() -> String:
	if not _on_foot() or now() > _fight_until:
		return ""
	var v := Vector3(_player.velocity.x, 0, _player.velocity.z) / U.STUD
	if v.length() > 14:
		return "" # бежит: обычный бег
	if _guard:
		return "Block"
	if v.length() < 1.5:
		return "Stance"
	var basis := Basis(Vector3.UP, _player.yaw)
	var f := (-basis.z).dot(v.normalized())
	var r := basis.x.dot(v.normalized())
	return STEPS[(0 if f >= 0 else 1) if absf(f) >= absf(r) else (2 if r < 0 else 3)]


## ничем не занят: стоит с пустыми руками и ничего не нажимает
func _resting() -> bool:
	return _on_foot() and _player.active and not locked() and not _armed() and not _blocking and _player.wish.length() < 0.1 \
		and _player.is_on_floor() and _player._show == "" and not _player.phone_open()


## последний враг упал или сбежал: герой один раз переводит дух. Пошёл или ударил: клип уходит
func _victory() -> void:
	var t := now()
	if not _foes.is_empty():
		var won := false
		for id: int in _foes.keys():
			var n: Variant = _people.get_npc(id)
			if n != null and n.state in FOE:
				continue
			_foes.erase(id)
			won = won or (n != null and n.state in ["Down", "Flee"])
		if won and _foes.is_empty():
			_win_at = t + WIN_WAIT
	if _win_at > 0.0 and t >= _win_at:
		if t > _win_at + WIN_LATE:
			_win_at = 0.0
		elif _resting():
			_win_at = 0.0
			_win_until = t + Clips.get_clip("Win_Breath").len
			clips.play("Win_Breath", 2, -1.0, 0.2)
	if _win_until > 0.0:
		if t >= _win_until:
			_win_until = 0.0
		elif not _resting():
			_win_until = 0.0
			clips.stop(2, 0.2)


func _on_died() -> void:
	rules.reset("p1")
	_guard = false
	_blocking = false
	_down_until = 0.0
	_lock_until = 0.0
	_ease_at = 0.0
	_slide_time = 0.0
	_foes.clear()
	_win_at = 0.0
	_win_until = 0.0
	if clips:
		clips.clear()
	player_down.emit()


func _physics_process(dt: float) -> void:
	rules.tick()
	if not _player:
		return
	var t := now()
	_hold()
	if _blocking and not _on_foot():
		_set_block(false)
	_aim_left -= dt
	if _aim_left <= 0.0:
		_aim_left = 0.1
		aimed = rules.aim("p1") if _player.active and not _armed() else {}
	_slides(dt)
	if _out and _player.hp > 0: # очнулся
		_out = false
		clips.clear()
	_victory()
	# поза драки ложится поверх ходьбы: этот узел идёт после игрока
	if t > _fight_until and _down_until == 0 and not clips.busy():
		return
	if _down_until > 0 and t >= _down_until:
		clips.play(_rise, 2, _down_until, 0.0) # первая поза подъёма та же, что последняя падения
		_ease_at = _lock_until - EASE_OUT
		_down_until = 0.0
	if _ease_at > 0 and t >= _ease_at:
		_ease_at = 0.0
		clips.stop(2, 0.2)
	var want := _want_stance()
	if want != "":
		clips.play(want, 1, -1.0, 0.15)
	else:
		clips.stop(1, 0.2)
	clips.step()


# ---------- кнопки ----------

func _can_hit() -> bool:
	return _on_foot() and _player.active and not _armed()


## рука идёт по нажатию: ждать, пока кнопку отпустят, значит отвечать с опозданием
func press() -> void:
	if _can_hit():
		_player.drop_phone()
		_pressed_at = now()
		rules.request("p1", "light")


## держат 0,3 с: за лёгким сильный. Лёгкий с подбегом ещё идёт: ждём, пока правила возьмут следующий удар
func _hold() -> void:
	if _pressed_at < 0:
		return
	if not _can_hit():
		_pressed_at = -1.0
		return
	var f: Dictionary = rules.rec("p1").f
	var free_at: float = maxf(f.busy_until, f.open_until)
	if now() - _pressed_at >= FightModel.HOLD_HEAVY and free_at - now() <= FightModel.BUFFER:
		_pressed_at = -1.0
		rules.request("p1", "heavy")


func release() -> void:
	_pressed_at = -1.0


func _set_block(on: bool) -> void:
	if on != _blocking and (not on or _on_foot()):
		_blocking = on
		rules.request("p1", "block" if on else "unblock")


func dodge() -> void:
	if not _on_foot() or not _player.active:
		return
	var side := Basis(Vector3.UP, _player.yaw).x.dot(_player.wish.normalized()) # по вводу: в приёме скорость ноль
	rules.request("p1", "dodge", "R" if side > 0.5 else ("L" if side < -0.5 else "Back"))


func _enemy_near() -> bool:
	return _people != null and not _people.near(_player.global_position, TAP_RANGE).is_empty()


func _armed() -> bool:
	return weapons != null and weapons.armed


func _unhandled_input(event: InputEvent) -> void:
	if _armed():
		return
	# палец по экрану Godot повторяет мышью: камеру двигаем без удара, тап разбираем ниже
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = {at = now(), pos = event.position}
		elif _touches.has(event.index):
			var begin: Dictionary = _touches[event.index]
			_touches.erase(event.index)
			if now() - begin.at <= TAP_TIME and event.position.distance_to(begin.pos) <= TAP_MOVE and _on_foot() and _enemy_near():
				_player.drop_phone()
				rules.request("p1", "light")
		return
	if event.is_action_pressed("attack"):
		press()
	elif event.is_action_released("attack"):
		release()
	elif event.is_action_pressed("block"):
		_set_block(true)
	elif event.is_action_released("block"):
		_set_block(false)
	elif event.is_action_pressed("dodge"):
		dodge()
