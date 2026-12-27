extends Node
## Радио в машине: станции, эфир по часам игры, ведущая на Navoiy FM. Клавиши radio_next и radio_prev.
## Песни: assets/music/<станция>/ и music/<станция>/ рядом с игрой (свои песни Азиза). В памяти только та, что играет.

const Words := preload("res://scripts/game/words.gd")
const Sounds := preload("res://scripts/game/sounds.gd")
const MyRide := preload("res://scripts/game/my_ride.gd")
const STATIONS := {navoiy_fm = "Navoiy FM", estrada = "Estrada", yangi = "Yangi", rock = "Rock"}
const MIX := "mix" ## все подряд, жанры чередуются
const OFF := "off"
const BUS := &"Radio"
const GAIN_DB := -8.0 ## радио тише мотора и голосов
const DUCK_DB := -10.0 ## пока говорят
const HISS := 0.3 ## с шипения при смене станции
const NEAR := 3.0 ## м от своей машины: слышно целиком
const REACH := 15.0 ## м: дальше не слышно
const MUFFLE := 700.0 ## Гц: снаружи глухо
const HEARD := 20.0 ## м: реплика ближе приглушает радио
const SILENT := ["SHOW", "CHOICE", "MENU", "DEAD"] ## ролики, сценки, меню

var game: Game
var station := "navoiy_fm"

var _clock := 0.0 ## часы эфира: идут, пока идёт игра
var _files := {} ## станция -> [пути]; пусто, пока не смотрели папки
var _songs := {} ## станция -> [{path, len, title, host}]
var _air := {} ## станция -> {queue, start, songs, last, hosts}
var _player := AudioStreamPlayer.new()
var _hiss := AudioStreamPlayer.new()
var _key := "" ## что сейчас заряжено
var _wait := 0.0
var _duck := 0.0
var _talk := 0.0 ## с: рядом говорит житель
var _car: Car ## своя машина: из неё играет и после выхода
var _inside := false
var _show := false ## показать карточку, когда песня известна


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func start() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, &"Master")
		var low := AudioEffectLowPassFilter.new()
		low.cutoff_hz = MUFFLE
		AudioServer.add_bus_effect(i, low)
		AudioServer.set_bus_effect_enabled(i, 0, false)
	for p: AudioStreamPlayer in [_player, _hiss]:
		p.bus = BUS
		add_child(p)
	_hiss.stream = _noise()
	var save := game.sys("save")
	if save:
		station = str(save.take("radio", station))
	var people := game.sys("people")
	if people and people.has_signal("spoke"):
		people.spoke.connect(_on_spoke)


## место под новости вместо фразы ведущей; новости будут позже
func news() -> AudioStream:
	return null


# ---------- станции и песни ----------

static func _own_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://music")
	return OS.get_executable_path().get_base_dir().path_join("music")


static func _audio(file: String) -> bool:
	return file.get_extension().to_lower() in ["ogg", "mp3"]


func _scan() -> void:
	if not _files.is_empty():
		return
	for st: String in STATIONS:
		var list := []
		var ours := "res://assets/music/" + st
		for f: String in ResourceLoader.list_directory(ours):
			if _audio(f):
				list.append(ours.path_join(f))
		var own := _own_dir().path_join(st)
		if DirAccess.dir_exists_absolute(own):
			for f: String in DirAccess.get_files_at(own):
				if _audio(f):
					list.append(own.path_join(f))
		_files[st] = list


## станции по порядку, пустых нет; выключено всегда последним
func stations() -> Array:
	_scan()
	var out := STATIONS.keys().filter(func(st: String) -> bool: return not _files[st].is_empty())
	if not out.is_empty():
		out.append(MIX)
	out.append(OFF)
	return out


static func title(st: String) -> String:
	return "Mix" if st == MIX else str(STATIONS.get(st, ""))


## null: файл битый
static func _load(path: String) -> AudioStream:
	var s: AudioStream = null
	if path.begins_with("res://"):
		if ResourceLoader.exists(path):
			s = load(path) as AudioStream
		elif FileAccess.file_exists(path): # свои песни в редакторе не импортированы
			s = _read(path)
	else:
		s = _read(path)
	if s is AudioStreamOggVorbis or s is AudioStreamMP3:
		s.set("loop", false)
	return s


static func _read(path: String) -> AudioStream:
	if path.get_extension().to_lower() == "mp3":
		return AudioStreamMP3.load_from_file(path)
	return AudioStreamOggVorbis.load_from_file(path)


func _item(path: String, host := false) -> Dictionary:
	var s := _load(path)
	if s == null or s.get_length() < 1.0:
		return {}
	return {path = path, len = s.get_length(), title = path.get_file().get_basename(), host = host}


## длины песен станции; битые пропущены
func _list(st: String) -> Array:
	if not _songs.has(st):
		_songs[st] = _files.get(st, []).map(_item).filter(func(i: Dictionary) -> bool: return not i.is_empty())
	return _songs[st]


func _hosts() -> Array:
	var dir := "res://assets/sounds/radio"
	var out := []
	for f: String in ResourceLoader.list_directory(dir):
		if f.begins_with("host_") and _audio(f):
			var item := _item(dir.path_join(f), true)
			if not item.is_empty():
				out.append(item)
	out.shuffle()
	return out


