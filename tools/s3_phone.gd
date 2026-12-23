extends "res://tools/s3_live.gd"
## Задача 70: игра в телефонном режиме глазами игрока. Каждый шаг даёт снимок docs/proof/s3_live_ph_*.png.


func _initialize() -> void:
	Game.quality = "phone"
	super._initialize()


func _phone_shot(name: String) -> void:
	game.sys("camera").cam.make_current() if "cam" in game.sys("camera") else null
	await _wait(0.4)
	var touch: Node = game.sys("touch")
	var hud: Node = game.sys("hud")
	print("ph_", name, ": кнопки ", touch._current().values(), " | подсказка '", hud._prompt, "' | цель '", hud._goal, "'")
	print("    игрок ", player.global_position.snappedf(0.1), " на полу ", player.is_on_floor(), " квартал готов ", game.is_ready)
	await _shot("ph_" + name)


func _case_walk() -> void:
	player.teleport(home, 0.0)
	await _wait(3.0)
	await _phone_shot("01_start")


func _case_fight() -> void:
	_clean()
	var n: Variant = _resident(7, player.global_position + Vector3(0, 0, -1.5), {stat = "tough"})
	await _wait(0.5)
	await _phone_shot("02_near")
	var touch: Node = game.sys("touch")
	touch._send("talk", 1.0)
	await _wait(0.3)
	touch._send("talk", 0.0)
	await _wait(0.6)
	await _phone_shot("03_talk")
	brain.force(n.id, "Fight", {enemy = {kind = "player", id = 1}})
	for i in 4:
		touch._send("attack", 1.0)
		await _wait(0.1)
		touch._send("attack", 0.0)
		await _wait(0.7)
	await _phone_shot("04_fight")
	people.despawn(n.id)


func _case_drive() -> void:
	await _wait(9.0) # драка должна кончиться, иначе в машину не пускают
	var enter: Node = game.sys("enter")
	var car: Node3D = game.sys("cars").all.filter(func(c: Node3D) -> bool: return not c.has_meta("story_locked")).front()
	player.teleport(car.to_global(Vector3(-2.2, 0.3, 0)), 0.0)
	await _wait(2.0)
	await _phone_shot("05_bycar")
	enter.enter(car)
	await _wait(5.0)
	var touch: Node = game.sys("touch")
	touch._send("move_forward", 1.0)
	await _wait(2.0)
	await _phone_shot("06_drive")
	touch._send("move_forward", 0.0)
	await _wait(1.0)
	enter.eject()
	await _wait(1.0)


func _case_story() -> void:
	var story: Node = game.sys("story")
	print("глава пошла: ", story.begin())
	await _wait(3.0)
	await _phone_shot("07_story")
	await _wait(6.0)
	await _phone_shot("08_story_later")
	story.abort()
	await _wait(3.0)
	await _phone_shot("09_after_abort")


func _case_cards() -> void:
	var hud: Node = game.sys("hud")
	player.teleport(home, 0.0)
	await _wait(1.0)
	var wanted: Node = game.sys("wanted")
	wanted._demo(3)
	hud.say("aziz", "Это проверка длинной реплики на узком экране телефона: она не должна налезать на кнопки внизу и на карту.", 6.0)
	hud.toast("Заказ выполнен: +15 000 сум")
	await _phone_shot("10_stars_say")
	hud.done("Седьмой пассажир", 500000)
	await _phone_shot("11_reward")
	await _wait(6.0)
	hud.busted()
	await _phone_shot("12_busted")
	await _wait(4.0)
	wanted.clear()


func _case_places() -> void:
	var rooms: Node = game.sys("rooms")
	for kind: String in ["Cafe", "Bank", "Mansion"]:
		var list: Array = rooms.live.filter(func(r: Dictionary) -> bool: return r.place.kind == kind)
		if list.is_empty():
			print("нет заведения ", kind)
			continue
		var room: Dictionary = list[0]
		player.teleport(RoomPeople.point(room.place, 0, 27) + Vector3.UP * 0.3, 0.0)
		await _wait(2.0)
		player.teleport(RoomPeople.point(room.place, 0, 8) + Vector3.UP * 0.3, 0.0)
		await _wait(3.0)
		await _phone_shot("13_" + kind.to_lower())


func _case_pause() -> void:
	var touch: Node = game.sys("touch")
	touch._send("pause", 1.0)
	await create_timer(0.3).timeout
	touch._send("pause", 0.0)
	await create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/s3_live_ph_14_pause.png")
	print("пауза: ", paused)
