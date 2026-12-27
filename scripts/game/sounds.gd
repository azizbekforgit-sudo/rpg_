extends Node
## Звук игры: фон города, шаги, драка, люди, предметы, экран. Мотор и шины у car_extras.gd, он берёт файлы отсюда.
## Файлы и запросы: docs/plan5/SOUNDS.md, делает tools/plan5_sounds.py. Нет файла: звук молча пропускается.

# ===== что можно крутить =====
const BUS_DB := {Cars = -3.0, People = 0.0, World = -5.0, Voice = 2.0, Screen = -6.0} ## громкость шин, дБ
const DUCK_DB := -10.0 ## насколько тише всё остальное, пока говорят
const ECHO := &"Echo" ## шина шагов в подъезде
const DUCK_TIME := 0.25 ## с: за сколько стихает и возвращается
## сколько звучит сразу: фон, петли машин, короткие. Ещё один звук экрана и одна реплика сюжета: 24 на ПК, 12 на телефоне
const SHARE := {pc = {beds = 4, cars = 9, shots = 9}, phone = {beds = 2, cars = 4, shots = 4}}
const PLAYER_CAR := {pc = 5, phone = 3} ## из петель машин достаётся машине игрока
const CAR_REACH := 90.0 ## м: дальше мотор чужой машины не слышно
const STEP_PLAYER := 0.55
const STEP_PEOPLE := 0.4
const STEP_REACH := 14.0 ## м: дальше шаги жителей не слышно
const RUN_FROM := 5.5 ## м/с: шаг становится бегом
const TALK := 0.9 ## голос жителя
const CHILD_PITCH := 1.2 ## дети говорят взрослыми голосами выше
const HORN_KEY := KEY_G ## гудок
## слышно до, м (по началу имени); остальное DEFAULT_REACH
const REACH := {step = 18.0, run = 26.0, cloth = 8.0, swing = 14.0, hit = 35.0, block = 25.0, fall = 25.0, jump = 14.0, land = 18.0, crash = 160.0, glass = 60.0,
	scrape = 60.0, prop = 90.0, horn = 110.0, start = 35.0, brake = 60.0, door = 30.0, blinker = 8.0, dog = 90.0, radio = 25.0, scream = 80.0, gun = 250.0,
	npc = 28.0, sigh = 8.0, bike = 18.0, kid = 16.0}
const DEFAULT_REACH := 30.0
const PITCH := 0.07 ## разброс высоты у коротких
const SHOUT_REACH := 45.0 ## м: докуда слышно крик из npc2
const TALK_REACH := 14.0 ## м: обычную речь
const SHOUTS := ["crash_shout", "honk_wait", "cut_off", "red_run"]
const AIR_CUTOFF := 9000.0 ## Гц: фильтр на расстоянии
const CAB_CUTOFF := 2800.0 ## Гц: голос из закрытой машины глуше
## фон: громкость на полной силе
const BEDS := {city_day = 0.5, city_night = 0.4, wind = 0.35, leaves = 0.5, birds = 0.5, crickets = 0.45, water = 0.6, fountain = 0.9, crowd = 0.5, bazaar = 0.8,
	cafe = 0.7, shop = 0.6, park = 0.55, station = 0.7, construction = 0.7, fir = 0.6, siren_ambulance = 0.5, hose = 0.9, fire = 1.0}
# ==============================

## звуки телефона: screen(имя). Звонок заказа это готовый "phone", щелчок это щелчок меню
const ALIAS := {phone_tap = "ui_click"}
## без файла, делаются кодом: [Гц, начало с, длина с]
const TONES := {
	phone_out = [[520.0, 0.0, 0.05], [780.0, 0.06, 0.07]],
	phone_in = [[780.0, 0.0, 0.05], [520.0, 0.06, 0.07]],
	phone_msg = [[1175.0, 0.0, 0.09], [1568.0, 0.11, 0.18]],
	phone_dial = [[425.0, 0.0, 0.8], [425.0, 1.6, 0.8], [425.0, 3.2, 0.8]], ## гудки вызова, оборвать: hush
	## звонок клиента: своя весёлая мелодия на 2 с, оборвать: hush
	phone_ring = [[659.0, 0.0, 0.18], [880.0, 0.2, 0.18], [1109.0, 0.4, 0.28], [988.0, 0.75, 0.18], [1109.0, 0.95, 0.18], [1319.0, 1.15, 0.28], [880.0, 1.5, 0.45]],
}
const RATE := 22050

