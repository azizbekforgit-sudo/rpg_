class_name ShopWords
extends RefCounted
## Все надписи магазина на двух языках: ключ -> [узбекский, русский]. Дополняют все: добавил строки, сразу коммит.

const GameWords := preload("res://scripts/game/words.gd")
const W := {
	# ценник над полкой (K1)
	tag_price = ["%s so'm", "%s сум"],
	tag_kilo = ["%s / kg", "%s за кг"],
	tag_empty = ["Tugadi", "Закончилось"],
	# тележка, корзинка, полка (K2)
	cart_take = ["Aravani olish", "Взять тележку"],
	cart_grab = ["Aravani ushlash", "Взяться за тележку"],
	cart_leave = ["Aravani qo'yish", "Отпустить тележку"],
	cart_back = ["Aravani joyiga qo'yish", "Вернуть тележку в ряд"],
	basket_take = ["Savatni olish", "Взять корзинку"],
	basket_grab = ["Savatni ko'tarish", "Поднять корзинку"],
	basket_leave = ["Savatni yerga qo'yish", "Поставить корзинку"],
	basket_back = ["Savatni joyiga qo'yish", "Вернуть корзинку"],
	basket_stays = ["Savat do'konda qoldi", "Корзинка осталась в магазине"],
	take = ["Olish: %s", "Взять: %s"],
	put_back = ["Qaytarish", "Вернуть"],
	in_cart = ["Aravada", "В тележке"],
	in_basket = ["Savatda", "В корзинке"],
	in_hands = ["Qo'lda", "В руках"],
	sum = ["%s so'm", "%s сум"],
	hands_full = ["Qo'llar band. Arava yoki savat oling", "Руки заняты. Возьми тележку или корзинку"],
	cart_full = ["Boshqa sig'maydi", "Больше не влезет"],
	gun_away = ["Avval qurolni yashiring", "Сначала уберите оружие"],
	cart_edge = ["Aravani ko'chaga olib chiqib bo'lmaydi", "На улицу тележку нельзя"],
	# касса, оплата, пакет, охранник (K3)
	lay = ["Mahsulotlarni lentaga qo'yish", "Выложить на ленту"],
	queue = ["Navbatga turish · oldinda %d", "Встать в очередь · впереди %d"],
	queue_leave = ["Navbatdan chiqish", "Выйти из очереди"],
	lane_shut = ["Kassa yopiq. %d-kassa ishlayapti", "Касса закрыта. Работает касса %d"],
	lane_none = ["Kassa yopiq", "Касса закрыта"],
	bag_take = ["Paketni olish", "Взять пакет"],
	pay_head = ["To'lov: %s so'm", "К оплате: %s сум"],
	pay_card = ["Karta bilan · kartada %s", "Картой · на карте %s"],
	pay_cash = ["Naqd pul · cho'ntakda %s", "Наличными · в кармане %s"],
	pay_drop = ["Oxirgisini olib tashlash: %s", "Убрать последнее: %s"],
	pay_quit = ["To'lamasdan ketish", "Не платить и уйти"],
	poor = ["Pul yetmaydi", "Не хватает денег"],
	total = ["JAMI", "ИТОГО"],
	receipt = ["CHEK", "ЧЕК"],
	thanks = ["Xaridingiz uchun rahmat!", "Спасибо за покупку!"],
	and_more = ["yana %d ta", "и ещё %d"],
	self_scan = ["Skanerlash: %s", "Сканировать: %s"],
	self_pay = ["To'lash", "Оплатить"],
	welcome = ["XUSH KELIBSIZ", "ДОБРО ПОЖАЛОВАТЬ"],
	bag_open = ["Paket · %d", "Пакет · %d"],
	bag_head = ["Paket: %d ta mahsulot", "Пакет: вещей %d"],
	bag_eat = ["%s × %d · +%d", "%s × %d · +%d"],
	bag_more = ["Yana ovqat", "Ещё еда"],
	bag_close = ["Yopish", "Закрыть"],
	bag_no_food = ["Yeyishga narsa yo'q", "Готовой еды нет"],
	bag_full = ["Paketga sig'maydi: 40 tadan ko'p emas", "В пакет не влезет: не больше 40 вещей"],
	bag_put_car = ["Paketni mashinaga qo'yish", "Положить пакет в машину"],
	bag_get_car = ["Paketni mashinadan olish · %d", "Взять пакет из машины · %d"],
	bag_kept = ["Paket mashinada", "Пакет в машине"],
	ate = ["Yedingiz: %s", "Съедено: %s"],
	not_hungry = ["Och emassiz", "Вы не голодны"],
	theft = ["To'lang yoki tovarni qaytaring: %d", "Оплати или верни товар: осталось %d с"],
	theft_give = ["Tovarni qaytarish", "Отдать неоплаченное"],
	theft_free = ["Qo'riqchi kechirdi", "Охранник простил"],
}


static func t(key: String, args: Array = []) -> String:
	var pair: Array = W.get(key, [key, key])
	var text: String = pair[0] if GameWords.uz else pair[1]
	return text if args.is_empty() else text % args


## имя товара из shop.json на языке игры
static func goods(g: Dictionary) -> String:
	return str(g.get("uz" if GameWords.uz else "ru", ""))
