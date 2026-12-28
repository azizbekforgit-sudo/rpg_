class_name ShopPay
extends Node3D
## Оплата игрока: выбор карта/наличные/убрать/уйти, экран кассы со счётом, чек. И касса самообслуживания.
## Счёт (rec) ведёт касса: {who, key, items, total, last, ...}. Хозяин счёта (host) отвечает на paid, drop_last, quit.

const Economy := preload("res://scripts/game/economy.gd")
const Touch := preload("res://scripts/game/touch.gd")
# ===== что можно крутить =====
const REACH := 2.6 ## м от места оплаты: дальше окна нет
const CARD := {beep = 0.9, len = 1.6} ## как в anim.json
const POOR_TIME := 4.0 ## с: красная строка «не хватает»
const PAPER_TIME := 7.0 ## с: чек на экране
const PAPER := {wide = 214.0, row = 17.0, rows = 12, rows_phone = 7}
const SELF := {reach = 1.1, away = 3.5, time = 0.9, beep = 0.5, eye = Vector3(0.17, 1.0, 0.12), bag = Vector3(0.58, 0.44, 0.0)}
const SCREEN := Vector2i(256, 192)
const SELF_SCREEN := Vector2i(192, 224)
# ==============================

var shop: Node
var game: Game
var till: ShopTill
var _rec := {} ## что оплачивают
var _host: Object
var _at := Vector3.ZERO ## где стоит покупатель, мир
var _how := "" ## "card" или "cash": рука уже идёт к терминалу
var _t := 0.0
var _done := false
var _poor := 0.0
var _slip: MeshInstance3D ## чек из принтера
var _view: SubViewport
var _view_ui: Control
var _quad: MeshInstance3D
var _shown := {} ## счёт на экране кассы
var _ui: Control
var _layer: CanvasLayer
var _paper := {} ## {lines: [[имя, цена]], total, left}
var _self := {} ## самообслуживание: счёт + {spot, node, t, auto}
var _font: Font = ThemeDB.fallback_font


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 7
	add_child(_layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_paint_paper)
	_layer.add_child(_ui)
	if shop and shop.has_signal("hall_gone"):
		shop.hall_gone.connect(_close_all)


func _close_all() -> void:
	if not _self.is_empty():
		quit(_self)
	if is_instance_valid(_quad):
		_quad.visible = false


# ---------- окно оплаты ----------

## показать выбор. Зовёт касса, когда всё пробито
func begin(rec: Dictionary, host: Object, at: Vector3) -> void:
	_rec = rec
	_host = host
	_at = at
	_how = ""
	_poor = 0.0


func end(rec: Dictionary) -> void:
	if rec.key == _rec.get("key", ""):
		_rec = {}
		_host = null
		_how = ""
		_choice(false)
	if is_instance_valid(_quad):
		_quad.visible = false
	_shown = {}


func _choice(on: bool) -> void:
	var hud := game.sys("hud") if game else null
	if hud == null:
		return
	if not on:
		hud.choose_off(self)
		return
	var economy := game.sys("economy")
	var head := ShopWords.t("pay_head", [money(_rec.total)])
	if _poor > 0.0:
		head = ShopWords.t("poor") + ". " + head
	hud.choose(self, head, [ShopWords.t("pay_card", [money(economy.bank)]), ShopWords.t("pay_cash", [money(economy.money)]),
		ShopWords.t("pay_drop", [_name(_rec.items[-1].id)]), ShopWords.t("pay_quit")], pick)


static func money(n: int) -> String:
	return Economy.format_sum(n)


func _name(id: String) -> String:
	return ShopWords.goods(shop.data.goods.get(id, {}))


## 0 картой, 1 наличными, 2 убрать последнюю, 3 уйти
func pick(i: int) -> void:
	if _rec.is_empty() or _how != "":
		return
	match i:
		0, 1:
			_try_pay("card" if i == 0 else "cash")
		2:
			_poor = 0.0
			if _host.drop_last(_rec):
				_refresh()
			else:
				_forget()
		3:
			var rec := _rec
			var host := _host
			_forget()
			host.quit(rec)


func _forget() -> void:
	if not _rec.is_empty():
		end(_rec)


func _try_pay(how: String) -> void:
	var economy := game.sys("economy")
	if till.bag and till.bag.room() < _rec.items.size():
		_toast(ShopWords.t("bag_full"))
		return
	if (economy.bank if how == "card" else economy.money) < _rec.total:
		_no_money()
		return
	_how = how
	_t = 0.0
	_done = false
	_choice(false)
	var player := game.sys("player")
	if shop.get("clips") and player:
		shop.clips.play(player.person, "pay_card")