const NAMES := ["step", "swing", "hit", "block", "money", "city"] ## старые файлы: играют, если нового нет
const NEW := {step = "step_asphalt"}
const SCREEN := ["ui", "money", "star", "success", "fail", "phone"]
const SCREENS := 4 ## столько экранных звуков звучит сразу: победа, деньги, звезда и щелчок не рвут друг друга
const KIND := ["asphalt", "tile", "grass", "wood"]
const WOOD := ["Mansion", "SportPalace", "Farhod", "new_bolalar_teatri"] ## внутри деревянный пол
## места: [x, z (м), до скольких метров слышно, что]
const SPOTS := [[-31.0, -114.0, 45.0, "fountain"], [-499.0, -296.0, 170.0, "water"], [-499.0, -296.0, 220.0, "park"], [-31.0, -114.0, 90.0, "park"],
	[537.0, -321.0, 100.0, "bazaar"], [690.0, 1322.0, 60.0, "bazaar"], [1929.0, 3328.0, 90.0, "station"], [0.0, 48.0, 60.0, "fir"], [700.0, 1151.0, 70.0, "construction"],
	[1051.0, 796.0, 60.0, "park"]]
const NEAR_3D := ["fountain", "construction", "hose", "fire", "fir"] ## слышно, с какой стороны
const DAY_ONLY := ["bazaar", "park", "construction"]
## номера моделей женщин в people.json: по ним выбирается голос
const WOMEN := [1, 3, 5, 8, 10, 14, 16, 18, 20, 23, 25, 26, 28, 29, 31, 34, 37, 39, 41, 43, 45, 48, 50, 52, 55, 57, 59, 61, 63, 64, 66, 68, 71, 73, 74, 76, 78, 80, 81, 82,
	84, 87, 92, 93, 95, 98, 99, 100, 105, 107, 108, 109, 114, 116, 118, 120, 122, 125, 126, 127, 128, 129, 132]
const VOICES := {m = ["m1", "m2", "m3", "m4"], f = ["f1", "f2"], old_m = ["m5"], old_f = ["f3"]}
## у этих ролей свои слова, их озвучил один голос на пол
const ROLE_VOICE := {seller = {m = "m5", f = "f1"}, taxi = {m = "m1"}, police = {m = "m2", f = "f2"}}

static var _files := {} ## имя -> [AudioStream]
static var _map := PackedByteArray() ## покрытие: 2 бита на метр
static var _map_box := Rect2i()
static var _gain := {} ## шина -> поправка игрока, дБ (ползунки меню)
static var _duck := 0.0

var game: Game
var _shots: Array[AudioStreamPlayer3D] = []
var _beds := {} ## имя -> {player, now, want}
var _screens: Array[AudioStreamPlayer] = [] ## экранные звуки, раньше начатый первым
var _clock := 0.0
var _slow := 0.0
var _fast := 0.0
var _gate := {} ## что -> когда звучало
var _tired := 0.0
var _dog_at := 20.0
var _radio_at := 0.0
var _ambulance := {} ## кому едет скорая -> когда услышали
var _seen := {goal = "", marker = null, title = ""}
var _bikes: Node ## bike_sounds.gd
var _stars := 0


# ===== громкость =====

## заводская из default_bus_layout.tres (те же числа в BUS_DB) + ползунок + приглушение, пока говорят
static func bus_db(n: String) -> float:
	return BUS_DB[n] + float(_gain.get(n, 0.0)) + (DUCK_DB * _duck if n in ["Cars", "People", "World"] else 0.0)


## ползунки меню, 0–1
static func levels(voice: float, cars: float, other: float) -> void:
	var want := {Voice = voice, Cars = cars, People = other, World = other, Screen = other}
	for n: String in want:
		_gain[n] = linear_to_db(maxf(float(want[n]), 0.0001))
		var i := AudioServer.get_bus_index(n)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, bus_db(n))


# ===== файлы =====

## м между шагами
static func stride(speed: float) -> float:
	return Pose.cycle_length(speed / U.STUD) * U.STUD / 2.0


