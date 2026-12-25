extends RefCounted
## Все звуки на месте, шаг длиннее на бегу.

const S := preload("res://scripts/game/sounds.gd")


func test_sounds(t: Object) -> void:
	for n: String in S.NAMES:
		var path := "res://assets/sounds/%s.wav" % n
		t.ok(ResourceLoader.exists(path) and (load(path) as AudioStreamWAV).get_length() > 0.05, "звук " + n)
	t.ok(S.stride(6.0) > S.stride(1.5), "бегом шаг длиннее")


## деньги и щелчок не обрывают звук победы
func test_screen_mix(t: Object) -> void:
	var s: Node = S.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	if s._screens.is_empty(): # корень ещё не в дереве
		s._ready()
	s.screen("success")
	var win: AudioStreamPlayer = s._screens[-1]
	var stream := win.stream
	s.screen("money")
	s.screen("ui_click")
	t.ok(stream != null and win.stream == stream, "победа звучит дальше")
	s.free()
