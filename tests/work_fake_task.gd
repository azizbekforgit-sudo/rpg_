extends WorkTask
## Поддельная задача для test_work_engine.gd

static var ended := 0

func begin() -> void:
	stage("go", 5.0)
	own(Node3D.new())
	own_npc(work.person("man_40", Vector3(4, 0, 0), {story = true}))
	work.aim(Vector3(10, 0, 0), "go")

func end() -> void:
	ended += 1

func bot(action: String) -> void:
	if action == "победил":
		finish()