## все варианты звука: name.ogg (петля), name_1.wav …, старый name.wav
static func files(name_: String) -> Array:
	if not _files.has(name_):
		var list := []
		var dir := "res://assets/sounds/"
		if ResourceLoader.exists(dir + name_ + ".ogg"):
			var loop: AudioStreamOggVorbis = load(dir + name_ + ".ogg")
			loop.loop = not (name_.begins_with("npc/") or name_.begins_with("kid/"))
			list.append(loop)
		var i := 1
		while ResourceLoader.exists("%s%s_%d.wav" % [dir, name_, i]):
			list.append(load("%s%s_%d.wav" % [dir, name_, i]))
			i += 1
		if list.is_empty() and ResourceLoader.exists(dir + name_ + ".wav"):
			list.append(load(dir + name_ + ".wav"))
		if list.is_empty() and ALIAS.has(name_):
			list = files(ALIAS[name_])
		if list.is_empty() and TONES.has(name_):
			list.append(tone(TONES[name_]))
		_files[name_] = list
	return _files[name_]


## звук из синусов: у каждого куска мягкие начало и конец, без щелчков
static func tone(parts: Array) -> AudioStreamWAV:
	var end := 0.0
	for p: Array in parts:
		end = maxf(end, p[1] + p[2])
	var data := PackedByteArray()
	data.resize(int(end * RATE) * 2)
	for p: Array in parts:
		var first := int(p[1] * RATE)
		var count := mini(int(p[2] * RATE), data.size() / 2 - first)
		for i in count:
			var soft := minf(1.0, minf(i, count - i) / (0.008 * RATE))
			data.encode_s16((first + i) * 2, int(sin(TAU * p[0] * i / RATE) * soft * 9000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	return out


static func pick(name_: String) -> AudioStream:
	var list := files(name_)
	return list.pick_random() if not list.is_empty() else null


static func of(table: Dictionary) -> Variant:
	return table[Game.quality if table.has(Game.quality) else "pc"]


## что под ногами по карте: 0 асфальт, 1 плитка, 2 трава, 3 дерево
static func ground(pos: Vector3) -> int:
	if _map.is_empty():
		var raw := FileAccess.get_file_as_bytes("res://assets/sounds/surfaces.dat")
		if raw.size() < 17:
			return 0
		_map_box = Rect2i(raw.decode_s32(0), raw.decode_s32(4), raw.decode_s32(8), raw.decode_s32(12))
		_map = raw.slice(16).decompress(_map_box.size.x * _map_box.size.y / 4, FileAccess.COMPRESSION_GZIP)
	var p := Vector2i(floori(pos.x), floori(pos.z))
	if _map.is_empty() or not _map_box.has_point(p):
		return 2
	var i := (p.y - _map_box.position.y) * _map_box.size.x + p.x - _map_box.position.x
	return (_map[i >> 2] >> ((i & 3) * 2)) & 3


func surface(pos: Vector3) -> String:
	var rooms := game.sys("rooms")
	var place: String = rooms.at(pos) if rooms else ""
	if place != "" and not place.begins_with("new_park") and not place.begins_with("new_bog"):
		return "wood" if rooms.place(place).get("kind", "") in WOOD else "tile"
	return "tile" if pos.y > 1.5 else KIND[ground(pos)]


# ===== запуск =====

func _ready() -> void:
	for n: String in BUS_DB:
		if AudioServer.get_bus_index(n) < 0: # раскладка шин не загрузилась
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, n)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(n), bus_db(n))
	if AudioServer.get_bus_index(ECHO) < 0: # эхо подъезда, громкость от шины людей
		AudioServer.add_bus()
		var bus := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, ECHO)
		AudioServer.set_bus_send(bus, &"People")
		var reverb := AudioEffectReverb.new()
		reverb.room_size = 0.45
		reverb.damping = 0.2
		reverb.wet = 0.35
		reverb.dry = 0.9
		AudioServer.add_bus_effect(bus, reverb)
	for i in int(SHARE.pc.shots):
		var p := AudioStreamPlayer3D.new()
		p.attenuation_filter_cutoff_hz = AIR_CUTOFF
		add_child(p)
		_shots.append(p)
	for i in SCREENS:
		var s := AudioStreamPlayer.new()
		s.bus = &"Screen"
		s.process_mode = Node.PROCESS_MODE_ALWAYS # меню и пауза
		add_child(s)
		_screens.append(s)
	if not InputMap.has_action("horn"):
		InputMap.add_action("horn")
		var key := InputEventKey.new()
		key.physical_keycode = HORN_KEY
		InputMap.action_add_event("horn", key)