func _no_money() -> void:
	_how = ""
	_poor = POOR_TIME
	till.sound("pay_bad", _local())
	if _rec.get("lane", 0):
		till._say(till.lanes[_rec.lane], "k_poor")
	till.step.emit(_rec.who, "poor")


func _local() -> Vector3:
	return till._xf.affine_inverse() * (_at + Vector3.UP)


## деньги берём один раз, на писк терминала
func _pay_step(dt: float) -> void:
	_t += dt
	if not _done and _t >= CARD.beep:
		_done = true
		var economy := game.sys("economy")
		if not (economy.spend_card(_rec.total, "shop") if _how == "card" else economy.spend(_rec.total, "shop")):
			_no_money()
			return
		till.sound("pay_ok", _local())
		_print(_rec)
	if _t >= CARD.len:
		var rec := _rec
		var host := _host
		_forget()
		host.paid(rec)


func _toast(text: String) -> void:
	var hud := game.sys("hud") if game else null
	if hud:
		hud.toast(text)


func _process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	_poor = maxf(0.0, _poor - dt)
	if not _paper.is_empty():
		_paper.left -= dt
		if _paper.left <= 0.0:
			_paper = {}
		_ui.queue_redraw()
	if not _self.is_empty():
		_self_step(dt)
	if _rec.is_empty():
		return
	if _how != "":
		_pay_step(dt)
		return
	var player := game.sys("player")
	_choice(player != null and not player.seated() and player.global_position.distance_to(_at) < REACH)


# ---------- чек ----------

func _print(rec: Dictionary) -> void:
	var lines := []
	var count := {}
	for it: Dictionary in rec.items: # одинаковые одной строкой
		count[it.id] = count.get(it.id, 0) + 1
	for id: String in count:
		lines.append([_name(id) + (" × %d" % count[id] if count[id] > 1 else ""), till.price(id) * count[id]])
	_paper = {lines = lines, total = rec.total, left = PAPER_TIME}
	if rec.get("lane", 0) == 0:
		return
	if is_instance_valid(_slip):
		_slip.queue_free()
	var d: Dictionary = till.lanes[rec.lane].d
	_slip = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.07, 0.16, 0.003)
	_slip.mesh = box
	add_child(_slip)
	_slip.top_level = true
	var from := Vector3(d.at[0] + 0.24, till._floor + 0.93, d.at[1] + 0.95)
	_slip.global_transform = till._xf * Transform3D(Basis(), from)
	var move := _slip.create_tween()
	move.tween_property(_slip, "global_position", till._xf * (from + Vector3(0, 0.14, 0)), 0.9)
	move.tween_interval(4.0)
	move.tween_callback(_slip.queue_free)


func _paint_paper() -> void:
	if _paper.is_empty() or _ui.size.y <= 0.0:
		return
	var state := game.sys("state")
	if state and not state.playing():
		return
	var touch := game.sys("touch")
	var phone: bool = game.quality == "phone" or (touch != null and touch.on)
	var s := Touch.dp_scale(_ui.size) if phone else maxf(1.0, _ui.size.y / 720.0)
	var v := _ui.size / s
	_ui.draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
	var most: int = PAPER.rows_phone if phone else PAPER.rows
	var lines: Array = _paper.lines
	var rows := mini(lines.size(), most)
	var row: float = PAPER.row
	var tall := row * (rows + (1 if lines.size() > most else 0) + 4) + 16.0
	var wide: float = PAPER.wide
	var slide := smoothstep(0.0, 0.5, PAPER_TIME - _paper.left) * smoothstep(0.0, 0.4, _paper.left) # выезжает и уезжает
	var at := Vector2(v.x - (wide + 14.0) * slide, v.y * (0.16 if phone else 0.24))
	var ink := Color(0.12, 0.12, 0.14)
	_ui.draw_rect(Rect2(at, Vector2(wide, tall)), Color(0.97, 0.96, 0.92))
	var y := at.y + row
	_put(str(shop.data.place.name), Vector2(at.x, y), wide, HORIZONTAL_ALIGNMENT_CENTER, 15, ink)
	y += row
	_put(ShopWords.t("receipt"), Vector2(at.x, y), wide, HORIZONTAL_ALIGNMENT_CENTER, 11, ink)
	for i in rows:
		y += row
		_put(lines[i][0], Vector2(at.x + 10.0, y), wide - 84.0, HORIZONTAL_ALIGNMENT_LEFT, 12, ink)
		_put(money(lines[i][1]), Vector2(at.x + 10.0, y), wide - 20.0, HORIZONTAL_ALIGNMENT_RIGHT, 12, ink)
	if lines.size() > most:
		y += row
		_put(ShopWords.t("and_more", [lines.size() - most]), Vector2(at.x + 10.0, y), wide - 20.0, HORIZONTAL_ALIGNMENT_LEFT, 12, ink)
	_ui.draw_line(Vector2(at.x + 10.0, y + 6.0), Vector2(at.x + wide - 10.0, y + 6.0), ink)
	y += row + 5.0
	_put(ShopWords.t("total"), Vector2(at.x + 10.0, y), wide - 20.0, HORIZONTAL_ALIGNMENT_LEFT, 15, ink)
	_put(money(_paper.total), Vector2(at.x + 10.0, y), wide - 20.0, HORIZONTAL_ALIGNMENT_RIGHT, 15, ink)
	_put(ShopWords.t("thanks"), Vector2(at.x, y + row), wide, HORIZONTAL_ALIGNMENT_CENTER, 11, ink)


