extends CanvasLayer
## Счётчик скорости по F3: кадры, худший кадр, процессор, видеокарта, память, машины и люди рядом.
## Узел добавляет hud.gd. Работает и на паузе, и в ролике. Выключен: ничего не меряет.

const KEY := KEY_F3
const EVERY := 0.5 ## с: как часто меняются цифры
const WINDOW := 10.0 ## с: за сколько ищем худший кадр и худший 1 %
const AROUND := 150.0 ## м: кого считаем «рядом»

var game: Game
var _label := Label.new()
var _frames := PackedFloat32Array() ## мс, последние WINDOW секунд
var _sum := 0.0 ## мс в _frames
var _last := 0 ## мкс: начало прошлого кадра
var _scripts := 0.0 ## мс: скрипты и анимация за кадр, сглажено
var _wait := 0.0


func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0.65)
	box.set_content_margin_all(8)
	_label.add_theme_stylebox_override("normal", box)
	_label.add_theme_font_size_override("font_size", 15)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(16, 200)
	add_child(_label)
	get_tree().process_frame.connect(_frame)
	RenderingServer.frame_pre_draw.connect(_before_draw)


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_before_draw)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY:
		_show(not visible)


func _show(on: bool) -> void:
	visible = on
	_frames.clear()
	_sum = 0.0
	_last = 0
	_scripts = 0.0
	_wait = 0.0
	_label.text = "Считаю..."
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), on)


## начало кадра, до всех скриптов
func _frame() -> void:
	if not visible:
		return
	var now := Time.get_ticks_usec()
	if _last > 0:
		var ms := (now - _last) / 1000.0
		_frames.append(ms)
		_sum += ms
		var old := 0
		while _sum > WINDOW * 1000.0 and old < _frames.size() - 1:
			_sum -= _frames[old]
			old += 1
		if old > 0:
			_frames = _frames.slice(old)
		_wait -= ms / 1000.0
	_last = now
	if _wait <= 0.0 and not _frames.is_empty():
		_wait = EVERY
		_label.text = _text()


## скрипты кадра закончились, дальше рисование
func _before_draw() -> void:
	if visible and _last > 0:
		_scripts = lerpf(_scripts, (Time.get_ticks_usec() - _last) / 1000.0, 0.1)


## [худший кадр, средний из худшего 1 %], мс
static func worst(frames: PackedFloat32Array) -> Array:
	var list := frames.duplicate()
	list.sort()
	var count := maxi(1, list.size() / 100)
	var sum := 0.0
	for i in count:
		sum += list[list.size() - 1 - i]
	return [list[list.size() - 1], sum / count]


func _text() -> String:
	var bad := worst(_frames)
	var view := get_viewport().get_viewport_rid()
	var draw := RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu()
	var video := RenderingServer.viewport_get_measured_render_time_gpu(view)
	var physics := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var lines := [
		"FPS %d" % roundi(Engine.get_frames_per_second()),
		"Худший кадр за %d с: %.0f мс, худший 1 %%: %d FPS" % [int(WINDOW), bad[0], roundi(1000.0 / maxf(bad[1], 0.1))],
		"Процессор: скрипты %.1f мс, физика до %.1f мс, отрисовка %.1f мс" % [_scripts, physics, draw],
		"Видеокарта: %.1f мс, память %d МБ" % [video, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)],
	]
	var focus := game.focus() if game else null
	if focus:
		var real := 0
		var copies := 0
		var registry := game.sys("registry")
		if registry:
			for e: Dictionary in registry.near(focus.global_position, AROUND):
				if e.real:
					real += 1
				else:
					copies += 1
		var people := game.sys("people")
		var count: int = people.near(focus.global_position, AROUND).size() if people else 0
		lines.append("До %d м: машин потока %d, настоящих %d, людей %d" % [int(AROUND), copies, real, count])
	return "\n".join(lines)
