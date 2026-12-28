extends "res://scripts/work/fire/fire_task.gd"
## Горит сухая трава у дороги: пять очагов, каждые 12 с ветер переносит огонь на соседнее место.

# ===== что можно крутить =====
const COUNT := 5
const WIND := 12.0 ## с
const JUMPS := 5 ## раз ветер успевает перенести
const FIELD := 10.0 ## м: радиус поля
const FAN := 2.4 ## рад: угол между местами, чтобы ложились ровно
# ==============================

var _at := Vector3.ZERO
var _free: Array[Vector3] = []
var _patch := {} ## место -> пятно травы
var _wind := WIND
var _jumped := 0
var _count := 0


func begin() -> void:
	make_water()
	_at = spot(data.at)
	for i in COUNT + JUMPS:
		var r := FIELD * sqrt((i + 0.6) / (COUNT + JUMPS))
		_free.append(work.ground(_at + Vector3(cos(i * FAN) * r, 0, sin(i * FAN) * r)))
	for p in _free:
		_grass(p)
	for i in COUNT:
		_light(_free.pop_front())
	steps(3)
	go("drive", 1, "grass_drive", 480.0)
	work.aim(park_at())


func _grass(p: Vector3) -> void:
	var node := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.9
	disc.bottom_radius = 2.1
	disc.height = 0.05
	disc.radial_segments = 14
	disc.rings = 0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color8(186, 158, 84)
	mat.roughness = 1.0
	disc.material = mat
	node.mesh = disc
	own(node)
	node.global_position = p + Vector3.UP * 0.02
	on_ground(node, 0.02)
	_patch[p] = mat


func _light(p: Vector3) -> void:
	water.add(p + Vector3.UP * 0.25, true, 0.4)
	(_patch[p] as StandardMaterial3D).albedo_color = Color8(52, 44, 36)
	_count += 1


func play(dt: float) -> void:
	var left: Array = water.alive()
	part = clampf(float(_count - left.size()) / (COUNT + _jumped), 0.0, 1.0)
	if act == "drive":
		if arrived():
			go_park(2)
		return
	if act == "park":
		if parked() or left.is_empty():
			work.radio("grass_wind")
			go("fight", 3, "grass_fight", 300.0)
		return
	if not hiding:
		_wind -= dt
	if _wind <= 0.0:
		_wind = WIND
		if not left.is_empty() and _jumped < JUMPS and not _free.is_empty():
			_jumped += 1
			_light(_free.pop_front())
			once("player", "grass_jump")
	if left.is_empty():
		work.radio("grass_done")
		thanks([])
		return
	var f: Dictionary = Water.nearest(left, game.focus().global_position)
	work.aim(f.at)
	count("grass_fight", _count - left.size(), _count)
