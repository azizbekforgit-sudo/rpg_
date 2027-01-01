extends RefCounted
## Этап firefight: 4 огня снаружи тушит пушка пожарной машины, 4 внутри огнетушитель; вывести 3 человек, кота последним.
## Одна кнопка: держи «удар» (на телефоне «ВОДА»), струя сама ведёт к ближнему огню. Взрывов нет, людям огонь не вредит.

const Escape := preload("res://scripts/game/stages/escape.gd")
const Drive := preload("res://scripts/game/stages/drive_to.gd")
const Words := preload("res://scripts/game/words.gd")
const Props := preload("res://scripts/game/mission_props.gd")
const H := Props.HOME
## [x, y, z] в осях дома, м
const OUTSIDE := [Vector3(-4.0, 1.7, -5.9), Vector3(4.0, 1.7, -5.9), Vector3(0.0, 3.2, -5.9), Vector3(-2.5, 4.3, -2.6)]
const INSIDE := [Vector3(-5.2, 0.3, -3.9), Vector3(-4.3, 0.3, 1.4), Vector3(0.6, 0.3, 1.8), Vector3(4.6, 0.3, 1.4)]
const PEOPLE := [Vector3(5.4, 0.1, -3.8), Vector3(-5.2, 0.1, 2.9), Vector3(5.3, 0.1, 3.6)]
const CAT := Vector3(1.4, 0.1, 4.7)
const WHO := ["zulfiya", "neighbor_1", "neighbor_2"]
const CANNON := 34.0 ## м
const HAND := 5.0
const BY_CANNON := 24.0 ## огня в секунду из 100
const BY_HAND := 30.0
const BURN := 1.5 ## м: ближе жжёт
const HEAT := 7.0 ## здоровья в секунду
const TAKE := 2.2
const DROP := 4.0
const HELPER := "komil"
const BY_HELPER := 3.0 ## огня в секунду: Комил помогает, но не тушит за игрока
const CALL := 3.5 ## с между криками из дома
const CRIES := [["Yordam bering! Kxe-kxe!", "Помогите! Кхе-кхе!"], ["Tutun! Nafas ololmayapman!", "Дым! Дышать нечем!"], ["Biz shu yerdamiz!", "Мы здесь!"]]

var _ctx: Object
var _home := {}
var _garden := Vector3.ZERO
var _fires: Array = [] ## {node, left, out (снаружи)}
var _saved: Array = [] ## кого уже вывели
var _follow: Array = []
var _cat: Node3D
var _cat_with := false
var _cat_done := false
var _left := 480.0
var _heat := 0.0
var _jet: MultiMeshInstance3D
var _tool: Node3D
var _phase := 0.0
var _told := ""
var _jet2: MultiMeshInstance3D ## струя Комила
var _call := 0.0 ## с до следующего крика
var _won := false
var _over := false
var _spots := {} ## кто -> метры


func _at(p: Vector3) -> Vector3:
	return _home.pos * U.STUD + Basis(Vector3.UP, _home.yaw) * p


func run(ctx: Object) -> void:
	_ctx = ctx
	_home = ctx.places.get_place(ctx.stage.home)
	var zero: Dictionary = ctx.places.get_place(ctx.stage.place)
	_garden = ctx.places.offset(zero, ctx.stage.garden[0], ctx.stage.garden[1]).pos * U.STUD
	_left = ctx.stage.time
	if ctx.try_n > 1 or ctx.cars.get_car("taxi") == null or not ctx.cars.player_in_taxi():
		ctx.cars.ready_taxi(ctx, ctx.places.offset(zero, ctx.story.lane_of(ctx.stage.place), 4.0))
	_step_out()
	ctx.story.fire_taken()
	for i in 8:
		var node := Props.fire(0.45 if i < 4 else 0.38)
		ctx.story.add_child(node)
		node.global_position = _at(OUTSIDE[i] if i < 4 else INSIDE[i - 4])
		_fires.append({node = node, left = 100.0, out = i < 4})
	for i in WHO.size():
		_spots[WHO[i]] = _at(PEOPLE[i])
		ctx.crew.put(WHO[i], _spots[WHO[i]] / U.STUD, _at(Vector3.ZERO) / U.STUD)
	_cat = Props.build("cat")
	ctx.story.add_child(_cat)
	_cat.global_position = _at(CAT)
	_jet = _make_jet()
	ctx.story.add_child(_jet)
	_jet2 = _make_jet()
	ctx.story.add_child(_jet2)
	_tool = Props.build("extinguisher")
	_tool.visible = false
	ctx.story.add_child(_tool)
	var combat: Node = ctx.game.sys("combat")
	if combat:
		combat.set_process_unhandled_input(false) # та же кнопка здесь льёт воду, а не бьёт
	var traffic: Node = ctx.game.sys("traffic")
	if traffic:
		traffic.quiet(_garden, 60.0, 600.0)


