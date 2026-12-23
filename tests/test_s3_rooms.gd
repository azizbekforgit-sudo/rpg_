extends RefCounted
## Люди заведений и водители в машинах.

const PeopleScript := preload("res://scripts/people/people.gd")


static func _place(kind: String) -> Dictionary:
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/places.json"))
	for p: Dictionary in (list if list is Array else list.places):
		if p.kind == kind:
			return p
	return {}


func test_layout(t) -> void:
	seed(2)
	for kind: String in RoomPeople.STAFF:
		var place := _place(kind)
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rooms/%s.json" % kind))
		var got := RoomPeople.layout(place, data)
		var plan: Dictionary = RoomPeople.STAFF[kind]
		var guests: int = got.size() - plan.workers.size()
		t.ok(guests >= plan.guests.count[0] and guests <= plan.guests.count[1], "%s: гостей %d" % [kind, guests])
		for person: Dictionary in got:
			t.ok(RoomLogic.gap(place, person.goal.x / U.STUD, person.goal.z / U.STUD) == 0.0, "%s: внутри стен" % kind)
	var cafe := JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rooms/Cafe.json")) as Dictionary
	t.ok(RoomPeople.chairs(_place("Cafe"), cafe).size() >= 8, "в кафе есть 8 стульев")


class FakeCar extends Node3D:
	var seats := [{driver = true, pos = Vector3(-0.3, 0.2, 0)}, {driver = false, pos = Vector3(0.3, 0.2, 0)}]
	var driver := ""
	var kind := "sedan"

	func driver_seat() -> int:
		return 0


func test_seat_unseat(t) -> void:
	var p: Node = PeopleScript.new()
	var car := FakeCar.new()
	car.position = Vector3(10, 0, 10)
	var id: int = p.seat(1, car)
	var n: Variant = p.get_npc(id)
	t.ok(id > 0 and car.driver == str(id) and n.anim == "car_drive", "сел за руль")
	car.position = Vector3(20, 0, 10)
	p.step(0.05, [])
	t.ok(Vector2(n.pos.x - 20, n.pos.z - 10).length() < 1.0, "едет вместе с машиной: %s" % n.pos)
	t.ok(not p.hit(id, 50.0), "за стеклом не достать")
	p.unseat(id, Vector3(5, 0, 5))
	t.ok(n.seat == -1 and n.pos == Vector3(5, 0, 5) and n.anim == "", "вышел")
	car.free()
	p.free()


func test_wear(t) -> void:
	t.ok(PersonMesh._dressed("LeftUpperArm", [1, 2, 3], "red") == PersonMesh.WEAR.red.color, "рука перекрашена")
	t.ok(PersonMesh._dressed("LeftUpperLeg", [1, 2, 3], "red") == [1, 2, 3], "у красных ноги свои")
	t.ok(PersonMesh._dressed("LeftUpperLeg", [1, 2, 3], "black") == PersonMesh.WEAR.black.color, "у чёрных и ноги")
	t.ok(PersonMesh._dressed("LeftHand", [1, 2, 3], "black") == [1, 2, 3], "кисти свои")
	var a := PersonMesh.build(65, "black")
	var b := PersonMesh.build(65)
	t.ok((a.get_child(0) as MeshInstance3D).mesh != (b.get_child(0) as MeshInstance3D).mesh, "наряд в своей сетке")
	a.free()
	b.free()
