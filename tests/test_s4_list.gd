extends RefCounted
## Список переноса S4: все старые файлы названы, пустых статусов нет.

const FILES := ["StoryService", "EconomyService", "EconomyConfig", "DataLogic", "DataService", "BankService",
	"Bank.client", "ShopService", "Shop.client", "GameEvents", "MissionService", "Courier", "WantedService",
	"DispatchService", "Hud.client", "TouchControls", "TouchLayout", "StoryScreen", "StoryLayout", "VideoShow",
	"VideoLogic", "Media", "ChapterOne", "Places", "StoryCars", "Pilot", "DriveLogic", "Crew", "CrewLogic",
	"Stages/go_to", "Stages/video", "Stages/drive_to", "Stages/escape", "Stages/chase", "Stages/fight",
	"Stages/pickup", "Stages/police", "Config"]


func test_list_complete(t: Object) -> void:
	var text := FileAccess.get_file_as_string("res://docs/port/S4_LIST.md")
	for f: String in FILES:
		t.ok(text.contains(f), "нет файла " + f)
	for line: String in text.split("\n", false):
		if line.begins_with("|") and not line.begins_with("| ---"):
			var cells := line.split("|")
			t.ok(cells.size() == 5 and cells[1].strip_edges() != "" and cells[3].strip_edges() != "", "пустая ячейка: " + line)
