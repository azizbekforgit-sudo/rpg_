class_name StimulusBus
extends RefCounted
## Чувства жителей (server/Services/StimulusBus.luau). Позиции в метрах, dist копии события в studs (для NpcDecide).

signal delivered(npc, s: Dictionary) ## житель заметил (после задержки реакции)
signal raw(s: Dictionary) ## само событие, один раз

const FOV_COS := 0.34202 ## сектор 140°
const MERGE_DIST := 5.0
const MERGE_TIME := 1.0
const BUMP_GAP := 2.0

var near := Callable() ## (pos, r) -> жители
var los := Callable() ## (from, to) -> true, если не упёрся в стену
var clock := Callable()
var random := func() -> float: return randf()
var _queue: Array = []
var _recent: Array = []
var _last_bump := {}


static func _same(a: Dictionary, b: Dictionary) -> bool:
	return a.get("kind") == b.get("kind") and a.get("id") == b.get("id")


static func in_sector(npc: Variant, pos: Vector3) -> bool:
	var d := Vector2(pos.x - npc.pos.x, pos.z - npc.pos.z)
	if d.length() < 0.5 * U.STUD:
		return true
	return (-sin(npc.yaw) * d.x - cos(npc.yaw) * d.y) / d.length() >= FOV_COS


func clear_line(from: Vector3, to: Vector3) -> bool:
	return los.call(from, to) if los.is_valid() else true


## [видел, слышал, расстояние м]; луч не больше одного и только когда от него что-то зависит
func sense(npc: Variant, kind: String, pos: Vector3) -> Array:
	var k: Dictionary = NpcDecide.KINDS[kind]
	var dist: float = pos.distance_to(npc.pos)
	var clear := []
	var line := func() -> bool:
		if clear.is_empty():
			clear.append(clear_line(npc.pos, pos))
		return clear[0]
	var seen: bool = dist <= k.see and in_sector(npc, pos) and line.call()
	var heard: bool = dist <= k.hear and (seen or dist <= k.hear / 2.0 or line.call())
	return [seen, heard, dist]


func _merged(s: Dictionary, t: float) -> bool:
	_recent = _recent.filter(func(r: Dictionary) -> bool: return t - r.time < MERGE_TIME)
	return _recent.any(func(r: Dictionary) -> bool:
		return r.kind == s.kind and _same(r.source, s.source) and _same(r.victim, s.victim) and r.pos.distance_to(s.pos) <= MERGE_DIST)


## data: {source: {kind, id}, victim: {kind, id}, power}; false = отброшено
func emit(kind: String, pos: Vector3, data := {}) -> bool:
	if not NpcDecide.KINDS.has(kind) or not pos.is_finite():
		push_warning("StimulusBus: плохое событие " + kind)
		return false
	var t: float = clock.call()
	var s := {kind = kind, pos = pos, source = data.get("source", {}), victim = data.get("victim", {}), power = data.get("power", 0.0), time = t}
	var src: Dictionary = s.source
	if src.get("kind") == "player" and not src.has("id"): # посадка и аварии шлют игрока без номера
		src = src.merged({id = 1})
		s.source = src
	if kind == "bump" and not src.is_empty():
		var key := "%s%s" % [src.kind, src.id]
		if t - _last_bump.get(key, -INF) < BUMP_GAP:
			return false
		_last_bump[key] = t
	if _merged(s, t):
		return false
	_recent.append(s)
	raw.emit(s)
	if not near.is_valid():
		return true
	var k: Dictionary = NpcDecide.KINDS[kind]
	for npc: Variant in near.call(pos, float(maxi(k.see, k.hear))):
		if src.get("kind") == "npc" and src.get("id") == npc.id: # на своё событие не реагирует
			continue
		var victim: bool = s.victim.get("kind") == "npc" and s.victim.get("id") == npc.id
		if kind == "carRush" and not victim: # отскакивает только тот, на кого едут
			continue
		var got := sense(npc, kind, pos)
		if not (victim or got[0] or got[1]):
			continue
		var copy := s.duplicate()
		copy.dist = got[2] / U.STUD
		copy.is_victim = victim
		copy.seen = got[0]
		var delay := 0.0 # рефлекс перед машиной без задержки
		if kind != "carRush":
			delay = 0.15 + 0.45 * random.call()
			if npc.stat == "old":
				delay += 0.3
		_queue.append({at = t + delay, npc = npc, s = copy})
	return true


func step(t: float) -> void:
	var due := []
	var rest := []
	for q: Dictionary in _queue:
		(due if q.at <= t else rest).append(q)
	_queue = rest
	due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
	for q: Dictionary in due:
		delivered.emit(q.npc, q.s)