func start() -> void:
	CarExtras.sounds = self
	_bikes = preload("res://scripts/world/bike_sounds.gd").new()
	_bikes.sounds = self
	add_child(_bikes)
	_link("combat", "effect", _on_fight)
	_link("props", "knocked", _on_knocked)
	_link("wanted", "changed", _on_stars)
	_link("player", "stepped", _on_step)
	_link("player", "jumped", func() -> void: play("jump", game.focus().global_position, 0.5))
	_link("player", "landed", _on_landed)
	_link("people", "said", _on_said)
	_link("people", "spoke", _on_spoke)
	_link("people", "stimulus", _on_stimulus)
	var people := game.sys("people")
	var view: Object = people.get("view") if people else null
	if view and view.has_signal("stepped"):
		view.stepped.connect(_on_people_step)
	get_tree().node_added.connect(_on_node)
	for b: Node in get_tree().root.find_children("*", "BaseButton", true, false): # главное меню уже открыто
		_on_node(b)


func _link(system: String, signal_: String, call: Callable) -> void:
	var s := game.sys(system) if game else null
	if s and s.has_signal(signal_):
		s.connect(signal_, call)


## любая кнопка меню щёлкает
func _on_node(n: Node) -> void:
	if n is Bike and _bikes:
		_bikes.watch(n)
	if n is BaseButton and not n.has_meta("clicks"): # кнопку могли вынуть и вернуть
		n.set_meta("clicks", true)
		n.pressed.connect(screen.bind("ui_click", 0.8))


# ===== короткие звуки =====

func play(name_: String, pos: Vector3, volume := 1.0, bus := &"World", pitch := 1.0) -> void:
	if volume <= 0.0 or not is_inside_tree():
		return
	var head := name_.get_slice("_", 0).get_slice("/", 0)
	if head in SCREEN:
		screen(name_, volume)
		return
	var stream := pick(NEW.get(name_, name_))
	if stream == null:
		stream = pick(name_)
	var focus: Node3D = game.focus() if game else null
	if stream == null or focus == null:
		return
	var reach: float = REACH.get(head, DEFAULT_REACH)
	var shift := 1.0 if head in ["npc", "kid"] else randf_range(1.0 - PITCH, 1.0 + PITCH) # голос человека не меняем
	_shot(stream, pos, reach, volume, bus, pitch * shift)


## свободный источник, иначе самый дальний из звучащих; дальше reach не играем
func _shot(stream: AudioStream, pos: Vector3, reach: float, volume: float, bus: StringName, pitch: float, cutoff := AIR_CUTOFF) -> void:
	var focus: Node3D = game.focus() if game else null
	if stream == null or focus == null:
		return
	var far := focus.global_position.distance_to(pos) / reach
	if far >= 1.0:
		return
	var best: AudioStreamPlayer3D = null
	var worst := far
	for i in int(of(SHARE).shots): # свободный, иначе самый дальний из звучащих
		var p := _shots[i]
		if not p.playing:
			best = p
			break
		if p.get_meta("far", 0.0) > worst:
			worst = p.get_meta("far")
			best = p
	if best == null:
		return
	best.stream = stream
	best.bus = bus
	best.unit_size = maxf(1.5, reach / 9.0)
	best.max_distance = reach
	best.volume_db = linear_to_db(volume)
	best.pitch_scale = pitch
	best.attenuation_filter_cutoff_hz = cutoff
	best.set_meta("far", far)
	best.global_position = pos
	best.play()


## гудок из места pos. style: "short", "double", "long" (нервный, 1,2 с). Тон свой у каждого id
func honk(pos: Vector3, kind: String, id: int, style := "short") -> void:
	var motor := CarExtras.motor(kind)
	var tail: String = motor if motor in ["mini", "truck"] else "sedan"
	var tone := 0.85 + 0.3 * fposmod(id * 0.618034, 1.0)
	var stream := pick(("horn_long_" if style == "long" else "horn_") + tail)
	_shot(stream, pos, REACH.horn, 0.9, &"Cars", tone)
	if style == "double":
		get_tree().create_timer(0.45, false).timeout.connect(func() -> void: _shot(stream, pos, REACH.horn, 0.9, &"Cars", tone))


