extends Node
## Свой транспорт (PLAN.md, пункт 37): последний велик, скутер, самокат или скейт игрока стоит там, где оставил,
## и переживает выход из игры. Мета "mine": такой велик bike_parking не убирает. Заводит hud.gd.

var game: Game
var bike: Bike = null ## свой; может стоять или ехать под игроком

var _since := 0.0


## на чём игрок сейчас едет; null: пешком или в машине
static func of(game_: Game) -> Bike:
	var enter := game_.sys("enter") if game_ else null
	return enter.bike_of_player() as Bike if enter and enter.has_method("bike_of_player") else null


## свой, оставленный без игрока; null: такого нет или игрок на нём
func parked() -> Bike:
	return bike if is_instance_valid(bike) and bike != of(game) else null


## после сохранения и города: ставим, где оставил
func restore() -> void:
	var save := game.sys("save")
	var kept: Variant = save.take("bike") if save else null
	if not kept is Dictionary or not kept.get("pos") is Array or kept.pos.size() != 3 or str(kept.get("kind")) not in Bike.KINDS:
		return
	var color: Variant = Color.html(kept.color) if Color.html_is_valid(str(kept.get("color", ""))) else null
	bike = Bike.create(kept.kind, color)
	bike.set_meta("mine", true)
	if color != null:
		bike.set_meta("color", color)
	game.add_child(bike)
	if kept.get("deco") is float:
		bike.set_meta("deco", int(kept.deco))
		BikeColors.decorate(bike, int(kept.deco))
	bike.global_position = Vector3(kept.pos[0], kept.pos[1], kept.pos[2])
	bike.rotation.y = float(kept.get("yaw", 0.0))


func _process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	var riding := of(game)
	_since += dt
	if riding != null:
		if riding != bike:
			if is_instance_valid(bike):
				bike.remove_meta("mine") # прежний теперь обычный
			bike = riding
			bike.set_meta("mine", true)
			_since = 1.0
	elif bike != null and (not is_instance_valid(bike) or bike.rider != null and bike.rider != game.sys("player") or not bike.has_meta("mine")):
		bike = null # пропал, увели или вернул хозяину
		_store()
		return
	if _since >= 1.0:
		_since = 0.0
		_store()


func _store() -> void:
	var save := game.sys("save")
	if save == null:
		return
	if not is_instance_valid(bike):
		save.store("bike", {})
		return
	var p := bike.global_position
	var color: Variant = bike.get_meta("color", null)
	save.store("bike", {kind = bike.kind, pos = [p.x, p.y, p.z], yaw = bike.rotation.y,
		color = (color as Color).to_html(false) if color is Color else "", deco = bike.get_meta("deco") if bike.has_meta("deco") else null})
