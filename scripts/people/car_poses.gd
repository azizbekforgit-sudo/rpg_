class_name CarPoses
## Позы в машине: CarConfig.DrivePose, shared/FleetPoses и client/DriverPose. Значения {x, z} в градусах.


static func _v(t: Dictionary) -> Dictionary:
	var out := {}
	for k: String in t:
		out[k] = Vector3(t[k][0], 0, t[k][1])
	return out


static func _fleet(hip: float, knee: float, shoulder: float, spread: float, elbow: float, waist: Variant = null) -> Dictionary:
	var d := {LeftHip = [hip, 0], RightHip = [hip, 0], LeftKnee = [knee, 0], RightKnee = [knee, 0],
		LeftShoulder = [shoulder, spread], RightShoulder = [shoulder, -spread], LeftElbow = [elbow, 0], RightElbow = [elbow, 0]}
	if waist != null:
		d.Waist = [waist, 0]
	return d


## имя позы (car_drive, car_passenger, car_reach, car_half, car_climb, car_jack) → углы суставов; {} если не машинная
## car: имя модели машины для водителя, steer: -1..1, вправо = плюс
static func get_pose(pose: String, car := "", steer := 0.0) -> Dictionary:
	match pose:
		"car_reach":
			return _v({Waist = [-5, 0], LeftShoulder = [55, 0], LeftElbow = [15, 0]})
		"car_half":
			return _v({Waist = [-25, 0], Neck = [10, 0], LeftHip = [60, 0], RightHip = [60, 0], LeftKnee = [-70, 0], RightKnee = [-70, 0],
				LeftShoulder = [35, 0], RightShoulder = [35, 0], LeftElbow = [40, 0], RightElbow = [40, 0]})
		"car_passenger":
			return _v({Waist = [6, 0], Neck = [-4, 0], LeftHip = [80, 0], RightHip = [80, 0], LeftKnee = [-70, 0], RightKnee = [-70, 0],
				LeftShoulder = [25, 0], RightShoulder = [25, 0], LeftElbow = [35, 0], RightElbow = [35, 0]})
		"car_climb":
			return _v({Waist = [-10, 0], LeftHip = [85, 0], LeftKnee = [-90, 0], LeftShoulder = [110, 0], RightShoulder = [70, 0], LeftElbow = [20, 0]})
		"car_jack":
			return _v({Waist = [8, 0], LeftShoulder = [80, 0], RightShoulder = [80, 0], LeftElbow = [25, 0], RightElbow = [25, 0]})
		"car_wave_1", "car_wave_2": # водитель машет левой рукой у окна
			var f := get_pose("car_drive", car, steer)
			f.LeftShoulder = Vector3(95, 0, 8 if pose == "car_wave_1" else 34)
			f.LeftElbow = Vector3(70, 0, 0)
			return f
		"car_drive":
			var drive := {Waist = [12, 0], Neck = [-8, 0], LeftHip = [78, 0], RightHip = [78, 0], LeftKnee = [-50, 0], RightKnee = [-50, 0],
				LeftAnkle = [-10, 0], RightAnkle = [-10, 0], LeftShoulder = [55, 15], RightShoulder = [55, -15], LeftElbow = [0, 0], RightElbow = [0, 0]}
			var own := {}
			match car:
				"Sedan": own = _fleet(105, -55, 65, 30, 45)
				"FamilyVan": own = _fleet(90, -55, 50, 30, 67)
				"BeachCruiser": own = _fleet(105, -25, 80, -60, 135, -18)
				"Supercar": own = _fleet(105, 0, 95, -60, 135, -18)
				"MonsterTruck": own = _fleet(80, -55, 35, 30, 45)
				"CargoTruck": own = _fleet(80, -55, 20, 30, 67)
			drive.merge(own, true)
			var f := _v(drive)
			f.LeftShoulder.x -= steer * 14.0 # руки крутят руль: одна вверх, другая вниз
			f.RightShoulder.x += steer * 14.0
			return f
	return {}