## Комил-ака выходит из машины и встаёт с рукавом перед домом
func _step_out() -> void:
	var people: Node = _ctx.game.sys("people")
	var taxi: Object = _ctx.cars.get_car("taxi")
	if taxi == null:
		return
	if not _ctx.crew.npc_id(HELPER): # игру продолжили с этого этапа
		_ctx.crew.seat(HELPER, taxi)
	var id: int = _ctx.crew.npc_id(HELPER)
	if id == 0:
		return
	if _ctx.crew.seated(HELPER):
		people.unseat(id, taxi.to_global(Vector3(taxi.half.x + 0.8, -taxi.height, 0)))
	people.move_to(id, [_at(Vector3(-6.5, 0.1, -12.0))], 4.0)


func _helper(outs: Array, dt: float) -> void:
	_jet2.visible = false
	var people: Node = _ctx.game.sys("people")
	var id: int = _ctx.crew.npc_id(HELPER)
	if id == 0 or people.moving(id):
		return
	var npc: Variant = people.get_npc(id)
	if outs.is_empty(): # снаружи потушено: встречает людей в саду
		if npc.pos.distance_to(_garden) > 6.0:
			people.move_to(id, [_at(Vector3(-6.5, 0.1, -9.0)), _garden + Vector3(1.5, 0, 1.5)], 4.0)
		elif npc.anim == "":
			people.face(id, _at(Vector3(0, 0, -H.z / 2)))
			people.play(id, "wave")
		return
	var f := _nearest(outs, npc.pos)
	people.face(id, f.node.global_position)
	if npc.shown_anim(people.now()) == "":
		people.play(id, "pull")
	_jet2.visible = true
	_spray(_jet2, npc.pos + Vector3.UP * 1.2, f.node.global_position, 0.08)
	_douse(f, BY_HELPER * dt, npc.pos)


## люди в доме кашляют и зовут, пока за ними не пришли
func _cries(dt: float) -> void:
	_call -= dt
	if _call > 0.0:
		return
	_call = CALL
	var people: Node = _ctx.game.sys("people")
	var inside := WHO.filter(func(who: String) -> bool: return who not in _saved and who not in _follow and _ctx.crew.npc_id(who) != 0)
	for who: String in inside:
		people.play(_ctx.crew.npc_id(who), "wave")
	if not inside.is_empty():
		var cry: Array = CRIES.pick_random()
		people.tell(_ctx.crew.npc_id(inside.pick_random()), cry[0], cry[1])


func _douse(f: Dictionary, amount: float, from: Vector3) -> void:
	f.left -= amount
	f.node.scale = Vector3.ONE * clampf(f.left / 100.0, 0.25, 1.0)
	if f.left <= 0.0:
		f.node.queue_free()
		var sounds: Node = _ctx.game.sys("sounds")
		if sounds and sounds.has_method("play"):
			sounds.play("step", from, 0.0)


func _make_jet() -> MultiMeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = 0.13
	ball.height = 0.26
	ball.radial_segments = 6
	ball.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.9, 1.0, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ball
	mm.instance_count = 36
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	return node


