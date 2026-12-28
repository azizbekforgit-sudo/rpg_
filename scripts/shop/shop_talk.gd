class_name ShopTalk
extends Node3D
## Голоса и звуки магазина. Фразы: assets/korzinka/shop_talk.json, записи: assets/sounds/npc2/<голос>_<повод>_<n>.ogg.
## Записи нет: остаётся подпись. Звать: shop.folk.talk.say(id, "k_hello", "f1"), shop.folk.talk.sound("beep", место).

const FILE := "res://assets/korzinka/shop_talk.json"
const VOICE := "res://assets/sounds/npc2/%s_%s_%d.ogg"
const SOUND := "res://assets/korzinka/sounds/%s.ogg"
const MUSIC := "res://assets/music/estrada"
const Sounds := preload("res://scripts/game/sounds.gd")
const Talk := preload("res://scripts/people/npc_talk.gd")
const Words := preload("res://scripts/game/words.gd")
const HERO := -1
const RADIO := -2
# ===== что можно крутить =====
const HERO_GAP := 25.0 ## с: герой не чаще
const RADIO_GAP := [180.0, 240.0] ## с между объявлениями
const NEAR := 6.0 ## м: в одном месте покупатели говорят по одному
const TWO := 2 ## столько покупателей говорит сразу во всём зале
const REACH := 16.0 ## м: докуда слышно звук
const REACH_OF := {alarm = 60.0, chime = 25.0, door = 20.0}
const MUSIC_DB := -26.0
const FRIDGE := 0.35
const FRIDGES := 2 ## столько ближних холодильников гудит
const DEAR := 45000 ## сум: «ничего себе цена»
const CHEAP := 8000
const MUCH := 400000 ## сум в тележке: «многовато набрал»
const BREAD_NEAR := 4.5 ## м до пекаря
const SHOTS := {pc = 8, phone = 4}
# ==============================
## работники говорят всегда, покупатели уступают друг другу
const STAFF := ["k_hello", "k_bag", "k_total", "k_bye", "k_poor", "k_next", "k_weigh", "g_guard"]
## фразы, которых нет в файле: товар кончился. Только подпись
const MORE := {
	s_none = {m1 = [["Ie, qolmabdi-ku.", "Э, не осталось."]], f1 = [["Voy, tugabdi-ku!", "Ой, уже кончилось!"]]},
}

static var _data := {}

var shop: Node
var game: Game
var _last := {} ## голос -> последние "повод_n"
var _lines: Array = [] ## [{id, pos, until}] кто сейчас говорит
var _clock := 0.0
var _hero_at := -INF
var _radio_at := 0.0
var _was_in := false
var _shots: Array[AudioStreamPlayer3D] = []
var _loops := {} ## ключ -> AudioStreamPlayer3D
var _voice: AudioStreamPlayer
var _music: AudioStreamPlayer
var _fridges: Array = [] ## места холодильников в мире
var _slow := 0.0
var _seen := {} ## что герой уже заметил: {items, stage, bread, much, poor, guard}
var _shift := {} ## касса -> где была лента


static func data() -> Dictionary:
	if _data.is_empty():
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
		_data = got if got is Dictionary else {}
		_data.merge(MORE)
	return _data


static func lines(why: String, voice: String) -> Array:
	return data().get(why, {}).get(voice, [])


## голос, у которого есть слова на этот повод: свой, иначе того же пола; "" нет никого
static func voice_for(why: String, voice: String) -> String:
	var all: Dictionary = data().get(why, {})
	if all.has(voice):
		return voice
	for other: String in all:
		if other.left(1) == voice.left(1):
			return other
	return ""


static func path(why: String, voice: String, n: int) -> String:
	return VOICE % [voice, why, n]


func _ready() -> void:
	_radio_at = randf_range(40.0, 90.0)
	_voice = AudioStreamPlayer.new()
	_voice.bus = &"Voice"
	add_child(_voice)
	_music = AudioStreamPlayer.new()
	_music.bus = &"World"
	_music.volume_db = MUSIC_DB
	add_child(_music)
	for i in int(SHOTS.get(Game.quality, 8)):
		var p := AudioStreamPlayer3D.new()
		p.bus = &"World"
		add_child(p)
		_shots.append(p)


# ---------- слова ----------

## id жителя; -1 герой; -2 объявление в зале. n > 0: именно эта фраза
func say(id: int, why: String, voice := "", n := 0) -> void:
	if id == HERO:
		_hero(why, n)
	elif id == RADIO:
		_announce(why, n)
	else:
		_person(id, why, voice, n)


func _pick(why: String, voice: String, n: int) -> Dictionary:
	var list := lines(why, voice)
	if list.is_empty():
		return {}
	if n <= 0 or n > list.size():
		var recent: Array = _last.get_or_add(voice, [])
		var free := range(1, list.size() + 1).filter(func(i: int) -> bool: return "%s_%d" % [why, i] not in recent)
		n = free.pick_random() if not free.is_empty() else randi_range(1, list.size())
		recent.append("%s_%d" % [why, n])
		while recent.size() > 3:
			recent.pop_front()
	var uz: String = list[n - 1][0]
	return {uz = uz, ru = list[n - 1][1], file = path(why, voice, n), n = n, reason = why, voice = voice,
		sec = clampf(1.0 + uz.length() / 14.0, 1.5, 4.2)}


