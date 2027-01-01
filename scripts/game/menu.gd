extends CanvasLayer
## Главное меню (камера облетает хокимият), пауза по Esc и настройки. В снимках и тестах главного меню нет.
## Настройки лежат в save: settings = {quality, volume, voice, cars, other, radio, sensitivity, lang, fullscreen, fps}. quality: 0 авто, 1..3 (world/quality.gd).
## fps: предел кадров в секунду, 0 без предела.

const CENTER := Vector2(-17, 8) ## хокимият, studs
const ORBIT := 55.0 ## м
const HEIGHT := 22.0
const STREET := Vector2(28, 36) ## м: круг и высота, когда игрок появляется на улице, а не у хокимията
const ACCENT := Color(1.0, 0.77, 0.18)
const GameCamera := preload("res://scripts/cars/game_camera.gd")
const Words := preload("res://scripts/game/words.gd")
const Sounds := preload("res://scripts/game/sounds.gd")
const MUSIC_CREDITS := "res://assets/music/CREDITS.md"
const DEFAULTS := {quality = 0, volume = 0.8, voice = 1.0, cars = 1.0, other = 1.0, radio = 0.8, sensitivity = 1.0, lang = "ru", fullscreen = false, fps = 0}
const FPS: Array[int] = [30, 60, 0]
## раздел страницы «Управление» -> режимы Keys.TABLE
const KEY_PAGES := [["Пешком", ["foot", "fight"]], ["Оружие", ["gun"]], ["В машине", ["car"]], ["Вертолёт", ["heli"]], ["Велосипед", ["bike"]], ["Скутер", ["moped"]],
	["Самокат", ["kick"]], ["Скейт", ["skate"]], ["Работа", ["work"]], ["Меню", ["menu"]]]

var game: Game
var settings := DEFAULTS.duplicate()
var mode := "" ## "", "main", "pause"

var _cam: Camera3D
var _angle := 0.6
var _panel: PanelContainer
var _box: VBoxContainer
var _play: Button
var _fresh: Button ## «Новая игра», только при сохранении
var _sure: Button ## эта кнопка уже спросила «Точно?»
var _bar: ProgressBar
var _loading: Label
var _was_pause := false
var _was_show := false ## в прошлом кадре шёл ролик: этот Esc его
var _in_settings := false
var _in_credits := false
var _in_keys := false


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS


func start() -> void:
	var save := game.sys("save")
	if save:
		var stored: Variant = save.take("settings", {})
		if stored is Dictionary:
			settings.merge(stored, true)
			if not stored.is_empty() and not stored.has("mouse") and not DisplayServer.is_touchscreen_available():
				settings.sensitivity = mouse_now(float(settings.sensitivity))
				settings.mouse = 2
				save.store("settings", settings)
	if not (settings.quality is int or settings.quality is float): # старые сохранения: "pc" или "phone"
		settings.quality = DEFAULTS.quality
	settings.quality = clampi(int(settings.quality), 0, 3)
	apply(not game.testing)
	if settings.fullscreen and not game.testing: # окно не трогаем, пока сам не попросил
		_screen()
	var args := OS.get_cmdline_user_args()
	if not game.testing or args.has("--menu"):
		open_main()


## мышь стала быстрее в GameCamera.MOUSE раз. Кто менял ползунок сам, останется при своей скорости
static func mouse_now(old: float) -> float:
	return old if is_equal_approx(old, 1.0) else clampf(old / GameCamera.MOUSE, 0.3, 2.5)


func apply(with_quality: bool = true) -> void:
	Words.uz = settings.lang == "uz"
	Engine.max_fps = int(settings.fps)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(settings.volume), 0.0001)))
	Sounds.levels(float(settings.voice), float(settings.cars), float(settings.other))
	if with_quality:
		var look: Node = game.sys("look")
		if look:
			look.quality.choose(settings.quality)


func _change(key: String, value: Variant) -> void:
	settings[key] = value
	apply(key == "quality")
	if key == "fullscreen":
		_screen()
	var save := game.sys("save")
	if save:
		save.store("settings", settings)


func _screen() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


# ---------- открыть и закрыть ----------

func open_main() -> void:
	mode = "main"
	game.sys("state").hold("menu", "MENU")
	_cam = Camera3D.new()
	_cam.far = 1500
	game.add_child(_cam)
	_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	_orbit(0.0)
	_cam.make_current()
	_build()


func open_pause() -> void:
	mode = "pause"
	game.sys("state").hold("menu", "MENU", true)
	_build()


func close() -> void:
	mode = ""
	_in_settings = false
	_in_credits = false
	_in_keys = false
	if _cam:
		_cam.clear_current()
		_cam.queue_free()
		_cam = null
	_clear()
	game.sys("state").release("menu") # под меню мог быть ролик: тогда мир ещё стоит


func play() -> void:
	_mark_played()
	close()


## до этого сохранение пустое: в следующий раз снова «Играть»
func _mark_played() -> void:
	var save := game.sys("save")
	if save:
		save.store("played", true)


