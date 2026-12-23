extends RefCounted
## Клипы против эталона, снятого со старого Luau (tests/s3_clips_ref.json).


func test_sample_like_roblox(t: Object) -> void:
	var ref: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/s3_clips_ref.json"))
	for c: Dictionary in ref:
		var pose := FightCurve.sample(Clips.get_clip(c.clip), c.t)
		for joint: String in c.joints:
			var worst := 0.0
			for i in 6:
				worst = maxf(worst, absf(pose[joint][i] - c.joints[joint][i]))
			t.ok(worst <= 0.01, "%s %.3f %s: расхождение %s" % [c.clip, c.t, joint, worst])


func test_count_and_reach(t: Object) -> void:
	t.near(Clips.all().size(), 30, 0, "клипов")
	for name: String in ["Jab", "Cross", "Hook", "Heavy", "Kick", "Counter"]:
		var d := Clips.reach(Clips.get_clip(name))
		t.ok(d < 0.6, "%s не достаёт: %s" % [name, d])


## кости скелета после клипа там же, где их считает FightKin
func test_skeleton_matches_kin(t: Object) -> void:
	var sk := PersonMesh.build(21)
	for name: String in ["Jab", "Cross", "Kick", "Fall_Spin"]:
		var clip := Clips.get_clip(name)
		var pose := FightCurve.sample(clip, clip.len * 0.4)
		ClipPlayer.apply(sk, pose)
		var frames := FightKin.solve(pose)
		for r: Array in PersonMesh.RIG:
			var b := sk.find_bone(r[4])
			var global := Transform3D.IDENTITY
			while b >= 0:
				global = sk.get_bone_pose(b) * global
				b = sk.get_bone_parent(b)
			var part: Vector3 = global * (r[3] - r[6])
			t.ok(part.distance_to(frames[r[0]].origin) < 0.01, "%s %s: %s вместо %s" % [name, r[0], part, frames[r[0]].origin])
	sk.free()


func test_reach_values(t: Object) -> void:
	for name: String in ["Jab", "Cross", "Hook", "Heavy", "Kick", "Counter"]:
		print(name, " до цели ", snappedf(Clips.reach(Clips.get_clip(name)), 0.01))
	t.near(Clips.reach(Clips.get_clip("Jab")), 0.12, 0.03, "Jab как на старой картинке")