func _person(id: int, why: String, voice: String, n: int) -> void:
	var people: Node = game.sys("people") if game else null
	var npc: Variant = people.get_npc(id) if people else null
	if npc == null or npc.hp <= 0 or npc.state in ["Down", "Fall"]:
		return
	_lines = _lines.filter(func(l: Dictionary) -> bool: return l.until > _clock)
	if why not in STAFF:
		if _lines.size() >= TWO or _lines.any(func(l: Dictionary) -> bool: return l.pos.distance_to(npc.pos) < NEAR):
			return
	var own: String = voice if voice != "" else Talk.voice_of(npc.model, npc.stat, npc.role)
	var line := _pick(why, voice_for(why, own), n)
	if line.is_empty():
		return
	_lines = _lines.filter(func(l: Dictionary) -> bool: return l.id != id)
	_lines.append({id = id, pos = npc.pos, until = _clock + line.sec})
	people.spoke.emit(id, line) # подпись рисует hud, запись играет sounds


## сюжет говорит своё: в миссии герой в магазине молчит
func _story_busy() -> bool:
	var story: Node = game.sys("story") if game else null
	return story != null and story.busy()


func _hero(why: String, n: int) -> void:
	if _clock - _hero_at < HERO_GAP or _story_busy():
		return
	var line := _pick(why, "player", n)
	if line.is_empty():
		return
	_hero_at = _clock
	_show("player", line)


func _announce(why: String, n: int) -> void:
	if _story_busy():
		return
	var line := _pick(why, "host", n)
	if line.is_empty():
		return
	sound("chime", _center(), 0.6)
	_show(str(shop.data.place.name) if shop else "", line)


func _show(who: String, line: Dictionary) -> void:
	var hud: Node = game.sys("hud") if game else null
	if hud:
		hud.say(who, line.uz if Words.uz else line.ru)
	if ResourceLoader.exists(line.file):
		_voice.stream = load(line.file)
		_voice.play()


# ---------- звуки ----------

## все записи звука: beep.ogg или take_1.ogg, take_2.ogg …
static func _stream(name_: String) -> AudioStream:
	if ResourceLoader.exists(SOUND % name_):
		return load(SOUND % name_)
	var list := []
	var i := 1
	while ResourceLoader.exists(SOUND % ("%s_%d" % [name_, i])):
		list.append(SOUND % ("%s_%d" % [name_, i]))
		i += 1
	return load(list.pick_random()) if not list.is_empty() else null


func _far(pos: Vector3) -> float:
	var focus: Node3D = game.focus() if game else null
	return focus.global_position.distance_to(pos) if focus else INF


## короткий звук в месте мира. Имена: файлы assets/korzinka/sounds без номера
func sound(name_: String, pos: Vector3, volume := 1.0) -> void:
	var reach: float = REACH_OF.get(name_, REACH)
	if volume <= 0.0 or not is_inside_tree() or _far(pos) > reach:
		return
	var stream := _stream(name_)
	if stream == null:
		return
	var best: AudioStreamPlayer3D = _shots[0]
	for p in _shots: # свободный, иначе самый дальний от героя
		if not p.playing:
			best = p
			break
		if _far(p.global_position) > _far(best.global_position):
			best = p
	_set_up(best, stream, pos, volume, reach)
	best.play()


static func _set_up(p: AudioStreamPlayer3D, stream: AudioStream, pos: Vector3, volume: float, reach: float) -> void:
	p.stream = stream
	p.unit_size = maxf(1.5, reach / 8.0)
	p.max_distance = reach
	p.volume_db = linear_to_db(volume)
	p.global_position = pos


## длинный звук (лента, колёса): зови, пока звучит, со своим ключом. volume 0: замолчать
func loop(key: String, name_: String, pos: Vector3, volume := 1.0, pitch := 1.0) -> void:
	var p: AudioStreamPlayer3D = _loops.get(key)
	if volume <= 0.01 or _far(pos) > REACH:
		if p:
			p.queue_free()
			_loops.erase(key)
		return
	if p == null:
		var stream := _stream(name_)
		if stream == null or not is_inside_tree():
			return
		stream = stream.duplicate()
		if stream is AudioStreamOggVorbis:
			stream.loop = true
		p = AudioStreamPlayer3D.new()
		p.bus = &"World"
		add_child(p)
		_loops[key] = p
		_set_up(p, stream, pos, volume, REACH)
		p.play(randf() * maxf(0.0, stream.get_length() - 0.1))
	p.volume_db = linear_to_db(volume)
	p.pitch_scale = pitch
	p.global_position = pos