## первое нажатие только спрашивает, второе делает
func _twice(b: Button, question: String, call: Callable) -> void:
	if _sure == b:
		call.call()
		return
	_sure = b
	b.text = Words.t(question)


## прогресс отложен в отдельный файл, игра запускается заново
func new_game() -> void:
	var save := game.sys("save")
	if save == null or not save.set_aside():
		_fresh.text = Words.t("Не удалось начать заново")
		_sure = null
		return
	if OS.has_feature("mobile") or EngineDebugger.is_active(): # тут процесс сам не перезапустится
		game.sys("state").release("menu")
		get_tree().reload_current_scene()
		return
	var args := PackedStringArray()
	if OS.has_feature("editor"): # запуск из папки проекта, а не собранная игра
		args = ["--path", ProjectSettings.globalize_path("res://")]
	OS.set_restart_on_exit(true, args)
	get_tree().quit()


func _quit() -> void:
	get_tree().quit()


## миссию можно бросить: всё убирается, начать её заново можно у метки
func leave_mission() -> void:
	game.sys("story").abort()
	close()


func resume_saved() -> void:
	var save := game.sys("save")
	var player := game.sys("player")
	_mark_played()
	close()
	if save == null or player == null:
		return
	var story := game.sys("story")
	if story and story.resume(): # вышел посреди миссии: с начала того же этапа
		var hud := game.sys("hud")
		if hud:
			hud.toast(Words.t("Продолжаем с начала этапа"))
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
	_fresh = null
	_sure = null
	_bar = null


func _button(text: String, call: Callable, gold := false) -> Button:
	var b := Button.new()
	b.text = Words.t(text)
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
	l.text = Words.t(text)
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
	if _in_credits:
		_build_credits()
	elif _in_keys:
		_build_keys()
	elif _in_settings:
		_build_settings()
	elif mode == "main":
		_label("ЕДИНЫЙ ГОРОД · ГЛАВА 1", 13, Color(0.63, 0.67, 0.73))
		_label("НАВОИ", 46, ACCENT)
		var save := game.sys("save")
		if save and save.existed:
			_play = _button("Продолжить", resume_saved, true)
			_fresh = _button("Новая игра", func() -> void: _twice(_fresh, "Точно? Прогресс отложится в отдельный файл", new_game))
			_fresh.custom_minimum_size.y = 34
			_fresh.add_theme_font_size_override("font_size", 14)
		else:
			_play = _button("Играть", play, true)
		_button("Настройки", _show_settings.bind(true))
		_button("Выход", _quit)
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
		var story := game.sys("story")
		var busy: bool = story != null and story.busy()
		if busy:
			var leave := _button("Выйти из миссии", func() -> void: pass)
			leave.pressed.connect(func() -> void: _twice(leave, "Точно? Миссию придётся начать заново", leave_mission))
		var out := _button("Выход из игры", func() -> void: pass)
		out.pressed.connect(func() -> void: _twice(out, "Точно? Этап миссии начнётся сначала" if busy else "Точно? Игра сохранится", _quit))
	if _play and not _play.disabled:
		_play.grab_focus.call_deferred()


func _show_settings(on: bool) -> void:
	_in_settings = on
	_build()


func _build_settings() -> void:
	_label("Настройки", 32, ACCENT)
	var look: Node = game.sys("look")
	_small(Words.t("Графика") + ": " + _quality_name(look), func() -> void:
		_change("quality", (int(settings.quality) + 1) % 4)
		_build.call_deferred())
	_small(Words.t("Язык") + ": " + ("o‘zbekcha" if settings.lang == "uz" else "русский"), func() -> void:
		_change("lang", "ru" if settings.lang == "uz" else "uz")
		_build.call_deferred())
	if not DisplayServer.is_touchscreen_available() or OS.has_feature("pc"): # на телефоне игра и так во весь экран
		_small(Words.t("Полный экран") + ": " + Words.t("да" if settings.fullscreen else "нет"), func() -> void:
			_change("fullscreen", not settings.fullscreen)
			_build.call_deferred())
	var fps := int(settings.fps)
	_small(Words.t("Кадры в секунду") + ": " + (str(fps) if fps > 0 else Words.t("без предела")), func() -> void:
		_change("fps", FPS[(FPS.find(fps) + 1) % FPS.size()])
		_build.call_deferred())
	var grid := GridContainer.new() # подпись и ползунок в одну строку: иначе страница выше экрана
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	_box.add_child(grid)
	for row: Array in [["Громкость", "volume", 0.0, 1.0], ["Голоса", "voice", 0.0, 1.0], ["Машины", "cars", 0.0, 1.0],
			["Остальное", "other", 0.0, 1.0], ["Радио", "radio", 0.0, 1.0],
			["Чувствительность", "sensitivity", 0.3, 2.5]]:
		var l := Label.new()
		l.text = Words.t(row[0])
		l.add_theme_font_size_override("font_size", 16)
		grid.add_child(l)
		var s := HSlider.new()
		s.min_value = row[2]
		s.max_value = row[3]
		s.step = 0.05
		s.value = settings[row[1]]
		s.custom_minimum_size = Vector2(220, 24)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.value_changed.connect(func(v: float) -> void: _change(row[1], v))
		grid.add_child(s)
	_small("Управление", _show_keys.bind(true))
	if FileAccess.file_exists(MUSIC_CREDITS):
		_small("Музыка", _show_credits.bind(true))
	_small("Назад", _show_settings.bind(false), true).grab_focus.call_deferred()


