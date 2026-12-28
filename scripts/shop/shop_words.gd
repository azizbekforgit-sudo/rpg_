class_name ShopWords
extends RefCounted
## Все надписи магазина на двух языках: ключ -> [узбекский, русский]. Дополняют все: добавил строки, сразу коммит.

const GameWords := preload("res://scripts/game/words.gd")
const W := {
	# тележка, корзинка, полка (K2)
	cart_take = ["Aravani olish", "Взять тележку"],
	cart_grab = ["Aravani ushlash", "Взяться за тележку"],
	cart_leave = ["Aravani qo'yish", "Отпустить тележку"],
	cart_back = ["Aravani joyiga qo'yish", "Вернуть тележку в ряд"],
	basket_take = ["Savatni olish", "Взять корзинку"],
	basket_grab = ["Savatni ko'tarish", "Поднять корзинку"],
	basket_leave = ["Savatni yerga qo'yish", "Поставить корзинку"],
	basket_back = ["Savatni joyiga qo'yish", "Вернуть корзинку"],
	take = ["Olish: %s", "Взять: %s"],
	put_back = ["Qaytarish", "Вернуть"],
	in_cart = ["Aravada", "В тележке"],
	in_basket = ["Savatda", "В корзинке"],
	in_hands = ["Qo'lda", "В руках"],
	sum = ["%s so'm", "%s сум"],
	hands_full = ["Qo'llar band. Arava yoki savat oling", "Руки заняты. Возьмите тележку или корзинку"],
	cart_full = ["Boshqa sig'maydi", "Больше не влезет"],
	gun_away = ["Avval qurolni yashiring", "Сначала уберите оружие"],
	cart_edge = ["Aravani ko'chaga olib chiqib bo'lmaydi", "На улицу тележку нельзя"],
}


static func t(key: String, args: Array = []) -> String:
	var pair: Array = W.get(key, [key, key])
	var text: String = pair[0] if GameWords.uz else pair[1]
	return text if args.is_empty() else text % args


## имя товара из shop.json на языке игры
static func goods(g: Dictionary) -> String:
	return str(g.get("uz" if GameWords.uz else "ru", ""))
