extends RefCounted
## Часы миссии: сколько осталось до конца смены. Опоздать не провал, а другие слова и без надбавки.
## Один счёт на все поездки миссии лежит в story.facts.left; повтор этапа возвращает время его начала.

const Words := preload("res://scripts/game/words.gd")

var _ctx: Object


func run(ctx: Object) -> void:
	_ctx = ctx
	var facts: Dictionary = ctx.story.facts
	if not facts.has("left"):
		facts.left = float(ctx.data.clock.seconds)
	var key: String = "left_" + ctx.stage.id
	if ctx.try_n > 1 and facts.has(key):
		facts.left = facts[key]
	facts[key] = facts.left


func step(dt: float) -> void:
	var facts: Dictionary = _ctx.story.facts
	facts.left -= dt
	var hud: Node = _ctx.game.sys("hud")
	if hud:
		hud.info(Words.f("До конца смены %s", [text(facts.left)]) if facts.left > 0 else Words.t("Смена кончилась, но едем!"))


static func text(left: float) -> String:
	var s := maxi(0, ceili(left))
	return "%d:%02d" % [s / 60, s % 60]


func arrived() -> void:
	if _ctx.stage.get("clock_end", false):
		_ctx.story.facts.on_time = _ctx.story.facts.left > 0.0
		if _ctx.story.facts.on_time:
			_ctx.story.bonus += int(_ctx.data.bonus.on_time)


func cleanup() -> void:
	var hud: Node = _ctx.game.sys("hud")
	if hud:
		hud.info("")
