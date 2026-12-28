extends CanvasLayer
## Кнопки «МАГАЗИН» и «БАНК» у точки и их окна. Старое: Shop.client, Bank.client.

const Words := preload("res://scripts/game/words.gd")

var economy: Node

var _open := {} ## "shop"/"bank" -> Button
var _panel := {} ## "shop"/"bank" -> Control
var _balance: Label
var _was := {}
var _words: Array = [] ## [кнопка, её надпись]: язык меняют в меню, окна уже построены
var _uz := false


func _ready() -> void:
	layer = 25
	add_to_group("windows") # menu.gd закрывает по Esc
	var keys := not DisplayServer.is_touchscreen_available()
	_open.shop = _button("", Vector2(150, 52))
	_open.bank = _button("", Vector2(150, 52))
	for name_: String in _open:
		var b: Button = _open[name_]
		b.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_KEEP_SIZE, 12)
		b.pressed.connect(toggle.bind(name_))
		b.visible = false
		add_child(b)
	_words.append([_open.shop, func() -> String: return Words.t("МАГАЗИН") + (" (B)" if keys else "")])
	_words.append([_open.bank, func() -> String: return Words.t("БАНК") + (" (N)" if keys else "")])
	_panel.shop = _shop_panel()
	_panel.bank = _bank_panel()
	_relabel()


func _relabel() -> void:
	_uz = Words.uz
	for pair: Array in _words:
		(pair[0] as Button).text = (pair[1] as Callable).call()


func _button(text: String, size: Vector2 = Vector2(300, 46)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.size = size
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.063, 0.078, 0.85)
	style.set_corner_radius_all(10)
	for state: String in ["normal", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, style)
	var hover: StyleBoxFlat = style.duplicate()
	hover.bg_color = Color(0.17, 0.19, 0.23, 0.95)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_font_size_override("font_size", 18)
	return b


func _column(rows: Array) -> Control:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	center.add_child(box)
	for row: Control in rows:
		box.add_child(row)
	center.visible = false
	add_child(center)
	return center


func _shop_panel() -> Control:
	var rows := []
	for item: Dictionary in economy.ITEMS:
		var b := _button("")
		_words.append([b, func() -> String: return "%s · %s · +%d" % [Words.t(item.name), economy.format_sum(item.price), item.heal]])
		b.pressed.connect(func() -> void: _note(economy.buy(item.id)))
		rows.append(b)
	var close := _button("")
	_words.append([close, func() -> String: return Words.t("ЗАКРЫТЬ")])
	close.pressed.connect(toggle.bind("shop"))
	rows.append(close)
	return _column(rows)


func _bank_panel() -> Control:
	_balance = Label.new()
	_balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_balance.add_theme_font_size_override("font_size", 18)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.055, 0.063, 0.078, 0.85)
	back.set_corner_radius_all(10)
	back.set_content_margin_all(8)
	_balance.add_theme_stylebox_override("normal", back)
	var rows: Array = [_balance]
	for amount: Variant in [100000, 500000, "all"]:
		var line := HBoxContainer.new()
		for op: String in ["put", "take"]:
			var b := _button("", Vector2(190, 46))
			_words.append([b, func() -> String: return Words.f("Положить %s" if op == "put" else "Снять %s", [Words.t("всё") if amount is String else economy.format_sum(amount)])])
			b.pressed.connect(func() -> void: _note(economy.move_money(op, amount)))
			line.add_child(b)
		rows.append(line)
	var close := _button("")
	_words.append([close, func() -> String: return Words.t("ЗАКРЫТЬ")])
	close.pressed.connect(toggle.bind("bank"))
	rows.append(close)
	return _column(rows)


func _note(text: String) -> void:
	var hud: Node = economy.game.sys("hud")
	if hud and text != "":
		hud.toast(text)


func _near(name_: String) -> bool:
	return economy.near_shop if name_ == "shop" else economy.near_bank


func toggle(name_: String) -> void:
	var panel: Control = _panel[name_]
	var state: Node = economy.game.sys("state")
	var show_it: bool = not panel.visible and _near(name_) and state.mode() in ["PLAY", "SHOP"]
	close_window()
	if show_it:
		state.hold("shop", "SHOP")
	panel.visible = show_it
	if show_it and not Input.get_connected_joypads().is_empty():
		var first := panel.find_children("*", "Button", true, false)
		if not first.is_empty():
			(first[0] as Button).grab_focus()


func close_window() -> void:
	for p: Control in _panel.values():
		p.visible = false
	economy.game.sys("state").release("shop")


func _process(_dt: float) -> void:
	if _uz != Words.uz:
		_relabel()
	for name_: String in ["shop", "bank"]: # опрос, а не события: так работают и нажатия из снимков и с экрана
		var down := Input.is_action_pressed(name_)
		if down and not _was.get(name_, false):
			toggle(name_)
		_was[name_] = down
	for name_: String in _open:
		var panel: Control = _panel[name_]
		if panel.visible and not _near(name_):
			close_window()
		_open[name_].visible = _near(name_) and not panel.visible
	if _panel.bank.visible:
		_balance.text = Words.f("Наличные %s · В банке %s", [economy.format_sum(economy.money, true), economy.format_sum(economy.bank, true)])
