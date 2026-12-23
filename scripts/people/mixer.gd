class_name ClipMixer
## Перенос shared/Fight/Mixer.luau: какие клипы и с каким весом играют сейчас. Время даётся снаружи.
## tracks: Array словарей; layer 1: стойка и шаги, 2: удар, защита, падение


static func _smooth(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


static func play(tracks: Array, name: String, clip: Dictionary, layer: int, at: float, fade := 0.08, speed := 1.0) -> void:
	for t: Dictionary in tracks:
		if t.layer == layer and t.out_at == null:
			if clip.get("loop", false) and t.name == name:
				return # петля уже идёт
			t.out_at = at
			t.out_fade = fade
	tracks.append({name = name, clip = clip, layer = layer, at = at, speed = speed, fade = fade, out_fade = fade, out_at = null})
	tracks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.layer < b.layer if a.layer != b.layer else a.at < b.at)


static func stop(tracks: Array, layer: int, now: float, fade := -1.0) -> void:
	for t: Dictionary in tracks:
		if t.layer == layer and t.out_at == null:
			t.out_at = now
			t.out_fade = fade if fade >= 0 else t.fade


## что рисовать по порядку [{clip, t, w}]; кончившиеся убирает
static func active(tracks: Array, now: float) -> Array:
	var out := []
	for i in range(tracks.size() - 1, -1, -1):
		var t: Dictionary = tracks[i]
		var pos: float = (now - t.at) * t.speed
		if not t.clip.get("loop", false) and not t.clip.get("hold", false) and t.out_at == null and pos >= t.clip.len:
			t.out_at = t.at + t.clip.len / t.speed
			t.out_fade = maxf(t.fade, 0.12)
		var w: float = _smooth((now - t.at) / t.fade) if t.fade > 0 else 1.0
		if t.out_at != null:
			var gone: float = now - t.out_at
			if gone >= t.out_fade:
				tracks.remove_at(i)
				continue
			w *= 1.0 - _smooth(gone / t.out_fade)
		if w > 0:
			out.push_front({clip = t.clip, t = maxf(0.0, pos), w = w})
	return out