func screen(name_: String, volume := 1.0) -> void:
	var stream := pick(name_)
	if stream == null:
		return
	var free := _screens.filter(func(p: AudioStreamPlayer) -> bool: return not p.playing)
	var s: AudioStreamPlayer = _screens[0] if free.is_empty() else free[0] # все заняты: обрываем самый старый
	_screens.erase(s)
	_screens.append(s)
	s.stream = stream
	s.volume_db = linear_to_db(volume)
	s.play()


## оборвать экранный звук (гудки, когда ответили или положили трубку)
func hush(name_: String) -> void:
	var list := files(name_)
	for s: AudioStreamPlayer in _screens:
		if s.stream in list:
			s.stop()


## не чаще раза в sec
func _once(key: String, sec: float) -> bool:
	if _clock - _gate.get(key, -INF) < sec:
		return false
	_gate[key] = _clock
	return true


# ===== люди =====

func _on_step(speed: float) -> void:
	var at := game.focus().global_position
	var run := speed > RUN_FROM
	var stair := _in_house(at) # подъезд: голый бетон с эхом
	play(("run_" if run else "step_") + ("tile" if stair else surface(at)), at, STEP_PLAYER * clampf(0.6 + speed * 0.06, 0.6, 1.1), ECHO if stair else &"People")
	if run and _once("cloth", 0.9):
		play("cloth", at + Vector3.UP, 0.35, &"People")


func _in_house(at: Vector3) -> bool:
	var city := game.sys("city") as Node
	var blocks := city.get_node_or_null("Blocks") as Blocks if city else null
	return blocks != null and blocks.inside(at)


func _on_people_step(pos: Vector3, speed: float) -> void:
	if game.focus().global_position.distance_to(pos) < STEP_REACH:
		play(("run_" if speed > RUN_FROM * 0.7 else "step_") + surface(pos), pos, STEP_PEOPLE, &"People")


## power: 0..1, как сильно приземлился
func _on_landed(power: float) -> void:
	var at := game.focus().global_position
	play("land", at, 0.4 + 0.6 * power, &"People")
	play("cloth", at + Vector3.UP, 0.4, &"People")


static func sex(model: int) -> String:
	return "f" if model in WOMEN else "m"


## голос человека один и тот же всю игру: пол и возраст по модели, дальше по номеру
static func voice(model: int, stat: String, role := "") -> String:
	var kind := sex(model)
	if ROLE_VOICE.get(role, {}).has(kind):
		return ROLE_VOICE[role][kind]
	var list: Array = VOICES["old_" + kind if stat == "old" else kind]
	return list[model % list.size()]


func _on_said(id: int, reason: String, n: int) -> void:
	var people := game.sys("people")
	var npc: Variant = people.get_npc(id)
	if npc == null:
		return
	var at: Vector3 = npc.pos + Vector3.UP * 1.6
	var who := voice(npc.model, npc.stat, npc.role)
	var line := posmod(n - 1, 4) + 1
	var own := "npc/%s_%s_%s_%d" % [who, npc.role, reason, line] # своя фраза роли
	var common := "npc/%s_%s_%d" % [who, reason, line]
	var high := CHILD_PITCH if npc.role == "child" else 1.0
	if not files(own).is_empty():
		play(own, at, TALK, &"Voice", high)
	elif not NpcLines.own(reason, npc.role): # чужие слова под подписью роли не говорим
		play(common, at, TALK, &"Voice", high)
	if reason == "panic" and randf() < 0.4 and _once("scream", 2.5):
		play("scream_" + sex(npc.model), at, 0.7, &"People")
	elif reason == "talk" and randf() < 0.25 and _once("laugh", 12.0):
		var from := at
		get_tree().create_timer(2.2, false).timeout.connect(func() -> void: play("laugh_" + sex(npc.model), from, 0.6, &"People"))
	elif reason == "argue" and randf() < 0.2 and _once("sigh", 10.0):
		var from := at
		get_tree().create_timer(2.0, false).timeout.connect(func() -> void: play("sigh_" + sex(npc.model), from, 0.7, &"People"))


