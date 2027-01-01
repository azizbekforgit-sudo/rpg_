extends RefCounted
## Пробел за рулём: прямо это стоп, с поворотом занос (enter.gd, slide_time)
const Enter := preload("res://scripts/cars/enter.gd")
const DT := 1.0 / 60.0


func test_slide(t: Object) -> void:
	t.ok(Enter.slide_time(0.0, true, 0.0, 16.0, DT) <= 0.0, "прямо с пробелом: стоп")
	t.ok(Enter.slide_time(0.0, true, 1.0, 16.0, DT) > 0.0 and Enter.slide_time(0.0, true, -1.0, 16.0, DT) > 0.0, "пробел с A или D: занос")
	t.ok(Enter.slide_time(0.0, false, 1.0, 16.0, DT) <= 0.0, "без пробела заноса нет")
	t.ok(Enter.slide_time(0.0, true, 1.0, 3.0, DT) > 0.0, "на малой скорости разворот на месте")
	t.ok(Enter.slide_time(0.0, true, 1.0, 0.5, DT) <= 0.0, "почти стоит без газа: просто тормоз")
	t.ok(Enter.slide_time(Enter.SLIDE_HOLD, true, 0.0, 16.0, DT) > 0.0, "руль прямо: занос не обрывается")


func test_goal(t: Object) -> void:
	t.near(CarPhysics.drift_goal(1.0, 1.0), -CarPhysics.DRIFT_ANGLE, 0.001, "руль вправо до упора: нос вправо на весь угол")
	t.near(CarPhysics.drift_goal(1.0, 0.0), -CarPhysics.DRIFT_LOW, 0.001, "руль прямо: малый угол")
	t.near(CarPhysics.drift_goal(-1.0, -1.0), CarPhysics.DRIFT_ANGLE, 0.001, "влево так же")