## кнопка пониже: в настройках их много
func _small(text: String, call: Callable, gold := false) -> Button:
	var b := _button(text, call, gold)
	b.custom_minimum_size.y = 36
	b.add_theme_font_size_override("font_size", 17)
	return b


func _show_keys(on: bool) -> void:
	_in_keys = on
	_build()


## какие кнопки что делают: всё из Keys.TABLE, названия клавиш из project.godot
func _build_keys() -> void:
	_label("Управление", 32, ACCENT)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(520, minf(420.0, get_viewport().get_visible_rect().size.y - 200.0))
	_box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for page: Array in KEY_PAGES:
		var head := Label.new()
		head.text = Words.t(page[0])
		head.add_theme_font_size_override("font_size", 18)
		head.add_theme_color_override("font_color", ACCENT)
		list.add_child(head)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 16)
		list.add_child(grid)
		for mode_name: String in page[1]:
			for row: Array in Keys.TABLE[mode_name]:
				for text: String in [_key_names(row[0]), Words.t(row[1])]:
					var cell := Label.new()
					cell.text = text
					cell.add_theme_font_size_override("font_size", 14)
					if grid.get_child_count() % 2 == 0:
						cell.custom_minimum_size.x = 170
					grid.add_child(cell)
	_small("Назад", _show_keys.bind(false), true).grab_focus.call_deferred()


func _key_names(actions: Array) -> String:
	var names := PackedStringArray()
	for action: String in actions:
		var key := Keys.label(action)
		names.append(Words.KEYS_UZ.get(key, key) if Words.uz else key)
	return (" " if actions.size() > 2 else " / ").join(names)


## title() качества русский, да и лежит в чужом файле: переводим по словам
func _quality_name(look: Node) -> String:
	var text: String = look.quality.title() if look else Quality.NAMES[settings.quality]
	for word: String in Quality.NAMES:
		text = text.replace(word, Words.t(word))
	return text


func _show_credits(on: bool) -> void:
	_in_credits = on
	_build()


## авторы и лицензии песен радио: список ведёт A4 в assets/music/CREDITS.md
func _build_credits() -> void:
	_label("Музыка", 32, ACCENT)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(520, minf(360.0, get_viewport().get_visible_rect().size.y - 200.0))
	_box.add_child(scroll)
	var text := Label.new()
	text.text = FileAccess.get_file_as_string(MUSIC_CREDITS)
	text.custom_minimum_size.x = 500
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size", 13)
	scroll.add_child(text)
	_button("Назад", _show_credits.bind(false), true).grab_focus.call_deferred()


func _refresh_loading() -> void:
	if _play == null or _bar == null:
		return
	var ready_now: bool = game.is_ready
	if _play.disabled and ready_now:
		_play.grab_focus.call_deferred()
	_play.disabled = not ready_now
	if _fresh:
		_fresh.disabled = not ready_now
	_bar.visible = not ready_now
	_loading.visible = not ready_now


func _orbit(dt: float) -> void:
	_angle += dt * 0.07
	var c := Vector3(CENTER.x * U.STUD, 0, CENTER.y * U.STUD)
	var size := Vector2(ORBIT, HEIGHT)
	var spawn := game.spawn_point()
	if spawn.distance_to(Game.SPAWN) > 200.0: # город загружен только вокруг игрока
		c = Vector3(spawn.x, 0, spawn.z)
		size = STREET
	_cam.look_at_from_position(c + Vector3(sin(_angle) * size.x, size.y, cos(_angle) * size.x), c + Vector3(0, 4, 0))


func _process(dt: float) -> void:
	var down := Input.is_action_pressed("pause")
	var state := game.sys("state")
	var show: bool = mode == "" and state != null and state.mode() == "SHOW" # Esc пропускает ролик, паузы при нём нет
	if down and not _was_pause and not show and not _was_show:
		if _in_credits:
			_show_credits(false)
		elif _in_keys:
			_show_keys(false)
		elif _in_settings:
			_show_settings(false)
		elif mode == "pause":
			close()
		elif mode == "" and game.sys("phone") and game.sys("phone").opened(): # сначала назад в телефоне, потом убрать
			game.sys("phone").back()
		elif mode == "" and (game.sys("state").mode() == "SHOP" or game.sys("state").holds("map")): # Esc сначала закрывает магазин или карту
			get_tree().call_group("windows", "close_window")
		elif mode == "":
			open_pause()
	_was_pause = down
	_was_show = show
	if mode == "main":
		if _cam:
			_orbit(dt)
			if not _cam.current:
				_cam.make_current()
		if not _in_settings:
			_refresh_loading()
