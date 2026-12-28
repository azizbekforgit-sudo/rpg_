extends RefCounted
## Вид мира (задача 10): вывески.

func test_signs(t: Object) -> void:
	var extra: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Signs.FILE))
	var count := 0
	var bad := 0
	for key: String in extra:
		for s: Dictionary in extra[key].signs:
			var l := Signs.label(s)
			count += 1
			var n := Vector3(s.normal[0], s.normal[1], s.normal[2]).normalized()
			if l.basis.z.dot(n) < 0.99 or l.basis.determinant() < 0.9 or l.double_sided or l.pixel_size <= 0:
				bad += 1
			l.free()
	t.ok(count > 2000 and count < 2700, "вывесок %d" % count)
	t.near(bad, 0, 0, "смотрят не по нормали или зеркальные")
