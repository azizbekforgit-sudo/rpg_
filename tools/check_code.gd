extends SceneTree
## Открывает каждый .gd из scripts и tools без окна. Ошибки Godot пишет в лог,
## разбирает их tools/godot.py (команда code).

func _init() -> void:
	var files := PackedStringArray()
	for dir in ["res://scripts", "res://tools"]:
		_collect(dir, files)
	for f in files:
		if load(f) == null:
			print("CHECK_BAD ", f)
	print("CHECK_DONE ", files.size())
	quit()


func _collect(dir: String, into: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			into.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(d), into)
