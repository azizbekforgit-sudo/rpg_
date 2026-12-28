extends RefCounted
## Маленькие игры, вещи и тапчаны (план 20, задачи 7 и 9): только расчёты, без окна.

const Mini := preload("res://scripts/life/mini.gd")
const Bricks := preload("res://scripts/life/bricks_people.gd")
const Things := preload("res://scripts/life/things.gd")
const Tune := preload("res://scripts/life/tune.gd")


func test_tempo(t: RefCounted) -> void:
	var p := Mini.Tempo.new()
	p.hits = 2
	p.misses = 2
	p.at = p.middle
	p.press()
	t.ok(p.got == 1 and p.bad == 0, "в зелёном это попадание")
	p.at = p.middle + p.zone
	p.press()
	t.ok(p.bad == 1, "мимо зелёного это промах")
	t.ok(p.tick(0.01) == "", "игра ещё идёт")
	p.at = p.middle
	p.press()
	t.ok(p.tick(0.01) == "ok", "набрал попадания")
	for i in 200:
		p.tick(0.05)
		if p.at < 0.0 or p.at > 1.0:
			t.ok(false, "бегунок вышел за полоску")


func test_dice(t: RefCounted) -> void:
	for round_ in 20:
		var d := Mini.Dice.new()
		var word := ""
		for i in 4000:
			if word != "":
				break
			d.press()
			word = d.tick(0.05)
		t.ok(word == ("ok" if d.mine > d.his else "fail") and d.mine != d.his and d.n >= 3, "итог по сумме: %s %d:%d" % [word, d.mine, d.his])
	for f in range(1, 7):
		t.ok(Mini.Dice.pips(f).size() == f, "точек на грани %d" % f)


func test_cups(t: RefCounted) -> void:
	var c := Mini.Cups.new()
	for i in 400:
		c.tick(0.02)
	var got := c.order.duplicate()
	got.sort()
	t.ok(got == [0, 1, 2] and c._made == c.swaps, "стаканы переставлены и целы")


func test_prices(t: RefCounted) -> void:
	var p := Mini.Prices.new()
	p.ask_price = 30000
	t.ok(p.offers() == [30000, 23000, 15000], "три цены: %s" % [p.offers()])
	t.ok(p.offer(2, 0.99) == "" and p.ask_price == 27000, "отказал и уступил")
	t.ok(p.offer(0, 0.99) == "ok" and p.price == 27000, "полную цену берут всегда")
	t.ok(p.offer(3, 0.0) == "fail", "не надо")


func test_props_and_file(t: RefCounted) -> void:
	for n: String in ["sack", "non", "somsa", "piyola", "nard", "firewood", "wrench", "tray", "daraxt", "cat", "osh_qozoni", "narvon"]:
		var node := Bricks.make_prop(n)
		t.ok(node != null, "вещь " + n)
		if node:
			node.free()
	t.ok(Bricks.make_prop("нет такой") == null, "неизвестной вещи нет")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Things.FILE))
	PersonMesh.data(1)
	var keys := PersonMesh.people.values().map(func(p: Dictionary) -> String: return p.key)
	for look: String in data.tapchan.elders.looks:
		t.ok(look in keys, "нет человека " + look)
	for l: String in data.lines:
		t.ok(str(data.lines[l].ru) != "" and str(data.lines[l].uz) != "", "два языка: " + l)
	var n_ := range(200).filter(func(i: int) -> bool: return Things.lucky(i, 0.4)).size()
	t.ok(n_ > 70 and n_ < 90, "старики примерно у 40 %% тапчанов: %d из 200" % n_)


func test_tune(t: RefCounted) -> void:
	var from := Time.get_ticks_msec()
	var wav := Tune.make()
	var loud := 0
	for i in range(0, wav.data.size(), 2002):
		loud = maxi(loud, absi(wav.data.decode_s16(i)))
	t.ok(loud > 1500, "дутар слышно: %d" % loud)
	t.ok(Time.get_ticks_msec() - from < 5000, "мелодия считается быстро: %d мс" % (Time.get_ticks_msec() - from))
