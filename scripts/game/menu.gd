extends CanvasLayer
## Главное меню (камера облетает хокимият), пауза по Esc и настройки. В снимках и тестах главного меню нет.
## Настройки лежат в save: settings = {quality, volume, sensitivity, lang}.

const CENTER := Vector2(-17, 8) ## хокимият, studs
const ORBIT := 55.0 ## м
const HEIGHT := 22.0
const ACCENT := Color(1.0, 0.77, 0.18)
const DEFAULTS := {quality = "pc", volume = 0.8, sensitivity = 1.0, lang = "ru"}

var game: Game
var settings := DEFAULTS.duplicate()
var mode := "" ## "", "main", "pause"

var _cam: Camera3D
var _angle := 0.6
var _panel: PanelContainer
var _box: VBoxContainer
var _play: Button
var _bar: ProgressBar
var _loading: Label
var _was_pause := false
var _before := {}
var _in_settings := false


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS


func start() -> void:
	var save := game.sys("save")
	if save:
		var stored: Variant = save.take("settings", {})
		if stored is Dictionary:
			settings.merge(stored, true)
	if save == null or not (save.take("settings") is Dictionary):
		settings.quality = Game.quality # на телефоне настройка сразу показывает «телефон»
	apply(not game.testing and save != null and save.take("settings") != null)
	var args := OS.get_cmdline_user_args()
	if not game.testing or args.has("--menu"):
		open_main()


func apply(with_quality: bool = true) -> void:
	preload("res://scripts/game/words.gd").uz = settings.lang == "uz"
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(settings.volume), 0.0001)))
	if with_quality:
		Game.quality = settings.quality
		var city := game.sys("city")
		if city:
			var phone: bool = settings.quality == "phone"
			city.far = 230.0 if phone else 450.0
			city.mid = 80.0 if phone else 150.0
			city.near = 30.0 if phone else 55.0
			city.solid = 60.0 if phone else 90.0
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED if settings.quality == "phone" else Viewport.MSAA_2X


func _change(key: String, value: Variant) -> void:
	settings[key] = value
	apply(key == "quality")
	var save := game.sys("save")
	if save:
		save.store("settings", settings)


# ---------- открыть и закрыть ----------

func open_main() -> void:
	mode = "main"
	_game_hidden(true)
	_cam = Camera3D.new()
	_cam.far = 1500
	game.add_child(_cam)
	_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	_orbit(0.0)
	_cam.make_current()
	_build()


func open_pause() -> void:
	mode = "pause"
	_game_hidden(true)
	get_tree().paused = true
	_build()


func close() -> void:
	var was := mode
	mode = ""
	_in_settings = false
	if was == "pause":
		get_tree().paused = false
	if _cam:
		_cam.clear_current()
		_cam.queue_free()
		_cam = null
	_clear()
	_game_hidden(false)


## прячет игру под меню и потом возвращает как было: в машине и в видео игрок остаётся выключенным
func _game_hidden(on: bool) -> void:
	if on:
		_before = {mouse = Input.mouse_mode}
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _before.get("mouse", Input.MOUSE_MODE_VISIBLE)
	for part: Array in [["hud", "visible"], ["touch", "visible"], ["player", "active"]]:
		var node := game.sys(part[0])
		if node == null:
			continue
		if on:
			_before[part[0]] = node.get(part[1])
		var value: bool = false if on else _before.get(part[0], true)
		if part[0] == "hud":
			node.visible_all(value)
		else:
			node.set(part[1], value)


func play() -> void:
	close()


func resume_saved() -> void:
	var save := game.sys("save")
	var player := game.sys("player")
	close()
	if save == null or player == null:
		return
	var p: Variant = save.take("pos")
	if p is Array and p.size() == 3:
		player.teleport(Vector3(p[0], p[1] + 0.5, p[2]))
	var hp: Variant = save.take("hp")
	if hp is float and hp > 0:
		player.hp = hp


# ---------- вид ----------

func _clear() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	_play = null
	_bar = null


