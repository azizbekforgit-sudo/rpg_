extends Node
## Состояние игры: один хозяин режима, паузы, мыши и управления.
## Только этот файл меняет player.active, enter.locked, get_tree().paused и Input.mouse_mode.
## Остальные просят: hold("video") и release("video"). Причин может быть несколько сразу,
## управление возвращается, когда не осталось ни одной.

signal changed(mode: String)

## режим -> насколько он важнее других: показываем самый важный из тех, что держат
const RANK := {PLAY = 0, ARREST = 1, DEAD = 2, SHOP = 3, SHOW = 4, CHOICE = 5, MENU = 6}
const CURSOR := ["SHOP", "SHOW", "CHOICE", "MENU"] ## тут нужна мышь на экране
const CLEAN := ["SHOW", "MENU"] ## тут спрятаны полоски, карта и кнопки телефона

var game: Game
var _why := {} ## причина -> {mode, stop}
var _mode := "PLAY"
var _grab := false ## камера просит захватить мышь
var _clean := false


## держать игру. stop: ещё и мир стоит (ролик, выбор, пауза).
## Режим PLAY: игра идёт, но ноги игрока заняты (садится в машину, упал после прыжка)
func hold(why: String, mode_ := "SHOW", stop := false) -> void:
	if not RANK.has(mode_):
		push_error("[state] нет режима " + mode_)
		return
	_why[why] = {mode = mode_, stop = stop}
	_apply()


func release(why: String) -> void:
	if _why.erase(why):
		_apply()


func holds(why: String) -> bool:
	return _why.has(why)


func mode() -> String:
	return _mode


func playing() -> bool:
	return _mode == "PLAY"


## мир стоит
func stopped() -> bool:
	return _why.values().any(func(w: Dictionary) -> bool: return w.stop)


## камера: захватить мышь, пока идёт игра
func grab_mouse(on: bool) -> void:
	if on != _grab:
		_grab = on
		_mouse()


func _apply() -> void:
	var was := _mode
	_mode = "PLAY"
	for w: Dictionary in _why.values():
		if RANK[w.mode] > RANK[_mode]:
			_mode = w.mode
	var player := game.sys("player") if game else null
	if player:
		player.active = _why.is_empty()
	var enter := game.sys("enter") if game else null
	if enter:
		enter.locked = _mode != "PLAY"
	if is_inside_tree():
		get_tree().paused = stopped()
	_mouse()
	_screen()
	if _mode != was:
		changed.emit(_mode)


func _mouse() -> void:
	var want := Input.MOUSE_MODE_CAPTURED if _grab and _mode not in CURSOR else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want


func _screen() -> void:
	var clean := _mode in CLEAN
	if clean == _clean:
		return
	_clean = clean
	var hud := game.sys("hud") if game else null
	if hud:
		hud.visible_all(not clean)
	var touch := game.sys("touch") if game else null
	if touch:
		touch.visible = touch.on and not clean
