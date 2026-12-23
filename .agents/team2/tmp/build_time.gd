extends SceneTree
## замер сборки четырёх новых зданий
func _initialize() -> void:
	var city := City.new()
	root.add_child(city)
	city.call("_make_looks") if city.has_method("_make_looks") else null
	quit()
