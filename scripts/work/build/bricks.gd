extends BuildTask
## Каменщик: шесть кирпичей с поддона, потом держать E у светлой линии. Стенка остаётся навсегда.

const EACH := 0.6 ## с на кирпич
const PACK := 6
const ARM := {RightShoulder = Vector3(48, 0, 0), RightElbow = Vector3(50, 0, 0)}

var base := 0 ## столько кирпичей уже лежало
var total := 36
var done := 0
var pack := 0
var _full := PACK ## сколько взял: от этого бежит кольцо

var _line: Node3D
var _wait := 0.0
var _laying := false


func begin() -> void:
	site = find_site()
	where = _wall_site(site.pick(int(data.get("site", 0))))
	base = int(site.house(where).get("wall", 0)) / BuildSite.BRICKS * BuildSite.BRICKS
	if base >= site.bricks_total(): # все стенки стоят: последнюю перекладываем
		base -= BuildSite.BRICKS
	total = clampi(int(data.get("n", 36)), 6, BuildSite.BRICKS)
	site.show_bricks(where, base)
	_line = own(site.prop("glowline")) as Node3D
	steps(2)
	_next()


## своя площадка; там всё сложено: ближняя, где есть место
func _wall_site(first: int) -> int:
	for i: int in [first] + range(site.count()):
		if int(site.house(i).get("wall", 0)) < site.bricks_total():
			return i
	return first


func _spot() -> Vector3:
	return site.xf(where) * site.brick_at(base + mini(done, total - 1))


func _next() -> void:
	var p := site.brick_at(base + mini(done, total - 1))
	var wall: Array = site.data.points.walls[(base + mini(done, total - 1)) / BuildSite.BRICKS]
	_line.global_transform = Transform3D(site.xf(where).basis, site.xf(where) * Vector3(wall[0], p.y + 0.03, wall[2]))
	_line.visible = pack > 0
	if pack > 0 and step_no != 2: # круг один на всю стенку: с середины достаёт до обоих концов
		step_to(2, "st_lay", 180.0)
		walk_zone(at([wall[0], 0.1, wall[2] + 0.9]))
	elif pack == 0:
		step_to(1, "st_pack", 180.0)
		walk_zone(at("brick_pallet") + site.xf(where).basis * Vector3(0, 0, 1.2))
	work.goal(step_key, done, total)


func ask(pos: Vector3) -> Dictionary:
	if pack > 0:
		return prompt(pos, _spot(), "lay", nothing, REACH, true)
	return prompt(pos, at("brick_pallet"), "take_brick", _take)


func _take() -> void:
	pack = mini(PACK, total - done)
	_full = pack
	take("stack")
	sound("land", hero(), 0.5)
	_next()


func go(dt: float) -> void:
	if pack > 0 and bag != null and not _laying and not carrying(): # уронил стопку: взять новую
		pack = 0
		_next()
	slow(pack > 0, 0.75)
	var on := pack > 0 and beside(_spot()) and holding()
	if on:
		ring((_full - pack + _wait / EACH) / _full)
	if on != _laying:
		_laying = on
		var h := hands()
		if h and pack > 0:
			h.arms(ARM if on else h.CARRY, 14.0 if on else 0.0)
	if not on:
		return
	_wait += dt
	if _wait < EACH:
		return
	_wait = 0.0
	done += 1
	pack -= 1
	part = float(done) / total
	site.show_bricks(where, base + done)
	sound("prop_pole", _spot(), 0.35)
	if done == total / 2:
		work.say("mason", "bricks_row")
	if pack == 0:
		put_away()
		_laying = false
	if done >= total:
		work.say("mason", "bricks_end")
		site.keep_bricks(where, base + BuildSite.BRICKS) # ряд до конца доложат каменщики
		site.add(where)
		finish()
		return
	_next()


func stop() -> void:
	site.show_bricks(where, int(site.house(where).get("wall", 0)))