## people.spoke: фраза из assets/sounds/npc2; нет файла: остаётся только подпись
func _on_spoke(id: int, line: Dictionary) -> void:
	var name_ := str(line.get("file", "")).get_file().get_basename()
	var path := "res://assets/sounds/npc2/%s.ogg" % name_
	var npc: Variant = game.sys("people").get_npc(id)
	if name_ == "" or npc == null or not ResourceLoader.exists(path):
		return
	var car: Variant = npc.ride if is_instance_valid(npc.ride) else null
	var at: Vector3 = (car.global_position if car else npc.pos) + Vector3.UP * 1.6
	var shout := SHOUTS.any(func(r: String) -> bool: return r in name_)
	_shot(load(path), at, SHOUT_REACH if shout else TALK_REACH, TALK * (0.85 if car else 1.0), &"Voice", CHILD_PITCH if npc.role == "child" else 1.0, CAB_CUTOFF if car else AIR_CUTOFF)


func _on_stimulus(kind: String, pos: Vector3, data: Dictionary) -> void:
	var victim: Variant = data.get("victim")
	var who := "m"
	if victim is Dictionary and victim.get("kind") == "npc":
		var npc: Variant = game.sys("people").get_npc(int(victim.get("id", 0)))
		who = sex(npc.model) if npc else "m"
	var at := pos + Vector3.UP * 1.5
	match kind:
		"hit":
			if _once("pain" + str(victim), 0.6):
				play("pain_" + who, at, 0.8, &"People")
		"carHit":
			play("hit_heavy", pos, 1.0, &"People")
			play("pain_" + who, at, 0.9, &"People")
			_fall(pos, 0.45)
		"down":
			_fall(pos, 0.3)
		"carRush", "bump":
			if _once("gasp" + str(victim), 4.0):
				play("gasp_" + who, at, 0.7, &"People")


func _fall(pos: Vector3, after: float) -> void:
	if _once("fall", 0.5):
		get_tree().create_timer(after, false).timeout.connect(func() -> void: play("fall", pos, 0.8, &"People"))


func _on_fight(fx: Dictionary) -> void:
	var combat := game.sys("combat")
	var at: Vector3 = combat.body(fx.key).get("pos", game.focus().global_position)
	if fx.get("what") == "swing":
		play("swing", at, 0.7, &"People")
	elif fx.get("what") == "dodge":
		play("cloth", at, 0.8, &"People")
	elif fx.get("what") == "react" and fx.get("damage", 0.0) > 0:
		var react := str(fx.get("react", ""))
		if str(fx.get("kind", "")) in ["block", "perfect"]:
			play("block", at, 0.8, &"People")
		else:
			play("hit_heavy" if react in ["fall", "down"] else "hit", at, 0.9, &"People")
		if react in ["fall", "down"]:
			_fall(at, 0.4)


# ===== предметы и службы =====

func _on_knocked(kind: String, pos: Vector3, kg: float, speed: float) -> void:
	var name_ := "prop_bin"
	if kind == "tree":
		name_ = "prop_tree"
	elif kind in ["bench", "tapchan", "meva_rastasi", "non_rastasi", "ziravorlar", "stol_tennisi"]:
		name_ = "prop_bench"
	elif kind != "bin" and (kg >= 88.0 or PropStrength.KINDS.has(kind)):
		name_ = "prop_pole"
	play(name_, pos, clampf(0.35 + speed / 20.0, 0.35, 1.0))


func _on_stars(n: int) -> void:
	if n > _stars:
		screen("star", 0.9)
		play("radio", game.focus().global_position + Vector3(6, 1, 0), 0.6)
	_stars = n


# ===== фон =====

