extends RefCounted
## Этап police: уйти от полиции. Старое: Stages/police.

const Fight := preload("res://scripts/game/stages/fight.gd")

var _ctx: Object
var _since := 0.0
var _over := false


func prepare(ctx: Object) -> void:
	ctx.cars.ready_taxi(ctx, ctx.places.offset(Fight.zero_of(ctx), 5.5, 0))


func run(ctx: Object) -> void:
	_ctx = ctx
	if ctx.cars.get_car("taxi") == null:
		prepare(ctx)
	ctx.cars.repair("taxi")
	ctx.cars.remember(ctx)
	var wanted: Node = ctx.game.sys("wanted")
	var taxi: Object = ctx.cars.get_car("taxi")
	if wanted:
		var stage: Dictionary = ctx.stage
		wanted.story({stars = int(stage.stars), star_off_every = stage.star_off_every, hidden_for = stage.hidden_for, cars = int(stage.cars)},
			taxi.global_position if taxi else Vector3.ZERO)
		wanted.busted.connect(_on_busted)
	ctx.say(ctx.stage.lines)


func _on_busted(_stars: int) -> void:
	if not _over:
		_over = true
		_ctx.fail("busted")


func step(dt: float) -> void:
	_since += dt
	if _since < 0.2 or _over:
		return
	_since = 0.0
	var player: Node = _ctx.game.sys("player")
	if player and player.hp <= 0:
		return # смерть сбрасывает звёзды, но это провал, а не отрыв
	if _ctx.cars.get_car("taxi") == null or _ctx.cars.health("taxi") <= 0:
		_over = true
		_ctx.fail("car_destroyed")
		return
	_ctx.goal(_ctx.stage.goal)
	var wanted: Node = _ctx.game.sys("wanted")
	if wanted == null or wanted.stars == 0:
		_over = true
		_ctx.say(_ctx.stage.lines_end)
		_ctx.done()


func cleanup() -> void:
	var wanted: Node = _ctx.game.sys("wanted")
	if wanted:
		if wanted.busted.is_connected(_on_busted):
			wanted.busted.disconnect(_on_busted)
		wanted.story({}, Vector3.ZERO)
