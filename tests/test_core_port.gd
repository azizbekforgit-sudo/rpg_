extends RefCounted
## Перенос не потерял ни одной детали. Не менять и не ослаблять.

func test_map(t: Object) -> void:
	var r: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map/report.json"))
	t.ok(r.ok, "сверка карты")
	t.near(r.total - r.get("added", 0), 1383859, 0, "деталей старой карты") # added: новые места (city_new.py)
	t.near(r.visible + r.invisible + r.replaced, r.total, 0, "видимые, невидимые и заменённые новыми моделями")
	var n := 0
	for c: String in ["0_0", "big", "3_5"]:
		var f := FileAccess.open("res://assets/map/%s.nvm" % c, FileAccess.READ)
		t.ok(f != null and f.get_buffer(4).get_string_from_ascii() == "NVM1", "кусок " + c)
		n += 1


func test_people(t: Object) -> void:
	PersonMesh.data(1)
	t.near(PersonMesh.people.size(), 137, 0, "жителей") # 92 старых, 40 новых (new_things.py) и 5 людей сюжета (plan4_people.py)
	var sk := PersonMesh.build(15)
	t.near(sk.get_bone_count(), 15, 0, "суставов")
	var box: AABB = (sk.get_child(0) as MeshInstance3D).mesh.get_aabb()
	t.near(box.position.y, 0.0, 0.05, "ступни на земле")
	sk.free()


func test_pose_like_roblox(t: Object) -> void:
	var f: Dictionary = Pose.compute("Walk", 5.0, PI / 2, 0.0)[0]
	t.near(f.LeftHip.x, 28.0, 0.001, "шаг: бедро")
	f = Pose.compute("Walk", 12.0, 0.0, 0.0)[0]
	t.near(f.LeftKnee.x, -80.0, 0.001, "бег: колено")
