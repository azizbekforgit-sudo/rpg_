class_name FightCurve
## Перенос shared/Fight/Curve.luau: дорожка клипа + время → [x,y,z (градусы), px,py,pz (единицы модели)].
## Ключ: [t, x, y, z, "ease"?, px?, py?, pz?]. ease: как ПРИХОДИМ в этот ключ.


static func _smooth(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)


static func ease_value(name: String, k: float) -> float:
	match name:
		"linear": return k
		"in": return k * k
		"out": return 1.0 - (1.0 - k) * (1.0 - k)
		"back": # проскок 10 % и возврат
			return 1.1 * _smooth(k / 0.7) if k < 0.7 else 1.1 - 0.1 * _smooth((k - 0.7) / 0.3)
		"snap": # удар: 80 % пути за 30 % времени
			if k < 0.3:
				var a := k / 0.3
				return 0.8 * (1.0 - (1.0 - a) * (1.0 - a))
			return 0.8 + 0.2 * (k - 0.3) / 0.7
		"hold": return 1.0 if k >= 1.0 else 0.0
	return _smooth(k)


static func _values(key: Array) -> Array:
	var at := 5 if key.size() > 4 and key[4] is String else 4
	var out := [float(key[1]), float(key[2]), float(key[3]), 0.0, 0.0, 0.0]
	for i in 3:
		if key.size() > at + i:
			out[3 + i] = float(key[at + i])
	return out


static func track(keys: Array, t: float) -> Array:
	var n := keys.size()
	if t <= keys[0][0]:
		return _values(keys[0])
	if t >= keys[n - 1][0]:
		return _values(keys[n - 1])
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if keys[mid][0] <= t:
			lo = mid
		else:
			hi = mid
	var a: Array = keys[lo]
	var b: Array = keys[hi]
	var name: String = b[4] if b.size() > 4 and b[4] is String else "inout"
	var k := ease_value(name, (t - a[0]) / float(b[0] - a[0]))
	var va := _values(a)
	var vb := _values(b)
	for i in 6:
		va[i] += (vb[i] - va[i]) * k
	return va


static func time(clip: Dictionary, t: float) -> float:
	if clip.get("loop", false):
		return fposmod(t, clip.len)
	return clampf(t, 0.0, clip.len)


static func sample(clip: Dictionary, t: float) -> Dictionary:
	var at := time(clip, t)
	var pose := {}
	for name: String in clip.keys:
		pose[name] = track(clip.keys[name], at)
	return pose