func _spray(jet: MultiMeshInstance3D, from: Vector3, to: Vector3, wide: float) -> void:
	jet.visible = true
	var n := jet.multimesh.instance_count
	for i in n:
		var k := fposmod(float(i) / n + _phase * 1.6, 1.0)
		var at := from.lerp(to, k) + Vector3.UP * sin(k * PI) * from.distance_to(to) * 0.12
		at += Vector3(sin(i * 7.1), cos(i * 5.3), sin(i * 3.7)) * wide * k
		jet.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * (0.6 + k * 1.6 * wide * 4.0)), at))


func _alive(out: bool) -> Array:
	return _fires.filter(func(f: Dictionary) -> bool: return f.left > 0.0 and f.out == out)


static func _nearest(list: Array, pos: Vector3) -> Dictionary:
	var best := {}
	for f: Dictionary in list:
		if best.is_empty() or f.node.global_position.distance_to(pos) < best.node.global_position.distance_to(pos):
			best = f
	return best


## на телефоне эта кнопка называется «ВОДА»
func buttons() -> Dictionary:
	return {water = "ВОДА"}


func _hint(text: String) -> void:
	if _told != text:
		_told = text
		var hud: Node = _ctx.game.sys("hud")
		if hud:
			hud.title(text, 3.5)


func step(dt: float) -> void:
	if _over:
		return
	_phase += dt
	_left -= dt
	if _left <= 0.0:
		_over = true
		_ctx.fail("time")
		return
	var player: Node3D = _ctx.game.sys("player")
	var taxi: Object = _ctx.cars.get_car("taxi")
	var inside: bool = taxi != null and _ctx.cars.player_in_taxi()
	var me: Vector3 = taxi.global_position if inside else player.global_position
	var outs := _alive(true)
	var ins := _alive(false)
	var phone: bool = _ctx.game.sys("touch") != null and _ctx.game.sys("touch").on
	var water: bool = Input.is_action_pressed("attack")
	_jet.visible = false
	_tool.visible = not inside
	if not inside:
		_tool.global_position = player.global_position + Vector3.UP * 1.0 + Basis(Vector3.UP, player.yaw) * Vector3(0.42, 0, -0.35)
	if water:
		var f := {}
		var from := Vector3.ZERO
		if inside:
			f = _nearest(outs, me)
			from = taxi.global_position + taxi.global_basis * Vector3(0, taxi.half.y + 0.5, -0.6)
		else:
			f = _nearest(ins, me)
			from = _tool.global_position + Vector3.UP * 0.3
		if not f.is_empty() and f.node.global_position.distance_to(from) < (CANNON if inside else HAND):
			_spray(_jet, from, f.node.global_position, 0.12 if inside else 0.05)
			_douse(f, (BY_CANNON if inside else BY_HAND) * dt, from)
	_helper(_alive(true), dt)
	_cries(dt)
	outs = _alive(true)
	ins = _alive(false)
	_burn(player, inside, dt)
	_people(player, inside)
	_words(outs, ins, inside, phone, me)
	var hud: Node = _ctx.game.sys("hud")
	if hud:
		hud.info(Words.f("Время %d:%02d · огонь %d · вывел %d из 4", [int(_left) / 60, int(_left) % 60, outs.size() + ins.size(), _saved.size() + int(_cat_done)]))
	if outs.is_empty() and ins.is_empty() and _saved.size() == WHO.size() and _cat_done:
		_over = true
		_won = true
		_ctx.done()


func _burn(player: Node3D, inside: bool, dt: float) -> void:
	if inside:
		return
	for f: Dictionary in _fires:
		if f.left > 0.0 and Vector2(f.node.global_position.x - player.global_position.x, f.node.global_position.z - player.global_position.z).length() < BURN \
				and absf(f.node.global_position.y - player.global_position.y) < 2.2:
			_heat += HEAT * dt
	if _heat >= 3.0:
		player.hurt(_heat)
		_heat = 0.0


