extends RefCounted
## Удар идёт по нажатию: короткое нажатие один лёгкий, держишь 0,3 с: за ним сильный.

const World := preload("res://tests/test_a2_fight.gd").World


class Hands extends "res://scripts/people/combat.gd":
	func now() -> float:
		return (rules.world as World).time
	func _can_hit() -> bool:
		return true


## press() убирает телефон из руки героя: без героя удар не начнётся
class Man extends CharacterBody3D:
	func drop_phone() -> void:
		pass


## [когда пошёл удар, имя клипа]; hold: сколько держали
func _swings(hold: float, far := 1.0) -> Array:
	var w := World.new()
	w.time = 0.0
	var man := {pos = Vector3.ZERO, look = Vector3.FORWARD, hp = 100.0, seated = false, running = false, weakness = 1.0, stat = "", hostile = true}
	w.bodies = {p1 = man, n1 = man.duplicate()}
	w.bodies.n1.pos = Vector3(0, 0, -far)
	w.bodies.n1.hp = 1000.0
	var hands := Hands.new()
	hands.rules = CombatRules.new(w)
	hands._player = Man.new()
	hands.press()
	var down := true
	for i in 120:
		w.time += 1.0 / 60.0
		if down and w.time >= hold:
			down = false
			hands.release()
		hands._hold()
		hands.rules.tick()
	hands._player.free()
	hands.free()
	return w.events.filter(func(e: Dictionary) -> bool: return e.key == "p1" and e.what == "swing").map(func(e: Dictionary) -> Array: return [e.at - e.run, e.clip])


func test_tap(t: Object) -> void:
	var got := _swings(0.1)
	t.ok(got.size() == 1 and got[0][1] == "Jab", "короткое нажатие: один лёгкий, а не %s" % [got])
	t.ok(got.size() > 0 and got[0][0] < 0.02, "рука пошла сразу, а не %s" % [got])
	t.ok(_swings(0.28).size() == 1, "чуть не додержал: всё ещё один")


func test_hold(t: Object) -> void:
	for far: float in [1.0, 3.5]: # вплотную и с подбегом
		var got := _swings(1.0, far)
		t.ok(got.size() == 2 and got[0][1] == "Jab" and got[1][1] == "Heavy", "держал: лёгкий и сильный, а не %s (враг в %.1f м)" % [got, far])
		t.ok(got.size() < 2 or got[1][0] < 0.75, "сильный без паузы: %s" % [got])