func _put(text: String, at: Vector2, wide: float, align: HorizontalAlignment, size: int, color: Color) -> void:
	_ui.draw_string(_font, at, text, align, wide, size, color)


# ---------- экран кассы: рисуется только там, где стоит герой ----------

## place: [место в мире, размер в метрах]
func show_bill(rec: Dictionary, place: Array, size := SCREEN) -> void:
	if _view == null:
		_view = SubViewport.new()
		_view.disable_3d = true
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_view)
		_view_ui = Control.new()
		_view_ui.draw.connect(_paint_screen)
		_view.add_child(_view_ui)
		_quad = MeshInstance3D.new()
		_quad.mesh = QuadMesh.new()
		_quad.top_level = true
		_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_texture = _view.get_texture()
		_quad.material_override = glow
		add_child(_quad)
	_view.size = size
	_view_ui.size = size
	(_quad.mesh as QuadMesh).size = place[1]
	_quad.global_transform = place[0]
	_quad.visible = true
	_shown = rec
	_refresh()


func _refresh() -> void:
	if _view and not _shown.is_empty():
		_view_ui.queue_redraw()
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _paint_screen() -> void:
	var v := _view_ui.size
	var head := Color(1.0, 0.84, 0.31)
	_view_ui.draw_rect(Rect2(Vector2.ZERO, v), Color(0.09, 0.12, 0.17))
	_view_ui.draw_string(_font, Vector2(0, 24), str(shop.data.place.name), HORIZONTAL_ALIGNMENT_CENTER, v.x, 20, head)
	var items: Array = _shown.get("items", [])
	if items.is_empty():
		_view_ui.draw_string(_font, Vector2(0, v.y / 2.0), ShopWords.t("welcome"), HORIZONTAL_ALIGNMENT_CENTER, v.x, 17, Color.WHITE)
		return
	var rows := int((v.y - 84.0) / 20.0)
	var from := maxi(0, items.size() - rows)
	for i in range(from, items.size()):
		var y := 46.0 + (i - from) * 20.0
		var color := Color.WHITE if i == items.size() - 1 else Color(0.65, 0.72, 0.8)
		_view_ui.draw_string(_font, Vector2(10, y), _name(items[i].id), HORIZONTAL_ALIGNMENT_LEFT, v.x - 90.0, 16, color)
		_view_ui.draw_string(_font, Vector2(10, y), money(till.price(items[i].id)), HORIZONTAL_ALIGNMENT_RIGHT, v.x - 20.0, 16, color)
	_view_ui.draw_rect(Rect2(6, v.y - 40.0, v.x - 12.0, 34.0), Color(0.16, 0.59, 0.31))
	_view_ui.draw_string(_font, Vector2(14, v.y - 15.0), money(_shown.total), HORIZONTAL_ALIGNMENT_RIGHT, v.x - 28.0, 24, Color.WHITE)


# ---------- касса самообслуживания ----------

func ask(pos: Vector3) -> Dictionary:
	if not till.hero_bill().is_empty() or not _rec.is_empty():
		return {}
	var p := till._xf.affine_inverse() * pos
	if absf(p.y - till._floor) > 1.5:
		return {}
	var who := till._hero_who()
	for i in shop.data.selfpay.size():
		var s: Dictionary = shop.data.selfpay[i]
		var far := ShopTill._flat(p, s.stand)
		if far > SELF.reach:
			continue
		var out := {dist = 0.3 + far * 0.3, at = till._world(s.stand)}
		if not _self.is_empty() and _self.auto: # уже сканирует
			return {}
		if till._size(who) > 0:
			out.text = ShopWords.t("self_scan", [_name(who.cart.items[-1].id)])
			out.call = _self_start.bind(i, who)
			return out
		if not _self.is_empty() and _self.spot == i:
			out.text = ShopWords.t("self_pay")
			out.call = _self_pay
			return out
	return {}


