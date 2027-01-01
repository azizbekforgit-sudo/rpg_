class_name RoomText
## Русские слова вместо английских и расцветки копий: перенос shared/Rooms/RoomText.luau.
## Узбекские переводы этих русских слов лежат в game/words.gd.

const Words := preload("res://scripts/game/words.gd")

const RU := {
	"Order": "Заказать", "Take one": "Взять", "Pay": "Оплатить", "Sit": "Сесть", "Start": "Запустить",
	"Read": "Читать", "Buy": "Купить", "Take": "Взять", "Make": "Сделать", "Look": "Посмотреть",
	"Open or close": "Открыть или закрыть", "Stop or start": "Стоп или пуск", "Ring the bell": "Позвонить",
	"Coffee": "Кофе", "Cake": "Торт", "Orange juice": "Сок", "Shelf": "Полка", "Fresh fruit": "Фрукты",
	"Fresh bread": "Хлеб", "Checkout": "Касса", "Fridge": "Холодильник", "Stool": "Табурет", "Chair": "Стул",
	"Sofa": "Диван", "Bench": "Скамейка", "Books": "Книги", "Washing machine": "Стиральная машина",
	"Dryer": "Сушилка", "Soap": "Мыло", "Door": "Дверь", "Turning platform": "Круг", "About this car": "Об этой машине",
	"Reception": "Стойка", "Paint colours": "Цвета краски",
	"Chapter one. It was raining, and the coffee was good.": "Глава первая. Шёл дождь, а кофе был хорош.",
	"One box of soap. It smells like lemons.": "Коробка мыла. Пахнет лимоном.",
	"Our star. Every line on it was drawn by hand.": "Наша гордость. Каждую линию рисовали руками.",
	"People love this one. Easy to drive and easy to park.": "Её любят: легко водить и легко ставить.",
	"It arrived this week. The seats still smell new.": "Приехала на этой неделе. Сиденья ещё пахнут новым.",
	"Welcome to Motor House! Which car do you like?": "Добро пожаловать! Какая машина нравится?",
	"Twelve colours. Purple goes one second faster. Maybe.": "Двенадцать цветов. Фиолетовая быстрее на секунду. Наверное.",
	"Mmm, hot coffee!": "Горячий кофе!", "Fresh and cold!": "Свежий, холодный!", "So good! One more?": "Вкусно! Ещё один?",
	"YANGI YILINGIZ BILAN!": "С НОВЫМ ГОДОМ!", "NAVOIY  2027": "НАВОИ  2027", "2027 GACHA": "ДО 2027",
	"9 KUN 05:30:00": "СКОРО ПРАЗДНИК", "ISSIQ CHOY": "ГОРЯЧИЙ ЧАЙ", "SHIRINLIKLAR": "СЛАДОСТИ",
	"Open": "Открыть", "New Year present": "Подарок", "Talk": "Поговорить", "Qorbobo": "Корбобо", "Qorqiz": "Коркиз",
	"Pet": "Погладить", "Camel": "Верблюд", "Snowman": "Снеговик",
	"Hot tea": "Горячий чай", "Novvot": "Новвот",
	"Yangi yilingiz bilan! Were you good this year?": "С Новым годом! Хорошо себя вели в этом году?",
	"Hello! Help me light the tree. Press the big button!": "Здравствуйте! Как вам наша ёлка?",
	"The camel says: hmmmph. It has walked here from Qizilqum.": "Верблюд фыркает: он пришёл из самых Кызылкумов.",
	"It rarely snows this much in Navoiy, so he is very proud of himself.": "Столько снега в Навои бывает редко, вот он и гордится.",
	"Warm at last!": "Наконец согрелись!", "Crunch! So sweet.": "Хрустит! Как сладко.", "Yangi yil muborak!": "С Новым годом!",
	"PASTA  RICE": "МАКАРОНЫ  РИС", "SALE\n-50%": "СВЕЖИЙ\nПРИВОЗ", "SNACKS": "ЗАКУСКИ", "CEREAL  TEA": "КРУПЫ  ЧАЙ",
	"0.89": "20 000", "1.20": "20 000", "1.99": "20 000", "2.49": "20 000", "BAKERY": "ХЛЕБ",
	"FRESH  FRUIT  AND  VEGETABLES": "ФРУКТЫ  И  ОВОЩИ", "BASKETS": "КОРЗИНЫ", "TODAY": "СЕГОДНЯ",
	"COFFEE  2.5\nLATTE  3.0\nTEA  1.8": "КОФЕ  15 000\nСОК  15 000", "CAKE  3.5\nBUN  2.0\nJUICE  2.8": "ТОРТ  30 000",
	"DRYERS": "СУШКА", "WASH   DRY   SMILE": "СТИРКА И СУШКА", "SOAP": "МЫЛО", "DRINKS": "НАПИТКИ",
	"1  LOAD\n2  SOAP\n3  START": "1  БЕЛЬЁ\n2  МЫЛО\n3  ПУСК", "SEE YOU SOON!": "ДО ВСТРЕЧИ!",
	"1  FOAM": "1  ПЕНА", "2  BRUSHES": "2  ЩЁТКИ", "3  RINSE": "3  ОПОЛАСКИВАНИЕ", "4  DRY": "4  СУШКА",
	"DRIVE\nSLOWLY": "ЕДЬТЕ\nТИХО", "OFFICE": "ОФИС", "STAR OF\nTHE ROOM": "ЗВЕЗДА\nСАЛОНА",
	"BEST\nSELLER": "ХИТ\nПРОДАЖ", "NEW\nTHIS YEAR": "НОВИНКА", "WELCOME": "ДОБРО ПОЖАЛОВАТЬ",
	"SAFE\nPOINT": "МЕСТО\nСБОРА", "FIRE": "ОГОНЬ", "VILLA  NAVRUZ": "ВИЛЛА  НАВРУЗ",
	"FIND YOUR NEXT CAR": "ВЫБЕРИТЕ МАШИНУ", "WHEELS": "КОЛЁСА", "CHOOSE A COLOUR": "ВЫБЕРИТЕ ЦВЕТ",
}
const TITLE := { # главная вывеска вида: на неё ставится имя места
	"FoodShop": "CORNER MARKET", "Cafe": "BEAN AND BUN", "Laundry": "BUBBLE LAUNDRY",
	"CarWash": "SPLASH CAR WASH", "CarShowroom": "MOTOR HOUSE", "Mansion": "VILLA  NAVRUZ",
}
const HELLO := {
	"FoodShop": ["Здравствуйте! Всё свежее.", "Заходите, берите корзину.", "Добрый день! Касса здесь."],
	"Cafe": ["Здравствуйте! Кофе горячий.", "Добро пожаловать, садитесь.", "Добрый день! Есть свежий торт."],
	"Laundry": ["Здравствуйте! Есть свободные машины.", "Заходите, постираем.", "Добрый день! Сушка слева."],
	"CarWash": ["Здравствуйте! Заезжайте на мойку.", "Помоем до блеска.", "Добрый день! Ворота открыты."],
	"CarShowroom": ["Здравствуйте! Посмотрите новинки.", "Добро пожаловать в салон.", "Добрый день! Выбирайте."],
}
const LOOK := { # цвет стен вида (его меняем) и где кончается передняя стена
	"FoodShop": {wall = [226, 216, 196], front = 21.0},
	"Cafe": {wall = [64, 92, 88], front = 19.0},
	"Laundry": {wall = [82, 168, 164], front = 17.0},
	"CarWash": {wall = [44, 130, 190], front = INF},
	"CarShowroom": {wall = [38, 42, 52], front = 30.0},
}
const PALETTES := [
	{},
	{wall = [186, 96, 76], front = [122, 46, 40]},
	{wall = [82, 112, 168], front = [34, 52, 100]},
	{wall = [204, 160, 78], front = [128, 84, 28]},
	{wall = [128, 100, 160], front = [72, 48, 104]},
	{wall = [96, 148, 92], front = [40, 90, 48]},
]


