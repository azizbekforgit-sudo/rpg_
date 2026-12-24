extends RefCounted
## Этап choice: вопрос и 2-4 больших кнопки. Мышь, палец, 1-4, стрелки и Enter. Мир на паузе.

const Hud := preload("res://scripts/game/hud.gd")

var _ctx: Object
var _layer: CanvasLayer
var _buttons: Array = []
var _was_paused := false
var _mouse := 0
var _picked := -1
var _wait := 0.0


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
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.add_child(box)
	_layer.add_child(center)
	var k := maxf(1.0, ctx.story.get_viewport().get_visible_rect().size.y / 720.0)
	var head := Label.new()
	head.text = ctx.stage.get("question_uz" if lang == "uz" else "question", ctx.stage.question)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", int(38 * k))
	head.add_theme_color_override("font_color", Color.html("#ffc42e"))
	box.add_child(head)
	for i in ctx.stage.options.size():
		var o: Dictionary = ctx.stage.options[i]
		var b := Button.new()
		b.text = "%d.  %s" % [i + 1, o.get("uz" if lang == "uz" else "text", o.text)]
		b.custom_minimum_size = Vector2(460, 72) * k
		b.add_theme_font_size_override("font_size", int(28 * k))
		b.pressed.connect(_pick.bind(i))
		box.add_child(b)
		_buttons.append(b)
	_buttons[0].grab_focus()
	var tree: SceneTree = ctx.story.get_tree()
	_was_paused = tree.paused
	_mouse = Input.mouse_mode
	tree.paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _pick(i: int) -> void:
	if _picked >= 0:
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
	_free_world()
	for id: String in o.get("lines", []):
		_wait += _ctx.story.line_time(id)
	_ctx.say(o.get("lines", []))


func _free_world() -> void:
	_ctx.story.get_tree().paused = _was_paused
	Input.mouse_mode = _mouse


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
	for i in _buttons.size():
		if Input.is_physical_key_pressed(KEY_1 + i):
			_pick(i)
			return


func cleanup() -> void:
	if _picked < 0:
		_free_world()
	_layer.queue_free()
