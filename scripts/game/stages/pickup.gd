extends RefCounted
## Этап page: золотистый лист там, где упал последний. Подошёл ближе 6: взял. Старое: Stages/pickup.

const Fight := preload("res://scripts/game/stages/fight.gd")
const TAKE := 3.5
const LIES := 14.0 ## studs: упал у самых ног, лист отнесло ветром на столько: его видно, к нему подходят
const BEND := 0.8 ## с: наклонился и взял
const BACK := 10.0 ## при повторе игрок в стольких studs от листа
const BODIES := ["soya", "scarf_1", "scarf_2", "scarf_3"]

var _ctx: Object
var _at := Vector3.ZERO ## studs
var _sheet: Node3D
var _since := 0.0
var _taken := false
var _bend := 0.0


static func spot(ctx: Object) -> Vector3:
	var page: Dictionary = ctx.places.get_place("page")
	return page.pos if not page.is_empty() else Fight.zero_of(ctx).pos


func _remove_bodies() -> void:
	if _ctx.crew:
		for who: String in BODIES:
			_ctx.crew.remove(who)


## зовётся только при повторе (вырубили на странице): игрок снова у листа
func prepare(ctx: Object) -> void:
	_ctx = ctx
	var at := spot(ctx)
	_remove_bodies()
	var player: Node = ctx.game.sys("player")
	if player == null:
		return
	# отходим к середине дороги: там точно не стена
	var away: Vector3 = Fight.zero_of(ctx).pos - at
	away = Vector3(away.x, 0, away.z)
	var dir := away.normalized() if away.length() > 1.0 else Vector3.BACK
	player.teleport((at + dir * BACK + Vector3(0, 3, 0)) * U.STUD, atan2(dir.x, dir.z))


func run(ctx: Object) -> void:
	_ctx = ctx
	_at = spot(ctx)
	var hero: Node3D = ctx.game.sys("player")
	if hero:
		var me: Vector3 = hero.global_position / U.STUD
		if Vector2(me.x - _at.x, me.z - _at.z).length() < LIES:
			var to: Vector3 = Fight.zero_of(ctx).pos - me # к середине дороги: там точно не стена
			to = Vector3(to.x, 0, to.z)
			_at = Vector3(me.x, _at.y, me.z) + (to.normalized() if to.length() > 3.0 else Vector3.BACK) * LIES
			ctx.places.set_place("page", {pos = _at, yaw = 0.0})
	var sheet := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.6, 0.1, 2.2) * U.STUD
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color8(230, 190, 90, 204)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color8(230, 190, 90)
	box.material = mat
	sheet.mesh = box
	var light := OmniLight3D.new()
	light.light_color = mat.emission
	light.omni_range = 10.0 * U.STUD
	light.light_energy = 1.5
	sheet.add_child(light)
	sheet.position = (_at + Vector3(0, 1.2, 0)) * U.STUD
	sheet.rotation = Vector3(deg_to_rad(20), deg_to_rad(30), 0)
	ctx.story.add_child(sheet)
	_sheet = sheet
	ctx.goal(ctx.text("goal"), _at * U.STUD)


func step(dt: float) -> void:
	if _taken:
		_bend -= dt
		if _bend <= 0.0:
			_ctx.done()
		return
	_since += dt
	if _since < 0.1:
		return
	_since = 0.0
	var player: Node3D = _ctx.game.sys("player")
	if player == null or player.hp <= 0:
		return
	var away: Vector3 = player.global_position / U.STUD - _at
	if Vector2(away.x, away.z).length() <= TAKE and absf(away.y) <= 8.0:
		_taken = true
		_bend = BEND
		if player.has_method("show_pose"):
			player.show_pose("arrange")


func cleanup() -> void:
	var player: Node = _ctx.game.sys("player")
	if _taken and player and player.has_method("stop_pose"):
		player.stop_pose()
	if _sheet:
		_sheet.queue_free()
		_sheet = null
	if _taken: # дальше видео, лежащих убираем за ним
		_remove_bodies()
