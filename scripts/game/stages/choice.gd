extends RefCounted
## Этап choice: вопрос и 2-4 ответа внизу по центру. Мышь, палец или цифра. Пробел и ручник ничего не выбирают. Мир на паузе.

const Hud := preload("res://scripts/game/hud.gd")

var _ctx: Object
var _layer: CanvasLayer
var _buttons: Array = []
var _picked := -1
var _wait := 0.0
var _age := 0.0
var _ready_ := false ## цифры отпустили: нажатое до окна не считается

const EARLY := 0.5 ## с: окно только открылось, случайное нажатие не считаем


func run(ctx: Object) -> void:
	_ctx = ctx
	var lang: String = ctx.story.lang()
	ctx.goal("")
	_layer = CanvasLayer.new()
	_layer.layer = 28
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	ctx.story.add_child(_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(dim)
	var view: Vector2 = ctx.story.get_viewport().get_visible_rect().size
	var k := maxf(1.0, view.y / 720.0)
	var wide := minf(460.0 * k, view.x * 0.4)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(8 * k))
	box.custom_minimum_size.x = wide
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_bottom = -60.0 * k
	box.offset_top = box.offset_bottom
	box.offset_left = -wide / 2.0
	box.offset_right = wide / 2.0
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_layer.add_child(box)
	var head := Label.new()
	head.text = ctx.stage.get("question_uz" if lang == "uz" else "question", ctx.stage.question)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", int(28 * k))
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_theme_color_override("font_color", Color.html("#ffc42e"))
	box.add_child(head)
	for i in ctx.stage.options.size():
		var o: Dictionary = ctx.stage.options[i]
		var b := Button.new()
		b.text = "%d.  %s" % [i + 1, o.get("uz" if lang == "uz" else "text", o.text)]
		b.custom_minimum_size = Vector2(wide, 56 * k)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", int(22 * k))
		b.pressed.connect(_pick.bind(i))
		box.add_child(b)
		_buttons.append(b)
	ctx.game.sys("state").hold("choice", "CHOICE", true)


func _pick(i: int) -> void:
	if _picked >= 0 or _age < EARLY:
		return
	_picked = i
	_layer.visible = false
	var o: Dictionary = _ctx.stage.options[i]
	var facts: Dictionary = _ctx.story.facts
	if o.get("right", false):
		facts.right = facts.get("right", 0) + 1
		_ctx.story.bonus += int(_ctx.data.get("bonus", {}).get("per_right", 0))
	if o.has("remember"):
		facts.get_or_add("remember", []).append(o.remember)
	_ctx.game.sys("state").release("choice")
	for id: String in o.get("lines", []):
		_wait += _ctx.story.line_time(id)
	_ctx.say(o.get("lines", []))


func hold(on: bool) -> void:
	if _picked < 0:
		_layer.visible = not on


func step(dt: float) -> void:
	if _picked >= 0:
		_wait -= dt
		if _wait <= 0.0:
			_ctx.done()
		return
	hold(false)
	_age += dt
	var down := range(_buttons.size()).filter(func(i: int) -> bool: return Input.is_physical_key_pressed(KEY_1 + i))
	if down.is_empty():
		_ready_ = true
	elif _ready_:
		_pick(down[0])


func cleanup() -> void:
	_ctx.game.sys("state").release("choice")
	_layer.queue_free()
