extends RefCounted
## Все звуки на месте, шаг длиннее на бегу.

const S := preload("res://scripts/game/sounds.gd")


func test_sounds(t: Object) -> void:
	for n: String in S.NAMES:
		var path := "res://assets/sounds/%s.wav" % n
		t.ok(ResourceLoader.exists(path) and (load(path) as AudioStreamWAV).get_length() > 0.05, "звук " + n)
	t.ok(S.stride(6.0) > S.stride(1.5), "бегом шаг длиннее")
