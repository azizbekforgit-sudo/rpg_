extends RefCounted
## Замок сборки карты (scripts/core/map_lock.gd): пока файл есть, надпись и пауза. Настоящий assets/BUILDING не трогаем.

const LOCK := "user://test_building"


func test_lock(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	DirAccess.remove_absolute(LOCK)
	t.ok(not MapLock.busy(LOCK), "нет файла: не занято")
	var lock := MapLock.new()
	lock.file = LOCK
	tree.root.add_child(lock)
	lock._process(MapLock.EVERY)
	t.ok(lock._text == null and not tree.paused, "нет сборки: игра идёт")
	FileAccess.open(LOCK, FileAccess.WRITE).close()
	t.ok(MapLock.busy(LOCK), "файл есть: занято")
	lock._process(MapLock.EVERY)
	t.ok(lock._text != null and tree.paused, "сборка началась: надпись и пауза")
	DirAccess.remove_absolute(LOCK)
	lock._process(MapLock.EVERY)
	t.ok(lock._text != null and lock._text.text.begins_with("Карта готова") and tree.paused, "сборка кончилась: просит открыть игру заново")
	tree.paused = false
	lock.free()
