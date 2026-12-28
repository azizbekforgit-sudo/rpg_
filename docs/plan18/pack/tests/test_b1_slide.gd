extends RefCounted
## Пробел за рулём: прямо это стоп, с поворотом занос (enter.gd, slide_time)
const Enter := preload("res://scripts/cars/enter.gd")
const DT := 1.0 / 60.0


func test_slide(t: Object) -> void:
	t.ok(Enter.slide_time(0.0, true, 0.0, 16.0, DT) <= 0.0, "прямо с пробелом: стоп")
	t.ok(Enter.slide_time(0.0, true, 1.0, 16.0, DT) > 0.0 and Enter.slide_time(0.0, true, -1.0, 16.0, DT) > 0.0, "пробел с A или D: занос")
	t.ok(Enter.slide_time(0.0, false, 1.0, 16.0, DT) <= 0.0, "без пробела заноса нет")
	t.ok(Enter.slide_time(0.0, true, 1.0, 3.0, DT) <= 0.0, "на малой скорости просто тормоз")
	t.ok(Enter.slide_time(Enter.SLIDE_HOLD, true, 0.0, 16.0, DT) > 0.0, "руль идёт с A на D: занос не обрывается")