func _people(player: Node3D, inside: bool) -> void:
	var people: Node = _ctx.game.sys("people")
	for who: String in _follow.duplicate():
		var id: int = _ctx.crew.npc_id(who)
		var npc: Variant = people.get_npc(id) if id else null
		if npc == null:
			continue
		if npc.pos.distance_to(player.global_position) > 1.6:
			people.move_to(id, [player.global_position], 5.0)
		else:
			people.stop(id)
		if player.global_position.distance_to(_garden) < DROP:
			_follow.erase(who)
			_saved.append(who)
			var basis_ := Basis(Vector3.UP, _home.yaw)
			people.move_to(id, [_garden + basis_ * Vector3((_saved.size() - 2) * 1.3, 0, 1.0)], 2.0)
	if _cat_with:
		_cat.global_position = player.global_position + Vector3.UP * 1.45 + Basis(Vector3.UP, player.yaw) * Vector3(-0.35, 0, 0.1)
		_cat.rotation.y = player.yaw
		if player.global_position.distance_to(_garden) < DROP and not inside:
			_cat_with = false
			_cat_done = true
			_cat.global_position = _garden


func _hot(at: Vector3) -> bool:
	for f: Dictionary in _fires:
		if f.left > 0.0 and not f.out and f.node.global_position.distance_to(at) < 3.4:
			return true
	return false


## E у человека или кота
func ask(pos: Vector3) -> Dictionary:
	var best := {}
	for who: String in WHO:
		if who in _saved or who in _follow:
			continue
		var d: float = pos.distance_to(_spots[who])
		if d < TAKE and (best.is_empty() or d < best.dist):
			var hot := _hot(_spots[who])
			best = {dist = d, wait = hot, text = Words.t("Сначала потуши огонь рядом" if hot else "вывести из дома"), call = func() -> void:
				if not _hot(_spots[who]):
					_follow.append(who)}
	if not _cat_with and not _cat_done and pos.distance_to(_at(CAT)) < TAKE:
		var early := _saved.size() < WHO.size()
		best = {dist = 0.1, wait = early, text = Words.t("Сначала выведи людей" if early else "взять кота"), call = func() -> void:
			if not early:
				_cat_with = true}
	return best


## что делать сейчас: одна строка и одна метка
func _words(outs: Array, ins: Array, inside: bool, phone: bool, me: Vector3) -> void:
	if not outs.is_empty():
		var f := _nearest(outs, me)
		_hint(Words.keys(Words.t("Держи {water}: вода"), phone))
		if not inside:
			_ctx.goal("Вернись в пожарную машину: огонь снаружи", _ctx.cars.get_car("taxi").global_position)
		elif f.node.global_position.distance_to(me) > CANNON:
			_ctx.goal("Подъедь ближе к дому", f.node.global_position)
		else:
			_ctx.goal(Words.f("Туши дом из пушки: осталось %d", [outs.size()]), f.node.global_position)
		return
	if inside:
		_ctx.goal("Выйди из машины и зайди в дом", _at(Vector3(0, 0, -H.z / 2)))
		return
	if not _follow.is_empty() and (_follow.size() + _saved.size() == WHO.size() or ins.is_empty()) or _cat_with:
		_ctx.goal("Отведи в сад, подальше от огня", _garden)
		return
	if not ins.is_empty():
		var f := _nearest(ins, me)
		_hint(Words.keys(Words.t("Держи {water}: огнетушитель"), phone))
		_ctx.goal(Words.f("Туши огонь в комнатах: осталось %d", [ins.size()]), f.node.global_position)
		return
	for who: String in WHO:
		if who not in _saved and who not in _follow:
			_ctx.goal(Words.keys(Words.t("Выведи людей: {take} рядом с человеком"), phone), _spots[who])
			return
	if _cat_done:
		_ctx.goal(Words.t("Все спасены"), _garden)
	else:
		_ctx.goal("Остался кот!", _at(CAT))