## следующий круг эфира: каждая песня по разу в новом порядке
func _lap(st: String, air: Dictionary) -> Array:
	var out := []
	if st == MIX:
		var bags := STATIONS.keys().map(func(g: String) -> Array:
			var bag := _list(g).duplicate()
			bag.shuffle()
			return bag)
		while bags.any(func(b: Array) -> bool: return not b.is_empty()):
			for bag: Array in bags:
				if not bag.is_empty():
					out.append(bag.pop_back())
	else:
		out = _list(st).duplicate()
		out.shuffle()
	if out.size() > 1 and out[0].path == air.last:
		out.append(out.pop_front())
	if out.is_empty():
		return out
	air.last = out[-1].path
	if st != "navoiy_fm":
		return out
	var with_host := []
	for item: Dictionary in out:
		with_host.append(item)
		air.songs += 1
		if air.songs % 2 != 0:
			continue
		if air.hosts.is_empty():
			air.hosts = _hosts()
		if not air.hosts.is_empty():
			with_host.append(air.hosts.pop_back())
	return with_host


## что идёт на станции сейчас: [кусок эфира, с какой секунды]; [] если песен нет
func _now(st: String) -> Array:
	if not _air.has(st): # станция в эфире с начала игры, первая песня уже идёт
		_air[st] = {queue = [], start = -randf() * 200.0, songs = 0, last = "", hosts = []}
	var air: Dictionary = _air[st]
	while true:
		if air.queue.is_empty():
			air.queue = _lap(st, air)
			if air.queue.is_empty():
				return []
		var item: Dictionary = air.queue[0]
		if _clock < air.start + item.len:
			return [item, maxf(0.0, _clock - air.start)]
		air.start += item.len
		air.queue.pop_front()
	return []


# ---------- ход ----------

func turn(step: int) -> void:
	var list := stations()
	if list.size() < 2:
		return
	var i := list.find(station)
	station = list[posmod(i + step, list.size())]
	var save := game.sys("save")
	if save:
		save.store("radio", station)
	_stop()
	_hiss.play()
	_wait = HISS
	_show = station != OFF
	if station == OFF:
		_card(Words.t("Радио выключено"), "")


func _card(head: String, sub: String) -> void:
	var hud := game.sys("hud")
	if hud and hud.has_method("radio"):
		hud.radio(head, sub)


func _stop() -> void:
	_player.stop()
	_key = ""


func _on_spoke(id: int, _line: Dictionary) -> void:
	var people := game.sys("people")
	var npc: Variant = people.get_npc(id)
	var me := game.focus()
	if npc and me and npc.pos.distance_to(me.global_position) < HEARD:
		_talk = 2.5


func _process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	_clock += dt
	var enter := game.sys("enter")
	var car: Car = enter.car_of_player() if enter else null
	if car and (not _inside or car != _car):
		_car = car
		_show = station != OFF
	var bike := MyRide.of(game) # на скутере радио есть, на велике, самокате и скейте нет
	var moped := bike != null and bike.kind == "moped"
	if moped and not _inside:
		_show = station != OFF
	_inside = car != null or moped
	var state := game.sys("state")
	var quiet: bool = state != null and state.mode() in SILENT
	if _inside and not quiet:
		if Input.is_action_just_pressed("radio_next"):
			turn(1)
		elif Input.is_action_just_pressed("radio_prev"):
			turn(-1)
	var gain := 1.0 if _inside else _outside()
	_volume(dt)
	if quiet or gain <= 0.0 or station == OFF:
		_stop()
		return
	var list := stations()
	if station not in list:
		station = list[0]
	if station == OFF:
		return
	_player.volume_db = linear_to_db(maxf(gain, 0.001))
	_wait -= dt
	if _wait > 0.0:
		return
	var now := _now(station)
	if now.is_empty():
		return
	var item: Dictionary = now[0]
	var key := "%s|%s|%f" % [station, item.path, _air[station].start]
	if key != _key:
		var stream: AudioStream = news() if item.host else null
		if stream == null:
			stream = _load(item.path)
		if stream == null:
			return
		_key = key
		_player.stream = stream
		_player.play(minf(now[1], maxf(0.0, stream.get_length() - 0.1)))
		if _inside and not item.host:
			_show = true
	if _show:
		_show = false
		_card(title(station), "" if item.host else item.title)


## громкость из своей машины после выхода: пока она цела и в ней никого
func _outside() -> float:
	var me := game.focus()
	if not is_instance_valid(_car) or not _car.is_inside_tree() or _car.driver != "" or _car.health <= 0.0 or me == null:
		return 0.0
	var d := me.global_position.distance_to(_car.global_position)
	return clampf((REACH - d) / (REACH - NEAR), 0.0, 1.0)


func _volume(dt: float) -> void:
	_talk = maxf(0.0, _talk - dt)
	_duck = move_toward(_duck, 1.0 if _talk > 0.0 or Sounds._duck > 0.0 else 0.0, dt / Sounds.DUCK_TIME)
	var menu := game.sys("menu")
	var slider: float = float(menu.settings.get("radio", 0.8)) if menu else 0.8
	var bus := AudioServer.get_bus_index(BUS)
	if bus < 0:
		return
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(slider, 0.0001)) + GAIN_DB + DUCK_DB * _duck)
	AudioServer.set_bus_effect_enabled(bus, 0, not _inside)


## шипение настройки: кусочек шума, делаем сами
static func _noise() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(int(rate * HISS) * 2)
	for i in data.size() / 2:
		var fade := minf(1.0, minf(i, data.size() / 2 - i) / 400.0)
		data.encode_s16(i * 2, int(randf_range(-4000.0, 4000.0) * fade))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav
