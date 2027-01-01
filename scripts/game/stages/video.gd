extends RefCounted
## Этап video: раздел from..to ролика на весь экран, мир на паузе. Старое: Stages/video, VideoShow, VideoLogic.
## Этот же показ зовёт сценка (scene.gd), у которой есть готовый ролик: run(ctx, "birthday_start"), ролик идёт целиком.

const Words := preload("res://scripts/game/words.gd")
const LOAD_WAIT := 8.0 ## с: не открылось, показываем текст
const EARLY := 0.15 ## с до конца раздела
const EXTRA := 15.0 ## с сверх длины: считаем, что кончилось
const SKIP_AFTER := 1.5
const FILM_MAX := 180.0 ## с: длину целого ролика узнать не удалось, дольше не ждём

var _ctx: RefCounted
var _part := {} ## что показать: {video, from, to, lines, times}
var _whole := false ## ролик вместо сценки: реплики только в нём самом
var _layer: CanvasLayer
var _video: VideoStreamPlayer
var _cover: ColorRect
var _name: Label
var _line: Label
var _skip: Button
var _state := {}
var _time := 0.0
var _skipped := false
var _skip_was := true


# ---------- чистый ход раздела ----------

static func new_state(from: float, to: float, has_video: bool, now: float) -> Dictionary:
	return {from = from, to = to, phase = "loading" if has_video else "text", since = now, seen = false}


## true: раздел кончился
static func advance(s: Dictionary, now: float, loaded: bool, position: float, ended: bool) -> bool:
	var length: float = s.to - s.from
	if s.phase == "loading":
		if loaded:
			s.phase = "video"
			s.since = now
		elif now - s.since >= LOAD_WAIT:
			s.phase = "text"
			s.since = now
		return false
	if s.phase == "text":
		return now - s.since >= length
	if position >= s.from - 0.25 and position < s.to - EARLY:
		s.seen = true
	if s.seen:
		return ended or position >= s.to - EARLY or now - s.since >= length + 10.0
	if now - s.since >= LOAD_WAIT:
		s.phase = "text"
		s.since = now
	return false


## номер реплики для показа без видео; 0: ещё рано
static func line_at(times: Array, t: float) -> int:
	var n := 0
	for i in times.size():
		if t >= times[i]:
			n = i + 1
	return n


# ---------- показ ----------

static func path_of(film: String) -> String:
	return "res://assets/story/%s.ogv" % film


## готовый ролик этапа миссии id: "birthday_start"; "": этап его не просит или файла нет
static func film_of(id: String, stage: Dictionary) -> String:
	var film := "%s_%s" % [id, stage.get("film", "")]
	return film if stage.has("film") and ResourceLoader.exists(path_of(film)) else ""


func run(ctx: RefCounted, film := "") -> void:
	_ctx = ctx
	_whole = film != ""
	_part = {video = film, from = 0.0, to = FILM_MAX} if _whole else ctx.stage
	ctx.story.opened_show(ctx.stage)
	_layer = CanvasLayer.new()
	_layer.layer = 30
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	ctx.story.add_child(_layer)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(black)
	var path := path_of(_part.video)
	var has := ResourceLoader.exists(path)
	if has:
		var frame := AspectRatioContainer.new()
		frame.ratio = 16.0 / 9.0
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		_layer.add_child(frame)
		_video = VideoStreamPlayer.new()
		_video.expand = true
		_video.stream = load(path)
		frame.add_child(_video)
		_video.play()
		if _whole and _video.get_stream_length() > 0.0:
			_part.to = _video.get_stream_length()
		if _part.from > 0.0:
			_video.stream_position = _part.from
	_cover = ColorRect.new()
	_cover.color = Color.BLACK
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_cover)
	_name = _label(_cover, 0.36, 0.44)
	_line = _label(_cover, 0.46, 0.72)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skip = Button.new()
	_skip.text = preload("res://scripts/game/words.gd").t("Пропустить")
	_skip.custom_minimum_size = Vector2(170, 56)
	_skip.add_theme_font_size_override("font_size", 20)
	_skip.visible = false
	_skip.focus_mode = Control.FOCUS_NONE # пробел кнопку не нажимает
	_skip.pressed.connect(func() -> void: _skipped = true)
	_skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_layer.add_child(_skip)
	_state = new_state(_part.from, _part.to, has, 0.0)
	_send_off(ctx.stage.get("gone", []))
	_quiet(true)


## кого нет в последнем кадре ролика, того нет и в игре после него: имена людей и машин главы
func _send_off(names: Array) -> void:
	for name_: String in names:
		if _ctx.crew:
			_ctx.crew.remove(name_)
		if _ctx.cars:
			_ctx.cars.remove(name_)


func _label(parent: Control, top: float, bottom: float) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 30)
	l.anchor_left = 0.1
	l.anchor_right = 0.9
	l.anchor_top = top
	l.anchor_bottom = bottom
	parent.add_child(l)
	return l


## мир на паузе, экран игры спрятан, из машины не выйти (core/state.gd)
func _quiet(on: bool) -> void:
	var game: Game = _ctx.game
	var hud := game.sys("hud")
	if hud:
		hud.hush()
	if on:
		game.sys("state").hold("video", "SHOW", true)
	else:
		game.sys("state").release("video")


## открыто меню: ролик ждёт
func hold(on: bool) -> void:
	if _video:
		_video.paused = on
	if _layer:
		_layer.visible = not on


func step(dt: float) -> void:
	hold(false)
	_time += dt
	var down := Input.is_action_pressed("skip")
	if _time >= SKIP_AFTER:
		if not _skip.visible:
			_skip.visible = true
		if down and not _skip_was:
			_skipped = true
	_skip_was = down
	var position := _video.stream_position if _video else 0.0
	var ended: bool = _video != null and not _video.is_playing() and _state.seen
	var over := advance(_state, _time, _video != null and _video.is_playing(), position, ended)
	if _skipped or over or _time >= _part.to - _part.from + EXTRA or _whole and _state.phase == "text":
		_ctx.story.closed_show(_ctx.stage)
		_ctx.done()
		return
	if _ctx.game.testing and int(_time) != int(_time - dt):
		print("[video] ", _state.phase, " t=", snappedf(_time, 0.1), " место=", snappedf(position, 0.1), " играет=", _video != null and _video.is_playing())
	_cover.visible = not (_state.phase == "video" and _state.seen)
	if _state.phase == "text":
		if _video:
			_video.stop()
		var n := line_at(_part.times, _time - _state.since)
		if n > 0:
			var line: Dictionary = _ctx.data.lines[_part.lines[n - 1]]
			var who: Dictionary = _ctx.data.cast.get(line.who, {})
			_name.text = Words.t("Вы") if line.who == "player" else (str(who.uz) if Words.uz and who.has("uz") else str(who.get("name", "")))
			_line.text = line.uz if Words.uz and line.has("uz") else line.text


func cleanup() -> void:
	_quiet(false)
	if _video:
		_video.stop()
	if _layer:
		_layer.queue_free()
		_layer = null