func _self_start(i: int, who: Dictionary) -> void:
	if _self.is_empty() or _self.spot != i:
		if not _self.is_empty():
			quit(_self)
		_self = {who = who, key = "hero", items = [], total = 0, last = "", spot = i, node = null, now = {}, t = 0.0, bag = null, auto = true}
		var bag := MeshInstance3D.new()
		bag.mesh = shop.part("bag")
		till._space.add_child(bag)
		bag.position = _spot(i) + SELF.bag
		_self.bag = bag
	_self.who = who
	_self.auto = true
	var s := _spot(i)
	show_bill(_self, [till._xf * Transform3D(Basis(), s + Vector3(0, 1.24, -0.092)), Vector2(0.36, 0.42)], SELF_SCREEN)


func _spot(i: int) -> Vector3:
	var at: Array = shop.data.selfpay[i].at
	return Vector3(at[0], at[1], at[2])


## вещь из тележки к глазку сканера, писк, в пакет
func _self_step(dt: float) -> void:
	var player := game.sys("player")
	var stand := till._world(shop.data.selfpay[_self.spot].stand)
	if player == null or player.hp <= 0 or player.global_position.distance_to(stand) > SELF.away:
		var left := _self
		_forget()
		quit(left)
		return
	if not _self.auto:
		return
	var from := _spot(_self.spot)
	if _self.now.is_empty():
		var cart: Variant = _self.who.get("cart")
		if till._size(_self.who) == 0 or player.global_position.distance_to(stand) > ShopTill.NEAR_HERO:
			_self.auto = false
			if till._size(_self.who) == 0 and not _self.items.is_empty():
				_self_pay()
			return
		var got: Dictionary = cart.pop()
		if got.is_empty():
			_self.auto = false
			return
		_self.now = got
		_self.t = 0.0
		_self.node = till._make(got.id)
		_self.node.position = from + Vector3(-0.35, 0.75, 0.6)
		if shop.get("clips"):
			shop.clips.play(player.person, "put_belt", 0.9 / SELF.time * _self_speed())
		return
	var was: float = _self.t
	_self.t += dt * _self_speed()
	var t: float = _self.t
	var eye: Vector3 = from + SELF.eye
	var node: Node3D = _self.node
	if t < SELF.beep:
		node.position = (from + Vector3(-0.35, 0.75, 0.6)).lerp(eye, smoothstep(0.0, 0.4, t))
	else:
		var u := smoothstep(SELF.beep, SELF.time, t)
		var into: Vector3 = from + SELF.bag + Vector3(0, 0.12, 0)
		node.position = eye.lerp(into, u) + Vector3.UP * sin(u * PI) * 0.3
	if was < SELF.beep and t >= SELF.beep:
		_self.items.append({id = _self.now.id, run = _self.now.run})
		_self.total += till.price(_self.now.id)
		till.sound("beep", eye)
		_refresh()
	if t >= SELF.time:
		node.queue_free()
		_self.node = null
		_self.now = {}


func _self_speed() -> float:
	return clampf(1.0 + (till._size(_self.who) + _self.items.size() - ShopTill.FAST_FROM) * 0.12, 1.0, ShopTill.FAST_MOST)


func _self_pay() -> void:
	if not _self.items.is_empty():
		begin(_self, self, till._world(shop.data.selfpay[_self.spot].stand))


func paid(rec: Dictionary) -> void:
	till.sound("receipt", _spot(rec.spot) + Vector3.UP, 0.7)
	till.sound("bag_1", _spot(rec.spot) + Vector3.UP, 0.7)
	if till.bag:
		till.bag.take(rec.items)
	_self_clear()


func drop_last(rec: Dictionary) -> bool:
	var it: Dictionary = rec.items.pop_back()
	rec.total -= till.price(it.id)
	if shop.has_method("put_back"):
		shop.put_back(it.run)
	if rec.items.is_empty():
		_self_clear()
		return false
	return true


## не заплатил: всё обратно в тележку или на полки
func quit(rec: Dictionary) -> void:
	var at := till._xf * Transform3D(Basis(), _spot(rec.spot) + SELF.bag)
	if not rec.now.is_empty() and rec.t < SELF.beep:
		till._give_back(rec, rec.now, at)
	for it: Dictionary in rec.items:
		till._give_back(rec, it, at)
	_self_clear()


func _self_clear() -> void:
	ShopTill._free_all([_self.get("node"), _self.get("bag")])
	_self = {}
	_shown = {}
	if is_instance_valid(_quad):
		_quad.visible = false


## сколько неоплаченных вещей лежит на самообслуживании
func unpaid() -> int:
	return 0 if _self.is_empty() else _self.items.size() + int(not _self.now.is_empty() and _self.t < SELF.beep)
