class_name ClipPlayer
extends RefCounted
## Перенос shared/Fight/ClipPlayer.luau: пишет позу клипов в кости поверх того, что уже стоит.
## Один на человека. Звать step каждый кадр после обычной позы.

const SLOW := 0.35 ## замедление 0,5× на последнем упавшем

const STOP := 0.05 ## с: на попадании движение замирает

static var _slow_at := -INF
static var _stop_at := -INF

var skeleton: Skeleton3D
var tracks: Array = []


func _init(sk: Skeleton3D) -> void:
	skeleton = sk


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


static func slow() -> void:
	_slow_at = now()


## удар попал: все клипы драки замирают на STOP
static func hit_stop() -> void:
	if not stopped():
		_stop_at = now()


static func stopped() -> bool:
	return now() - _stop_at < STOP


func clear() -> void:
	tracks.clear()


func play(name: String, layer: int, at := -1.0, fade := 0.08, speed := 1.0) -> void:
	var clip := Clips.get_clip(name)
	if clip.is_empty():
		push_warning("ClipPlayer: нет клипа " + name)
		return
	ClipMixer.play(tracks, name, clip, layer, at if at >= 0 else now(), fade, speed)


func stop(layer: int, fade := -1.0) -> void:
	ClipMixer.stop(tracks, layer, now(), fade)


func busy() -> bool:
	return not tracks.is_empty()


func step(at := -1.0) -> void:
	if tracks.is_empty():
		return
	var t := at if at >= 0 else (_stop_at if stopped() else now())
	if t - _slow_at < 2.0:
		t -= 0.5 * clampf(t - _slow_at, 0.0, SLOW)
	for item: Dictionary in ClipMixer.active(tracks, t):
		apply(skeleton, FightCurve.sample(item.clip, item.t), item.w)


## одна поза клипа на скелет с весом w
static func apply(sk: Skeleton3D, pose: Dictionary, w := 1.0) -> void:
	for name: String in pose:
		var b := sk.find_bone(name)
		if b < 0:
			continue
		var v: Array = pose[name]
		var rot := FightKin.euler(v[0], v[1], v[2])
		var pos := sk.get_bone_rest(b).origin + Vector3(v[3], v[4], v[5])
		if w < 1.0:
			rot = sk.get_bone_pose_rotation(b).slerp(rot, w)
			pos = sk.get_bone_pose_position(b).lerp(pos, w)
		sk.set_bone_pose_rotation(b, rot)
		sk.set_bone_pose_position(b, pos)
