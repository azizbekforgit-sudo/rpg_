class_name ReactClip
## Перенос shared/Fight/ReactClip.luau: клип для побитого. fx: {react, kind, with}. "" = ничего не играть.

const HEAD := {jab = "Hit_HeadL", hook = "Hit_HeadL", cross = "Hit_HeadR", heavy = "Hit_HeadR", counter = "Hit_HeadR", kick = "Hit_Belly"}
const FALL := {hook = "Fall_Spin", heavy = "Fall_Back", kick = "Fall_Back", counter = "Fall_Back"}


static func pick(fx: Dictionary, from_back: bool) -> String:
	var react: String = fx.get("react", "")
	var kind: String = fx.get("kind", "")
	if kind == "broken" or react == "stagger":
		return "Block_Break"
	if react == "fall" or react == "down":
		return FALL.get(fx.get("with", ""), "Fall_Knees")
	if kind == "block":
		return "Block_Hit"
	if react == "":
		return ""
	if from_back:
		return "Hit_Back"
	return HEAD.get(fx.get("with", ""), "Hit_HeadL")