## что звучит вокруг: имя -> [сила 0..1, место или null]
func around(at: Vector3) -> Dictionary:
	var out := {}
	var night := game.sys("night")
	var hour: float = night.hour if night else 12.0
	var day := smoothstep(5.5, 7.5, hour) * (1.0 - smoothstep(19.0, 21.0, hour))
	var rooms := game.sys("rooms")
	var inside: String = rooms.at(at) if rooms else ""
	var kind: String = rooms.place(inside).get("kind", "") if inside != "" else ""
	var open := 0.35 if kind != "" and not kind.begins_with("new_") else 1.0 # в помещении улица глуше
	var zone := NpcZones.zone_at(at)
	out.city_day = [day * open * (1.0 if zone == "avenue" else 0.65), null]
	out.city_night = [(1.0 - day) * open, null]
	var trees := 0
	var props := game.sys("props")
	if props:
		for p: Dictionary in props.near(at, 25.0):
			trees += int(p.kind == "tree")
	var green := clampf(trees / 6.0, 0.0, 1.0)
	out.leaves = [green * open, null]
	out.birds = [green * day * open, null]
	out.crickets = [(1.0 - day) * open * (0.4 + 0.6 * green), null]
	out.wind = [(1.0 - green) * open * (1.0 if ground(at) == 2 else 0.6), null]
	if kind == "Cafe" or kind == "FoodShop" or kind == "Tsum":
		out["cafe" if kind == "Cafe" else "shop"] = [1.0, null]
	if kind == "new_navoiy_vokzali_ichi":
		out.station = [1.0, null]
	for s: Array in SPOTS:
		var d := Vector2(at.x - s[0], at.z - s[1]).length()
		var power := clampf((s[2] - d) / (s[2] * 0.6), 0.0, 1.0) * (day if s[3] in DAY_ONLY else 1.0)
		if power > out.get(s[3], [0.0])[0]:
			out[s[3]] = [power, Vector3(s[0], 1.5, s[1]) if s[3] in NEAR_3D else null]
	var people := game.sys("people")
	if people and not out.has("bazaar"):
		out.crowd = [clampf((people.near(at, 14.0).size() - 4) / 8.0, 0.0, 1.0), null]
	_fire(out, at)
	_medics(out)
	return out


## миссия с пожаром: огонь у ближнего очага, вода у струи
func _fire(out: Dictionary, at: Vector3) -> void:
	var module := _module()
	var fires: Variant = module.get("_fires") if module else null
	if not fires is Array:
		return
	var best := 60.0
	for f: Variant in fires:
		if f is Dictionary and is_instance_valid(f.get("node")) and f.get("left", 0.0) > 0.0:
			var d: float = (f.node as Node3D).global_position.distance_to(at)
			if d < best:
				best = d
				out.fire = [1.0, (f.node as Node3D).global_position]
	var jet: Variant = module.get("_jet")
	if is_instance_valid(jet) and jet is Node3D and jet.visible:
		out.hose = [1.0, at + Vector3.UP]


## машины скорой в игре нет, врач приходит пешком: сирену слышно вдали, пока он едет
func _medics(out: Dictionary) -> void:
	var wanted := game.sys("wanted")
	var calls: Variant = wanted.get("_medics") if wanted else null
	if not calls is Dictionary:
		return
	for id: Variant in calls:
		if calls[id].get("sent", false) and not _ambulance.has(id):
			_ambulance[id] = _clock
	for id: Variant in _ambulance.keys():
		var age: float = _clock - _ambulance[id]
		if age < 9.0:
			out.siren_ambulance = [sin(age / 9.0 * PI), null]
		elif not calls.has(id):
			_ambulance.erase(id)


func _module() -> Object:
	var story := game.sys("story")
	var attempt: Variant = story.get("_attempt") if story else null
	var module: Variant = attempt.get("module") if attempt is Dictionary else null
	return module if is_instance_valid(module) else null


func _set_beds(at: Vector3) -> void:
	var want := around(at)
	var names: Array = want.keys().filter(func(n: String) -> bool: return want[n][0] > 0.03 and not files(n).is_empty())
	names.sort_custom(func(a: String, b: String) -> bool: return want[a][0] * BEDS[a] > want[b][0] * BEDS[b])
	names.resize(mini(names.size(), int(of(SHARE).beds)))
	for n: String in _beds:
		_beds[n].want = 0.0
	for n: String in names:
		if not _beds.has(n):
			var flat: bool = want[n][1] == null
			var p: Node = AudioStreamPlayer.new() if flat else AudioStreamPlayer3D.new()
			p.stream = pick(n)
			p.bus = &"World"
			if not flat:
				p.unit_size = 9.0
				p.max_distance = 90.0
			p.volume_db = -60.0
			add_child(p)
			_beds[n] = {player = p, now = 0.0, want = 0.0}
			p.play(randf() * p.stream.get_length())
		_beds[n].want = want[n][0] * BEDS[n]
		if _beds[n].player is AudioStreamPlayer3D and want[n][1] != null:
			_beds[n].player.global_position = want[n][1]


