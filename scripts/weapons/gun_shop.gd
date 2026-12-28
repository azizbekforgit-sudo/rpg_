extends CanvasLayer
## Окно оружейного магазина: купить оружие или пополнить патроны. Цены из assets/weapons/<id>.json.
## Главы 2–6 ещё не написаны, поэтому from_chapter покупку не запирает. Открывает weapons.gd.

const Words := preload("res://scripts/game/words.gd")
const Economy := preload("res://scripts/game/economy.gd")
const FAR := 8.0 ## м от двери: ушёл, окно закрылось

var weapons: Node
var _at := Vector3.ZERO
var _center: CenterContainer
var _head: Label
var _list: VBoxContainer
var _close: Button


func _ready() -> void:
	layer = 25
	add_to_group("windows") # menu.gd закрывает по Esc
	_center = CenterContainer.new()
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.visible = false
	add_child(_center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", CarShop._back(Color(0.055, 0.063, 0.078, 0.92)))
	_center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	_head = Label.new()
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_head.add_theme_font_size_override("font_size", 18)
	box.add_child(_head)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_close = _button("", close_window)
	box.add_child(_close)


func open(at: Vector3) -> void:
	var state: Node = weapons.game.sys("state")
	if state.mode() != "PLAY":
		return
	_at = at
	state.hold("gun_shop", "SHOP")
	_center.visible = true
	_show()
	if not Input.get_connected_joypads().is_empty() and _list.get_child_count() > 0:
		(_list.get_child(0) as Button).grab_focus()


func close_window() -> void:
	if _center.visible:
		_center.visible = false
		weapons.game.sys("state").release("gun_shop")


func _process(_dt: float) -> void:
	if _center.visible and weapons.game.focus().global_position.distance_to(_at) > FAR:
		close_window()


func _button(text: String, call_: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(call_)
	return b


func _show() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var money: int = weapons.game.sys("economy").money
	_close.text = "Yopish" if Words.uz else "ЗАКРЫТЬ"
	_head.text = ("Naqd %s so'm" if Words.uz else "Наличные %s сум") % Economy.format_sum(money)
	for id: String in weapons.LIST:
		var d: Dictionary = weapons.def(id)
		var have: bool = weapons.owned.has(id)
		var full: bool = have and weapons.owned[id] == [int(d.magazine), int(d.spare_ammo_max)]
		var price := int(d.ammo_refill_soum if have else d.price_soum)
		var what := ""
		if full:
			what = "patronlar to'la" if Words.uz else "патроны полные"
		elif have:
			what = ("patron · %s so'm" if Words.uz else "патроны · %s сум") % Economy.format_sum(price)
		else:
			what = ("sotib olish · %s so'm" if Words.uz else "купить · %s сум") % Economy.format_sum(price)
		var b := _button("%s · %s" % [d.name_uz if Words.uz else d.name_ru, what], _buy.bind(id, price))
		b.disabled = full or price > money
		_list.add_child(b)
	var vest: int = weapons.VEST.price
	var text := ("Himoya nimchasi · %s so'm" if Words.uz else "Защитный жилет · %s сум") % Economy.format_sum(vest)
	if weapons.has_vest():
		text = "Himoya nimchasi kiyilgan" if Words.uz else "Жилет уже надет"
	var vest_button := _button(text, _buy_vest)
	vest_button.disabled = weapons.has_vest() or vest > money
	_list.add_child(vest_button)


func _buy_vest() -> void:
	if weapons.game.sys("economy").spend(weapons.VEST.price, "vest"):
		weapons.wear_vest()
		_show()


func _buy(id: String, price: int) -> void:
	if not weapons.game.sys("economy").spend(price, "gun"):
		return
	weapons.fill(id)
	_show()
