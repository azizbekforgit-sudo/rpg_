extends "res://scripts/work/fire/fire_task.gd"
## Учения во дворе части на время: размотать рукав, по лестнице в окно башни, вынести куклу. Рекорд на щите.

# ===== что можно крутить =====
const PAR := 75.0 ## с: быстрее платят полностью
const SLOW := 200.0 ## с: дольше платят половину
# ==============================

var _p := {} ## точки двора в мире
var _doll: Node3D
var _hose: MultiMeshInstance3D
var _laid: Array[Vector3] = []
var _run := 0.0
var _going := false


func begin() -> void:
	var file: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/work/fire/place.json"))
	for key: String in file.points.drill:
		_p[key] = work.place("fire") * v3(file.points.drill[key])
	_doll = Site.part("doll")
	own(_doll)
	_doll.global_transform = Transform3D(work.place("fire").basis, _p.doll)
	make_ladder()
	ladder.lean(_p.foot, _p.top + Vector3.UP * 0.9 + (_p.foot - _p.top).slide(Vector3.UP).normalized() * 1.1)
	ladder.exit_to = _p.top + Vector3.UP * 0.05
	_make_hose()
	stage("start", 240.0)
	work.aim(_p.start, "drill_start")


func _make_hose() -> void:
	_hose = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3(0.1, 0.07, 1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color8(214, 196, 150)
	box.material = mat
	mm.mesh = box
	mm.instance_count = 60
	mm.visible_instance_count = 0
	_hose.multimesh = mm
	own(_hose)


func play(dt: float) -> void:
	if _going:
		_run += dt
		work.clock(maxf(0.1, SLOW - _run))
	match stage_name:
		"hose":
			var at := hero().global_position
			if _laid.is_empty() or _laid[-1].distance_to(at) > 0.6 and _laid.size() < 60:
				_lay(at)
			if near(_p.foot, 1.8):
				_lay(_p.foot)
				part = 0.35
				work.radio("drill_climb")
				stage("up", 150.0)
				work.aim(_p.doll, "drill_up")
		"down":
			if near(_p.finish, 2.0) and hero().global_position.y < _p.finish.y + 1.5:
				_done()


func _lay(at: Vector3) -> void:
	if not _laid.is_empty() and _laid.size() < 60:
		var from: Vector3 = _laid[-1]
		var way := at - from
		if way.length() > 0.05 and absf(way.normalized().y) < 0.95:
			_hose.multimesh.set_instance_transform(_laid.size() - 1, Transform3D(Basis.looking_at(way, Vector3.UP) * Basis.from_scale(Vector3(1, 1, way.length())), (from + at) / 2 + Vector3.UP * 0.04))
			_hose.multimesh.visible_instance_count = _laid.size()
	_laid.append(at)


func use(pos: Vector3) -> Dictionary:
	match stage_name:
		"start":
			return e_at(pos, _p.start, "ask_start", func() -> void:
				_going = true
				work.radio("drill_go")
				stage("reel", 120.0)
				work.aim(_p.hose, "drill_reel"))
		"reel":
			return e_at(pos, _p.hose, "ask_hose", func() -> void:
				_lay(_p.hose)
				stage("hose", 120.0)
				work.aim(_p.foot, "drill_hose"))
		"up":
			return e_at(pos, _p.doll, "ask_doll", _take)
	return {}


func _take() -> void:
	part = 0.7
	var things := game.sys("things")
	if things and things.hands:
		things.hands.carry(_doll)
	stage("down", 150.0)
	work.aim(_p.finish, "drill_down")


func _done() -> void:
	_going = false
	work.clock(0.0)
	var best: Variant = work.memo("drill_best")
	if best == null or _run < float(best):
		work.memo("drill_best", snappedf(_run, 0.1))
		work.radio("drill_record")
	else:
		work.radio("drill_done")
	var site: Node = work.worlds.get("fire")
	if site and site.has_method("show_record"):
		site.show_record()
	thanks([], clampf(remap(_run, PAR, SLOW, 1.0, 0.5), 0.5, 1.0))