func map_marks() -> Array:
	return [{text = "С", pos = _garden, color = Color(0.45, 0.86, 0.5)}]


# ---------- робот-игрок ----------

## путь внутри дома: через дверь, коридор и середину комнаты
func _way(from: Vector3, to: Vector3) -> Vector3:
	var inv := Basis(Vector3.UP, _home.yaw).inverse()
	var a: Vector3 = inv * (from - _home.pos * U.STUD)
	var b: Vector3 = inv * (to - _home.pos * U.STUD)
	var room := H.x / 3.0
	var in_a := absf(a.x) < H.x / 2 and absf(a.z) < H.z / 2
	var in_b := absf(b.x) < H.x / 2 and absf(b.z) < H.z / 2
	var hall := -3.9
	var ra: float = clampf(roundf(a.x / room), -1, 1) * room
	var rb: float = clampf(roundf(b.x / room), -1, 1) * room
	if not in_a and in_b:
		return _at(Vector3(0, 0.1, hall)) if absf(a.x) < 1.0 and a.z > -8.0 else _at(Vector3(0, 0.1, -7.4))
	if in_a and a.z > Props.BACK + 0.2 and (not in_b or b.z < Props.BACK or absf(ra - rb) > 1.0): # из комнаты в коридор
		return _at(Vector3(ra, 0.1, hall)) if absf(a.x - ra) < 0.6 else _at(Vector3(ra, 0.1, maxf(a.z, Props.BACK + 1.0)))
	if in_a and not in_b:
		return _at(Vector3(0, 0.1, -7.6)) if absf(a.x) < 0.5 else _at(Vector3(0, 0.1, hall))
	if in_a and in_b and a.z < Props.BACK + 0.2 and b.z > Props.BACK:
		return _at(Vector3(rb, 0.1, Props.BACK + 1.2)) if absf(a.x - rb) < 0.5 else _at(Vector3(rb, 0.1, hall))
	return to


func bot() -> Array:
	var player: Node3D = _ctx.game.sys("player")
	var me := player.global_position
	var outs := _alive(true)
	var ins := _alive(false)
	if not outs.is_empty():
		return ["aim", outs[0].node.global_position, "attack"]
	if _ctx.cars.player_in_taxi():
		return ["tap", "interact", 2.0]
	if not _follow.is_empty() and ins.is_empty() and _follow.size() + _saved.size() == WHO.size() or _cat_with:
		return ["walk", _way(me, _garden), 0.4]
	if not ins.is_empty():
		var f := _nearest(ins, me)
		for g: Dictionary in ins: # сначала тот, до которого не надо идти сквозь огонь
			if f.is_empty() or _way(me, g.node.global_position) == g.node.global_position:
				f = g
		if me.distance_to(f.node.global_position) < 3.4 and _way(me, f.node.global_position) == f.node.global_position:
			return ["aim", f.node.global_position, "attack"]
		return ["walk", _way(me, f.node.global_position), 0.3]
	for who: String in WHO:
		if who not in _saved and who not in _follow:
			return ["tap", "interact", 1.0] if me.distance_to(_spots[who]) < 1.6 else ["walk", _way(me, _spots[who]), 0.3]
	return ["tap", "interact", 1.0] if me.distance_to(_at(CAT)) < 1.6 else ["walk", _way(me, _at(CAT)), 0.3]


func cleanup() -> void:
	for f: Dictionary in _fires:
		if is_instance_valid(f.node):
			f.node.queue_free()
	for node: Node in [_cat, _jet, _jet2, _tool]:
		if is_instance_valid(node):
			node.queue_free()
	_ctx.story.fire_taken(_won)
	if not _won: # повтор: дом снова горит до начала этапа
		_ctx.story._rest_home()
	for who: String in WHO:
		if who != "zulfiya" or not _over:
			_ctx.crew.remove(who)
	var combat: Node = _ctx.game.sys("combat")
	if combat:
		combat.set_process_unhandled_input(true)
	var hud: Node = _ctx.game.sys("hud")
	if hud:
		hud.info("")
