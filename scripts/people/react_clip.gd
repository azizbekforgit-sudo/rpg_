class_name ReactClip
## Клип для побитого. fx: {react, kind, with, hp}. "" = ничего не играть.

const HEAD := {jab = "Hit_HeadL", hook = "Hit_HeadL", cross = "Hit_HeadR", heavy = "Hit_HeadR", counter = "Hit_HeadR", kick = "Hit_Belly"}
const WEAK := 25.0 ## здоровья меньше: оседает на колени


static func pick(fx: Dictionary, from_back: bool) -> String:
	var react: String = fx.get("react", "")
	var kind: String = fx.get("kind", "")
	if react == "fall" or react == "down":
		return _fall(fx, from_back)
	if kind == "broken" or react == "stagger":
		return "Block_Break"
	if kind == "block":
		return "Block_Hit"
	if react == "":
		return ""
	if from_back:
		return "Hit_Back"
	return HEAD.get(fx.get("with", ""), "Hit_HeadL")


## сбоку закрутило, в живот или сзади осел на колени, спереди в голову на спину.
## Нокаут (здоровье ноль) падает по удару: иначе все падали бы на колени
static func _fall(fx: Dictionary, from_back: bool) -> String:
	if fx.react == "fall" and fx.get("hp", FightModel.HP) < WEAK:
		return "Fall_Knees"
	var with: String = fx.get("with", "")
	if with == "hook":
		return "Fall_Spin"
	if from_back or (with == "kick" and fx.has("kind")): # без kind: сбила машина (people.gd)
		return "Fall_Knees"
	return "Fall_Back"