func _center() -> Vector3:
	return shop.at([-1.0, 3.5, 2.0]) if shop else Vector3.ZERO


# ---------- зал ----------

## холодильники стоят там, где лежит молочное и мороженое: по точке на 4 м
func _find_fridges() -> void:
	for r: Dictionary in shop.data.get("runs", []):
		if r.zone in ["dairy", "frozen", "drinks"]:
			var at: Vector3 = shop.at(r.at)
			if not _fridges.any(func(p: Vector3) -> bool: return p.distance_to(at) < 4.0):
				_fridges.append(at)


func _hum(on: bool) -> void:
	if _fridges.is_empty() and shop:
		_find_fridges()
	var near := _fridges.duplicate()
	near.sort_custom(func(a: Vector3, b: Vector3) -> bool: return _far(a) < _far(b))
	for i in _fridges.size():
		var at: Vector3 = _fridges[i]
		loop("fridge%d" % i, "fridge", at, FRIDGE if on and near.find(at) < FRIDGES else 0.0)


func _play_music(on: bool) -> void:
	if not on:
		_music.stop()
		return
	if _music.playing:
		return
	var songs := []
	for f: String in ResourceLoader.list_directory(MUSIC):
		if f.get_extension().to_lower() in ["ogg", "mp3"]:
			songs.append(MUSIC.path_join(f))
	if not songs.is_empty():
		_music.stream = load(songs.pick_random())
		_music.play()


## что сказать герою: номер фразы h_hero или 0. now и was: {cart, items, last, total, stage, bread, poor, guard, taxi}
static func hero_line(now: Dictionary, was: Dictionary) -> int:
	if now.guard and not was.get("guard", false):
		return 13
	if now.poor and not was.get("poor", false):
		return 12
	if now.stage != was.get("stage", ""):
		match now.stage:
			"unload": return 9
			"card": return 10
			"pack": return 11
	if now.stage != "":
		return 0
	if now.items > was.get("items", 0):
		if now.last >= DEAR:
			return 7
		if now.total >= MUCH and was.get("total", 0) < MUCH:
			return 8
		if now.last <= CHEAP:
			return 6
		return [3, 4, 5].pick_random() if randf() < 0.35 else 0
	if now.bread and not was.get("bread", false):
		return 2
	if now.cart and not was.get("cart", false):
		return 14 if now.taxi else 1
	return 0


func _look_at_hero(pos: Vector3) -> void:
	var hero: Node = shop.hero
	var till: Node = shop.till
	var cart: Variant = hero.get("cart") if hero else null
	var now := {cart = is_instance_valid(cart), items = 0, last = 0, total = 0, stage = "", poor = false, guard = false, taxi = false, bread = false}
	if now.cart:
		now.items = cart.items.size()
		now.total = cart.total()
		if now.items > 0:
			now.last = int(shop.data.goods[cart.items[-1].id].price)
	if till:
		now.stage = till.hero_bill().get("stage", "")
		if now.stage == "pay" and till.pay and till.pay._how == "card":
			now.stage = "card"
		now.poor = till.pay != null and till.pay._poor > 0.0
		now.guard = till.get_children().any(func(k: Node) -> bool: return k is ShopGuard and k._on)
	var taxi: Node = game.sys("taxi")
	now.taxi = taxi != null and taxi.working()
	for w: Dictionary in shop.data.staff:
		if w.role == "baker":
			now.bread = shop.at(w.at).distance_to(pos) < BREAD_NEAR
	var n := hero_line(now, _seen)
	_seen = now
	if n > 0:
		say(HERO, "h_hero", "player", n)


## лента слышна, пока едет
func _belts() -> void:
	if shop.till == null:
		return
	for id: int in shop.till.lanes:
		var lane: Dictionary = shop.till.lanes[id]
		var rides: bool = not is_equal_approx(lane.shift, _shift.get(id, lane.shift))
		_shift[id] = lane.shift
		loop("belt%d" % id, "belt", shop.at(lane.d.at) + Vector3.UP * 0.8, 0.4 if rides else 0.0)


## раз в полсекунды: вошёл или вышел, гул, музыка, объявления
func _tick() -> void:
	var focus: Node3D = game.focus()
	if shop == null or focus == null:
		return
	var here: bool = shop.inside(focus.global_position)
	if here and not _was_in:
		sound("chime", focus.global_position + Vector3.UP * 2.0, 0.7)
	_was_in = here
	_hum(here)
	_belts()
	if here:
		_look_at_hero(focus.global_position)
	else:
		_seen = {}
	var open: bool = shop.folk == null or shop.folk.open()
	_play_music(here and open)
	if here and open and _clock >= _radio_at:
		_radio_at = _clock + randf_range(RADIO_GAP[0], RADIO_GAP[1])
		say(RADIO, "a_radio")


func _physics_process(dt: float) -> void:
	_clock += dt
	_slow -= dt
	if _slow <= 0.0 and game and game.is_ready:
		_slow = 0.5
		_tick()
