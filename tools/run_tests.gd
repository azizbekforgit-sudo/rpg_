extends SceneTree
## Тест: tests/test_<часть>_<что>.gd, extends RefCounted, функции test_*(t), внутри t.ok(условие, "текст") и t.near(a, b, допуск, "текст").

class T:
	var bad: Array[String] = []
	var n := 0
	func ok(v: bool, text: String) -> void:
		n += 1
		if not v:
			bad.append(text)
	func near(a: float, b: float, eps: float, text: String) -> void:
		ok(absf(a - b) <= eps, "%s: %s вместо %s" % [text, a, b])


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	var failed := 0
	var all := 0
	for f in DirAccess.get_files_at("res://tests"):
		if not f.begins_with("test_") or not f.ends_with(".gd") or (only.size() > 0 and not f.contains(only[0])):
			continue
		var s: GDScript = load("res://tests/" + f)
		if s == null or not s.can_instantiate():
			print("ПЛОХО ", f, ": не открывается")
			failed += 1
			continue
		var o: Object = s.new()
		for m in o.get_method_list():
			if m.name.begins_with("test_"):
				var t := T.new()
				await o.call(m.name, t)
				all += 1
				if t.n == 0:
					t.bad.append("ни одной проверки")
				if t.bad.size():
					failed += 1
				print("ПЛОХО " if t.bad.size() else "ok    ", f, " ", m.name, " ", t.bad)
	print("ИТОГО ", all, ", плохих ", failed)
	quit(1 if failed or all == 0 else 0)