func _fade_beds(dt: float) -> void:
	for n: String in _beds.keys():
		var b: Dictionary = _beds[n]
		b.now = move_toward(b.now, b.want, dt * 0.5)
		if b.now <= 0.001 and b.want <= 0.0:
			b.player.queue_free()
			_beds.erase(n)
		else:
			b.player.volume_db = linear_to_db(maxf(b.now, 0.001))


# ===== машины: кому сколько петель =====

func _share_cars(at: Vector3) -> void:
	var left := int(of(SHARE).cars)
	var list := CarExtras.all.filter(func(e: CarExtras) -> bool: return e.loud())
	list.sort_custom(func(a: CarExtras, b: CarExtras) -> bool: return a.far_from(at) < b.far_from(at))
	for e: CarExtras in list:
		var most := 0
		if e.car.driver == "player":
			most = int(of(PLAYER_CAR))
		elif e.far_from(at) < CAR_REACH:
			most = 2 if e.siren else 1
		e.share = mini(most, left)
		left -= e.share


# ===== кадр =====

func _process(dt: float) -> void:
	_clock += dt
	if game == null or game.focus() == null:
		return
	_fade_beds(dt)
	_speech(dt)
	_fast -= dt
	if _fast <= 0.0:
		_fast = 0.2
		_share_cars(game.focus().global_position)
		_watch_hud()
		_breath(0.2)
	_slow -= dt
	if _slow <= 0.0:
		_slow = 0.6
		if game.is_ready:
			_set_beds(game.focus().global_position)
			_rare(game.focus().global_position)


## пока говорят, остальное тише; голос сюжета уходит на свою шину
func _speech(dt: float) -> void:
	var talking := false
	for owner_: Object in [game.sys("story"), _module()]:
		var v: Variant = owner_.get("_voice") if owner_ else null
		if is_instance_valid(v) and v is AudioStreamPlayer:
			if v.bus == &"Master":
				v.bus = &"Voice"
			talking = talking or v.playing
	var want := 1.0 if talking else 0.0
	if _duck == want:
		return
	_duck = move_toward(_duck, want, dt / DUCK_TIME)
	for n: String in ["Cars", "People", "World"]:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(n), bus_db(n))


## цель, метка, итог задания: у hud.gd сигналов нет, смотрим, что изменилось
func _watch_hud() -> void:
	var hud := game.sys("hud")
	if hud == null:
		return
	var title: Variant = hud.get("_title")
	var text := str(title[0]) if title is Array and title[3] > 0.0 else ""
	if text != "" and text != _seen.title:
		var red: Color = title[2]
		if red.r > 0.7 and red.g < 0.45:
			screen("fail")
		elif title[3] > 5.0: # так держится только итог задания
			screen("success")
	elif str(hud.get("_goal")) != _seen.goal and hud.get("_goal"):
		screen("ui_goal", 0.8)
	elif hud.get("_marker") != null and (_seen.marker == null or (hud.get("_marker") as Vector3).distance_to(_seen.marker) > 5.0):
		if _once("mark", 3.0): # движущаяся цель не пищит
			screen("ui_mark", 0.6)
	_seen = {goal = str(hud.get("_goal")), marker = hud.get("_marker"), title = text}


## набегался: остановился и выдохнул
func _breath(dt: float) -> void:
	var player := game.sys("player")
	if player == null or player.seated():
		_tired = 0.0
		return
	var speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	if speed > RUN_FROM:
		_tired = minf(_tired + dt, 12.0)
	elif _tired > 6.0 and speed < 1.0:
		_tired = 0.0
		play("sigh_m", player.global_position + Vector3.UP * 1.6, 0.6, &"People")
	else:
		_tired = maxf(0.0, _tired - dt)


## собаки во дворах и рация у полиции
func _rare(at: Vector3) -> void:
	if _clock > _dog_at:
		_dog_at = _clock + randf_range(25.0, 70.0)
		if NpcZones.zone_at(at) in ["yard", "dacha"]:
			var side := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			play("dog", at + side * randf_range(20.0, 45.0), 0.8)
	if _clock > _radio_at:
		for e: CarExtras in CarExtras.all:
			if e.car.kind == "police" and e.car.driver != "" and e.far_from(at) < 20.0:
				_radio_at = _clock + randf_range(7.0, 15.0)
				play("radio", e.car.global_position + Vector3.UP, 0.6)
				return