func _button(text: String, call: Callable, gold := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 46)
	var s := StyleBoxFlat.new()
	s.bg_color = ACCENT if gold else Color(0.16, 0.18, 0.22, 0.95)
	s.set_corner_radius_all(9)
	var h: StyleBoxFlat = s.duplicate()
	h.bg_color = s.bg_color.lightened(0.15)
	var off: StyleBoxFlat = s.duplicate()
	off.bg_color = Color(0.2, 0.2, 0.22, 0.8)
	var focus: StyleBoxFlat = s.duplicate()
	focus.draw_center = false
	focus.border_color = Color.WHITE
	focus.set_border_width_all(2)
	for pair: Array in [["normal", s], ["hover", h], ["pressed", h], ["disabled", off], ["focus", focus]]:
		b.add_theme_stylebox_override(pair[0], pair[1])
	if gold:
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color(0.08, 0.08, 0.1))
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(call)
	_box.add_child(b)
	return b


func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	_box.add_child(l)
	return l


func _build() -> void:
	_clear()
	_panel = PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.055, 0.063, 0.078, 0.88)
	bg.set_corner_radius_all(14)
	bg.set_content_margin_all(22)
	_panel.add_theme_stylebox_override("panel", bg)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 48)
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_panel.add_child(_box)
	if _in_settings:
		_build_settings()
	elif mode == "main":
		_label("ЕДИНЫЙ ГОРОД · ГЛАВА 1", 13, Color(0.63, 0.67, 0.73))
		_label("НАВОИ", 46, ACCENT)
		_play = _button("Играть", play, true)
		var save := game.sys("save")
		if save and save.existed:
			_button("Продолжить", resume_saved)
		_button("Настройки", _show_settings.bind(true))
		_button("Выход", func() -> void: get_tree().quit())
		_loading = _label("Загружаю Навои", 15)
		_bar = ProgressBar.new()
		_bar.show_percentage = false
		_bar.custom_minimum_size = Vector2(300, 8)
		_box.add_child(_bar)
		_refresh_loading()
	else:
		_label("Пауза", 36, ACCENT)
		_play = _button("Продолжить", close, true)
		_button("Настройки", _show_settings.bind(true))
		_button("Выход из игры", func() -> void: get_tree().quit())
	if _play and not _play.disabled:
		_play.grab_focus.call_deferred()


func _show_settings(on: bool) -> void:
	_in_settings = on
	_build()


func _build_settings() -> void:
	_label("Настройки", 32, ACCENT)
	var q: Button
	q = _button("Качество: " + ("телефон" if settings.quality == "phone" else "ПК"), func() -> void:
		_change("quality", "pc" if settings.quality == "phone" else "phone")
		_build.call_deferred())
	_button("Язык: " + ("o‘zbekcha" if settings.lang == "uz" else "русский"), func() -> void:
		_change("lang", "ru" if settings.lang == "uz" else "uz")
		_build.call_deferred())
	for row: Array in [["Громкость", "volume", 0.0, 1.0], ["Чувствительность", "sensitivity", 0.3, 2.5]]:
		_label(row[0], 16)
		var s := HSlider.new()
		s.min_value = row[2]
		s.max_value = row[3]
		s.step = 0.05
		s.value = settings[row[1]]
		s.custom_minimum_size = Vector2(300, 24)
		s.value_changed.connect(func(v: float) -> void: _change(row[1], v))
		_box.add_child(s)
	_button("Назад", _show_settings.bind(false), true).grab_focus.call_deferred()


func _refresh_loading() -> void:
	if _play == null or _bar == null:
		return
	var ready_now: bool = game.is_ready
	if _play.disabled and ready_now:
		_play.grab_focus.call_deferred()
	_play.disabled = not ready_now
	_bar.visible = not ready_now
	_loading.visible = not ready_now


func _orbit(dt: float) -> void:
	_angle += dt * 0.07
	var c := Vector3(CENTER.x * U.STUD, 0, CENTER.y * U.STUD)
	_cam.look_at_from_position(c + Vector3(sin(_angle) * ORBIT, HEIGHT, cos(_angle) * ORBIT), c + Vector3(0, 8, 0))


func _process(dt: float) -> void:
	var down := Input.is_action_pressed("pause")
	if down and not _was_pause:
		if _in_settings:
			_show_settings(false)
		elif mode == "pause":
			close()
		elif mode == "":
			open_pause()
	_was_pause = down
	if mode == "main":
		if _cam:
			_orbit(dt)
			if not _cam.current:
				_cam.make_current()
		if not _in_settings:
			_refresh_loading()