## подписи новых мест записаны по-узбекски: в узбекской игре как есть, в русской переводим
const UZBEK := {"O'tirish": "Сесть", "Skameyka": "Скамейка", "O'rindiq": "Сиденье", "Kutish zali": "Зал ожидания",
	"Charxpalak kabinasi": "Кабина колеса обозрения", "O'qish": "Читать", "Kursi": "Стул", "Tribuna": "Трибуна",
	"Avliyo Sergiy Radonejskiy ibodatxonasi": "Храм преподобного Сергия Радонежского",
	"Bu yer ibodat joyi. Iltimos, tinchlik saqlang.": "Это место молитвы. Соблюдайте тишину, пожалуйста."}


static func say(text: String) -> String:
	if UZBEK.has(text):
		return text if Words.uz else str(UZBEK[text])
	return Words.t(RU.get(text, text))


static func sign_text(place_kind: String, text: String, title: String) -> String:
	if title != "" and text == TITLE.get(place_kind, ""):
		return title
	return say(text)


## новый цвет наружной детали [r,g,b] или [], если оставить как есть
static func paint(place_kind: String, palette: int, group: String, rgb: Array, z: float, look: String) -> Array:
	if not LOOK.has(place_kind):
		return []
	var style: Dictionary = LOOK[place_kind]
	var colors: Dictionary = PALETTES[posmod(palette - 1, PALETTES.size())]
	if not colors.has("wall") or look == "g" or look == "n" or (group != "Room" and group != "Roof"):
		return []
	var wall: Array = style.wall
	if int(rgb[0]) == wall[0] and int(rgb[1]) == wall[1] and int(rgb[2]) == wall[2]:
		return colors.wall
	if z > float(style.front) + 1 and int(rgb[0]) + int(rgb[1]) + int(rgb[2]) < 600:
		return colors.front
	return []
