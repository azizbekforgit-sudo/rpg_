extends RefCounted
## Слова экрана по-русски и по-узбекски. В коде пишем русские, t() и f() переводят, если в настройках узбекский.
## keys(): {gas} и другие метки превращаются в клавиши или кнопки телефона, смотря чем играют. Таблица кнопок: keys.gd.

static var uz := false ## ставит menu.gd из настроек

const UZ := {
	# план 22: просьбы соседей и недостающие
	"Этот товар из другого магазина. Плати там.": "Bu mahsulot boshqa do'kondan. O'sha yerda to'lang.",
	"Миссия пройдена": "Missiya bajarildi",
	"сесть в такси": "taksiga o'tirish",
	"Остановись, чтобы выйти": "Chiqish uchun to'xtang",
	"Поставить машину на колёса": "Mashinani g'ildirakka qo'yish",
	"Перевернуть машину": "Mashinani o'nglash",
	"пассажиром": "yo'lovchi bo'lib",
	"выйти, на ходу держать: прыжок": "chiqish, yurayotganda ushlab turing: sakrash",
	"согласиться: миссия, заказ": "rozilik: missiya, buyurtma",
	"достать или убрать оружие": "qurolni olish yoki yashirish",
	"перезарядить": "qayta o'qlash",
	"стрелять": "otish",
	"прицелиться": "nishonga olish",
	"Оружие": "Qurol",
	"Новая игра": "Yangi o'yin",
	"Точно? Прогресс отложится в отдельный файл": "Aniqmi? Yutuqlar alohida faylga olib qo'yiladi",
	"Точно? Миссию придётся начать заново": "Aniqmi? Missiyani boshidan boshlashga to'g'ri keladi",
	"Точно? Игра сохранится": "Aniqmi? O'yin saqlanadi",
	"Точно? Этап миссии начнётся сначала": "Aniqmi? Missiya bosqichi boshidan boshlanadi",
	"Продолжаем с начала этапа": "Bosqich boshidan davom etamiz",
	"Не удалось начать заново": "Qaytadan boshlab bo'lmadi",
	"взять посылку (%s)": "posilkani olish (%s)",
	"РЯДОМ": "YONGA",
	"ОК": "OK",
	"пауза, назад, пропустить ролик": "pauza, orqaga, rolikni o'tkazib yuborish",
	"держать: отказаться от задачи, без задачи уйти со смены": "ushlab turing: vazifadan voz kechish, vazifa bo'lmasa smenadan ketish",
	"Работа": "Ish",
	"Заказ доставлен: +%s сум (было %d)": "Buyurtma yetkazildi: +%s so'm (oldin %d)",
	"Заказ доставлен: +%s сум": "Buyurtma yetkazildi: +%s so'm",
	"Курьер": "Kuryer",
	"Попросить прокатиться": "Uchib ko'rishni so'rash",
	"до %s": "%s gacha",
	"удержано %d %%": "%d %% ushlab qolindi",
	"Пассажир вышел и не заплатил": "Yo'lovchi tushib, pul to'lamadi",
	"Вы сбили пассажира": "Yo'lovchini urib yubordingiz",
	"Ты сбил пассажира": "Yo'lovchini urib yubording",
	"Остановись: пассажир хочет выйти": "To'xtang: yo'lovchi tushmoqchi",
	"Почини машину: заказов не будет": "Mashinani tuzating: buyurtma bo'lmaydi",
	"Сядь в такси, чтобы принять": "Qabul qilish uchun taksiga o'tiring",
	"Остановись рядом с ним": "Uning yonida to'xtang",
	"Остановись рядом: %s посадить, %s не брать": "Yonida to'xtang: %s olish, %s olmaslik",
	"Поездка сорвана: вы пострадали": "Safar barbod: siz jarohatlandingiz",
	"Поездка сорвана: вас задержали": "Safar barbod: sizni ushlashdi",
	"Поездка сорвана: ты пострадал": "Safar barbod: jarohatlanding",
	"Поездка сорвана: тебя задержали": "Safar barbod: seni ushlashdi",
	"На смене такси закрыто": "Smena paytida taksi yopiq",
	"Сначала довези человека": "Avval odamni yetkazib qo'ying",
	"заказы такси ×%s": "taksi buyurtmalari ×%s",
	"Наличные %s · Уровень %d": "Naqd %s · %d-daraja",
	"%s · с уровня %d": "%s · %d-darajadan",
	"Камера: скоро": "Kamera: tez orada",
	"Камера (скоро)": "Kamera (tez orada)",
	"Алло, Азиз! Я сейчас занят, наберу вечером.": "Allo, Aziz! Hozir bandman, kechqurun qo'ng'iroq qilaman.",
	"Привет! Всё нормально. Как такси?": "Salom! Hammasi joyida. Taksi qalay?",
	"Слушаю! Заезжай как-нибудь, посидим.": "Eshitaman! Bir kuni kelgin, o'tiramiz.",
	"Не на линии: заказы не приходят": "Liniyada emassiz: buyurtma kelmaydi",
	"Оценка %s ★": "Baho %s ★",
	"Уровень %d из 10!": "Daraja: 10 dan %d!",
	"Уровень %d из 10": "Daraja: 10 dan %d",
	"Миссия «%s»: с уровня %d": "«%s» missiyasi: %d-darajadan",
	"Дороги туда нет, держи направление": "U yerga yo'l yo'q, yo'nalishni ushlang",
	"купить %s · %s сум": "sotib olish: %s · %s so'm",
	"Все спасены": "Hamma qutqarildi",
	" (по телефону)": " (telefonda)",
	"%s: %s сум": "%s: %s so'm",
	"Твоё такси ждёт там, где ты его оставил": "Taksingiz qoldirgan joyingizda kutyapti",
	"Вернись к такси: ждём %d с": "Taksiga qayting: %d soniya kutamiz",
	"Розыск: %s": "Qidiruv: %s",
	"Здесь с оружием нельзя": "Bu yerga qurol bilan mumkin emas",
	"Ты на месте": "Yetib kelding",
	"Тебя вырубили": "Seni hushsizlantirishdi",
	"Ты сильно ушибся": "Qattiq lat yeding",
	"Тебя поймали": "Seni ushlashdi",
	"Тебя обогнали": "Sendan o'zib ketishdi",
	"Заказ сорван: ты не дошёл": "Buyurtma barbod: yetib bormading",
	"Заказ сорван: тебя задержали": "Buyurtma barbod: seni ushlashdi",
	"Заказ снят: ты слишком быстро переместился": "Buyurtma bekor: juda tez ko'chding",
	"Нажми ещё раз, чтобы купить дом": "Uyni sotib olish uchun yana bos",
	"Дом твой. Здесь можно отдыхать и просыпаться после больницы": "Uy seniki. Bu yerda dam olish va kasalxonadan keyin uyg'onish mumkin",
	"Ты не голоден": "Och emassan",
	"Ты отдохнул": "Dam olding",
	"уже твоя": "allaqachon seniki",
	"%s. Дорога занята, выкати её на странице «Гараж»": "%s. Yo'l band, uni «Garaj» sahifasidan olib chiq",
	"Корзина пустая. Сначала возьми товар.": "Savat bo'sh. Avval mahsulot oling.",
	"Ещё стирает. Подожди.": "Hali yuvyapti. Kuting.",
	"Ремонт %s сум. Не нужно: выезжай назад.": "Ta'mirlash %s so'm. Kerak bo'lmasa: orqaga chiqing.",
	"Попросить": "So'rash", "Мальчик": "Bola", "Девочка": "Qizaloq",
	# случаи на улице (scripts/life)
	"Знакомому дешевле": "Tanishga arzonroq",
	"Помочь": "Yordam berish", "Проехать мимо": "O'tib ketish", "Пройти мимо": "O'tib ketish", "Поторговаться": "Savdolashish", "Подвезти": "Olib borib qo'yish", "Подойти": "Yaqinlashish", "Толкнуть": "Itarish", "Взять на трос": "Arqonga olish",
	"Не вышло": "Bo'lmadi", "Вы": "Siz", "сум": "so'm", "км/ч": "km/soat", "м": "m", "ФАРЫ": "CHIROQ", "ПОЙМАЛИ": "QO'LGA TUSHDINGIZ",
	"Следующая миссия: %s": "Keyingi missiya: %s", "Следующая миссия": "Keyingi missiya", "Миссия. ": "Missiya. ", "Глава 1. ": "1-bob. ",
	"Сядь в жёлтое такси: подойди и нажми %s": "Sariq taksiga o'tiring: yaqin borib %s bosing",
	"Садись в своё такси": "Taksingizga o'tiring", "Вернись в машину": "Mashinaga qayting",
	"Въезжай в жёлтый кружок и остановись": "Sariq doiraga kirib to'xtang",
	"Сейчас повторим этот этап": "Hozir shu bosqichni takrorlaymiz",
	"Радио": "Radio", "РАДИО": "RADIO", "радио": "radio", "Радио выключено": "Radio o'chiq", "Музыка": "Musiqa",
	"Голоса": "Ovozlar", "Машины": "Mashinalar", "Остальное": "Qolgan tovushlar",
	"Прямо": "To'g'ri", "Налево": "Chapga", "Направо": "O'ngga", "Развернись": "Orqaga buriling", "Цель рядом": "Manzil yaqin",
	"через %d м": "%d m dan keyin", "до цели %s": "manzilgacha %s", "%d м": "%d m", "%.1f км": "%.1f km",
	"Продолжение следует": "Davomi bor",
	"Левее": "Chaproq", "Правее": "O'ngroq", "Вы на месте": "Yetib keldingiz", "Убрать точку": "Nuqtani olib tashlash", "%s, около %d мин": "%s, taxminan %d daqiqa",
	"Обычный заказ": "Oddiy buyurtma", "Опаздывает": "Kechikyapti", "Туристы": "Sayyohlar", "Осторожно, укачивает": "Ehtiyot, ko'ngli aynib turibdi", "За той машиной": "Anavi mashina ortidan",
	"Забрать: %s": "Olib ketish: %s", "Везти: %s, %s": "Yetkazish: %s, %s", "%s взять, %s отказаться": "%s olish, %s rad etish",
	"Не упусти чужую машину": "Anavi mashinani yo'qotmang", "Остановись и высади пассажира": "To'xtang va yo'lovchini tushiring", "Без оплаты": "To'lovsiz", "В машине нет места": "Mashinada joy yo'q", "Дослушай радио": "Radioni oxirigacha tinglang",
	"Рейтинг %d из 10!": "Reyting: 10 dan %d!", "Рейтинг %d из 10": "Reyting: 10 dan %d", "до следующего %d": "keyingisigacha %d", "Открыто": "Ochildi",
	"заказы «%s»": "«%s» buyurtmalari", "миссия «%s»": "«%s» missiyasi", "новая машина в автосалоне": "avtosalonda yangi mashina", "Миссия «%s»: с рейтинга %d": "«%s» missiyasi: %d-reytingdan",
	"Адрес на карте": "Xaritadagi manzil", "Жилой дом": "Turar joy", "Подъезд": "Yo'lak", "Киоск": "Do'koncha", "Остановка": "Bekat", "Стоянка такси": "Taksi bekati", "Памятник": "Haykal", "Спортплощадка": "Sport maydoni",
	"Сейчас нельзя": "Hozir mumkin emas", "Сначала закончи доставку": "Avval yetkazib berishni tugating", "Для такси нужна своя машина": "Taksi uchun o'z mashinangiz kerak",
	"Ты на линии: жди заказ": "Liniyadasiz: buyurtmani kuting", "Работа такси закончена": "Taksi ishi tugadi",
	"Заказ принят: %s сум": "Buyurtma olindi: %s so'm", "Заказ доставлен: +%d сум": "Buyurtma yetkazildi: +%d so'm", "Заказ опоздал": "Buyurtma kechikdi",
	"Заказ сорван: вы не дошли": "Buyurtma barbod: yetib bormadingiz", "Заказ сорван: вас задержали": "Buyurtma barbod: sizni ushlashdi",
	"Заказ снят: началась глава": "Buyurtma bekor: bob boshlandi", "Заказ снят: вы слишком быстро переместились": "Buyurtma bekor: juda tez ko'chdingiz",
	"Заказ отменён": "Buyurtma bekor qilindi", "Нажми ещё раз, чтобы отменить заказ": "Bekor qilish uchun yana bosing", "Следующий заказ взят": "Keyingi buyurtma olindi",
	"Пассажир выходит": "Yo'lovchi tushyapti", "Подъезжай ближе, осталось %d м": "Yaqinroq keling, %d m qoldi", "Пассажир убежал, не заплатив": "Yo'lovchi pul bermay qochdi", "Пассажир не дождался": "Yo'lovchi kutmadi", "Пассажир ушёл": "Yo'lovchi ketib qoldi", "Пассажир не сел": "Yo'lovchi o'tirmadi",
	"Заказ взял другой водитель": "Buyurtmani boshqa haydovchi oldi", "Далеко, хорошая цена": "Uzoq, yaxshi narx",
	"Звонит %s": "%s qo'ng'iroq qilyapti", "%s ответить, %s сбросить": "%s javob berish, %s rad etish", "ОТВЕТ": "JAVOB", "СБРОС": "RAD", "Пропущенный звонок: %s": "Javobsiz qo'ng'iroq: %s",
	"Знакомый": "Tanish", "Постоянный клиент": "Doimiy mijoz", "Друг": "Do'st",
	"%s сохранил твой номер": "%s raqamingizni saqlab qo'ydi", "%s сохранила твой номер": "%s raqamingizni saqlab qo'ydi",
	"%s теперь постоянный клиент: платит на 15 %% больше": "%s endi doimiy mijoz: 15 %% ko'proq to'laydi",
	"%s теперь друг: платит на 30 %% больше": "%s endi do'st: 30 %% ko'proq to'laydi",
	"%s больше не позвонит": "%s boshqa qo'ng'iroq qilmaydi", "Клиенты": "Mijozlar", "Ловит такси": "Taksi to'xtatyapti", "Остановись рядом, %s не брать": "Yonida to'xtang, %s olmaslik",
	"Карта": "Xarita", "Ответить": "Javob berish", "Сбросить": "Rad etish",
	"Пока никого. Довези пассажира на пять звёзд, и он сохранит твой номер": "Hali hech kim yo'q. Yo'lovchini besh yulduzga yetkazing, u raqamingizni saqlab qo'yadi",
	"Подарок от %s: %s сум": "%s sizga sovg'a qildi: %s so'm",
	"Оценка %d из 5": "Baho: 5 dan %d", "Оценка %d": "Baho %d", "чаевые %d %%": "choychaqa %d %%", "серия x%s": "seriya x%s", "опаздываем": "kechikyapmiz",
	"Такси: жду заказ": "Taksi: buyurtma kutyapman", "Такси: сядь в свою машину": "Taksi: o'z mashinangizga o'tiring", "Пассажир ждёт %s": "Yo'lovchi kutmoqda %s",
	"Забери пассажира и остановись рядом": "Yo'lovchini oling: yonida to'xtang", "Подожди, пассажир садится": "Kuting, yo'lovchi o'tiryapti", "Отвези пассажира: %s": "Yo'lovchini eltib qo'ying: %s", "Езжай за той машиной": "Anavi mashina ortidan yuring",
	"такси: на линию, взять": "taksi: liniyaga, olish", "такси: отказ, отмена": "taksi: rad etish, bekor", "карта": "xarita",
	"ОРУЖИЕ": "QUROL", "ОГОНЬ": "OTISH", "ПРИЦЕЛ": "NISHON", "ЗАРЯД": "O'QLASH",
	"ТАКСИ": "TAKSI", "ВЗЯТЬ": "OLISH", "НЕТ": "YO'Q", "ХВАТИТ": "BO'LDI", "ОТМЕНА": "BEKOR",
	"Твоё такси": "Taksingiz", "Твоя машина": "Mashinangiz", "Красная машина": "Qizil mashina", "Чёрная машина": "Qora mashina", "Чёрная 1": "Qora 1", "Чёрная 2": "Qora 2", "ПЛОВ": "OSH",
	"Машина разбита": "Mashina ishdan chiqdi", "Вас вырубили": "Sizni yiqitishdi", "Вы сильно ушиблись": "Qattiq lat yedingiz", "Вас поймали": "Sizni tutishdi", "Время вышло": "Vaqt tugadi",
	"Упустили": "Qochirib yubordingiz", "Плов пролился": "Osh to'kildi", "Вас обогнали": "Sizdan o'tib ketishdi",
	"Начать миссию «%s»?": "«%s» missiyasini boshlash kerakmi?", "%s: да": "%s: ha", "Начать сюжет": "Hikoyani boshlash", "начать сюжет заново": "hikoyani qaytadan boshlash", "помочь (%s)": "yordam berish (%s)", "помочь ещё раз (%s)": "yana yordam berish (%s)",
	"вывести из дома": "uydan olib chiqish", "взять кота": "mushukni olish", "Сначала потуши огонь рядом": "Avval yondagi olovni o'chiring", "Сначала выведи людей": "Avval odamlarni olib chiqing",
	"ВПЕРЁД!": "OLG'A!", "Круг %d из %d · место %d": "%d-aylana, jami %d · o'rin %d",
	"До конца смены %s": "Smena oxirigacha %s", "Смена кончилась, но едем!": "Smena tugadi, lekin ketdik!",
	"Держи {water}: вода": "{water} bosib turing: suv", "Держи {water}: огнетушитель": "{water} bosib turing: o't o'chirgich",
	"Вернись в пожарную машину: огонь снаружи": "O't o'chirish mashinasiga qayting: olov tashqarida", "Подъедь ближе к дому": "Uyga yaqinroq boring",
	"Туши дом из пушки: осталось %d": "Uyni suv bilan o'chiring: %d ta qoldi", "Выйди из машины и зайди в дом": "Mashinadan tushib, uyga kiring",
	"Отведи в сад, подальше от огня": "Bog'ga, olovdan uzoqroqqa olib boring", "Туши огонь в комнатах: осталось %d": "Xonalardagi olovni o'chiring: %d ta qoldi",
	"Выведи людей: {take} рядом с человеком": "Odamlarni olib chiqing: yonida {take}", "Остался кот!": "Mushuk qoldi!",
	"Время %d:%02d · огонь %d · вывел %d из 4": "Vaqt %d:%02d · olov %d · qutqarildi %d/4",
	"Пропустить": "O'tkazib yuborish", "Сесть за руль": "Rulga o'tirish", "Угнать": "Olib qochish", "Сначала уйди от полиции": "Avval politsiyadan qoching", "взять заказ": "buyurtma olish",
	"газ / тормоз и назад": "gaz / tormoz va orqaga", "руль": "rul", "стоп, с поворотом занос": "to'xtash, burilishda drift", "сильный тормоз": "kuchli tormoz", "занос": "drift", "нитро": "nitro", "прыжок": "sakrash", "крыша": "tom", "сирена": "sirena", "гудок": "signal",
	"удар, держать: сильный": "zarba, bosib turing: kuchli", "блок": "himoya", "уклон": "chetga", "камера: 1-е / 3-е лицо": "kamera", "взгляд назад": "orqaga qarash",
	"выйти": "chiqish", "фары": "chiroqlar", "на колёса": "g'ildirakka turg'izish", "скрыть подсказки": "yordamni yashirish", "Пробел": "Probel",
	"ГАЗ": "GAZ", "ТОРМ": "TORMOZ", "СТОП": "TO'XTA", "стоп": "to'xtash", "КАМЕРА": "KAMERA", "ВЫЙТИ": "CHIQISH", "НИТРО": "NITRO", "ЗАНОС": "DRIFT", "ПРЫЖОК": "SAKRASH", "КРЫША": "TOM", "СИРЕНА": "SIRENA",
	"НА КОЛЁСА": "TURG'IZ", "НА ДОРОГУ": "YO'LGA", "Застрял? Держи: вернёт на дорогу": "Tiqilib qoldingmi? Bosib tur: yo'lga qaytaradi", "Сначала уйди от погони": "Avval quvg'indan qutul", "Дорога занята, попробуй ещё раз": "Yo'l band, yana urinib ko'r", "УДАР": "ZARBA", "УКЛОН": "CHETGA", "БЛОК": "BLOK", "ГОВОРИТЬ": "GAPLASH", "БЕГ": "YUGUR", "ВОДА": "SUV", "НАЧАТЬ": "BOSHLA", "ЗАБРАТЬ": "OLISH", "ЗАКАЗ": "BUYURTMA", "СЕСТЬ": "O'TIR",
	"телефон": "telefon", "ТЕЛ": "TEL", "Телефон": "Telefon", "Контакты": "Kontaktlar", "Камера": "Kamera", "Мама": "Oyim", "Папа": "Dadam", "Мелкий": "Ukam", "Друзья": "Do'stlar", "Гудки…": "Chaqirilyapti…", "Разговор": "Suhbat", "Не отвечает": "Javob bermayapti", "Отбой": "Tugatish", "Позвонить": "Qo'ng'iroq qilish", "Обновление скоро, ждите! Есть идеи? Пишите в Instagram: navoiy.rpg": "Yangilanish tez orada, kuting! G'oyangiz bormi? Instagramga yozing: navoiy.rpg", "Камера не работает. Вчера вы разбили телефон": "Kamera ishlamayapti. Kecha telefoningizni sindirib qo'ydingiz", "Заказы": "Buyurtmalar", "Профиль": "Profil", "На линии": "Liniyaga chiqish", "Не на линии: заказы приходят редко": "Liniyada emassiz: buyurtma kam keladi", "Уйти с линии": "Liniyadan chiqish", "Отменить заказ": "Buyurtmani bekor qilish", "Откуда: %s": "Qayerdan: %s", "Куда: %s": "Qayerga: %s", "Взять": "Olish", "Отказаться": "Rad etish", "Сейчас заказа нет": "Hozir buyurtma yo'q", "Азиз": "Aziz", "Пока нет оценок": "Hali baho yo'q", "Поездок: %d": "Safarlar: %d", "Заработано: %s сум": "Ishlab topildi: %s so'm", "Пассажир": "Yo'lovchi", "Везём: %s": "Olib ketyapmiz: %s", "Новый заказ, %s": "Yangi buyurtma, %s",
	"СПРИНТ": "SPRINT", "ЗВОНОК": "JIRING", "ГУДОК": "SIGNAL", "СЛЕЗТЬ": "TUSH", "ОТДЫХ": "DAM", "спринт": "sprint", "звонок": "qo'ng'iroq", "слезть": "tushish", "крутить педали / тормоз": "pedal / tormoz", "толкаться / тормоз": "depsinish / tormoz",
	"Вертолёт": "Vertolyot", "Сначала закончи миссию": "Avval missiyani tugating", "Сначала приземлись: держи %s": "Avval qo'ning: %s ni bosib turing",
	"вперёд / тормоз и назад": "oldinga / tormoz va orqaga", "поворот": "burilish", "вверх, держать": "yuqoriga, bosib turing", "вниз, держать": "pastga, bosib turing",
	"камера: снаружи / из кабины": "kamera: tashqaridan / kabinadan", "прожектор": "projektor", "выйти на земле": "yerda chiqish",
	"ВВЕРХ": "YUQORI", "ВНИЗ": "PASTGA", "СВЕТ": "CHIROQ", "высота %d м": "balandlik %d m", "винт %d%%": "parrak %d%%",
	"Сесть": "O'tirish", "Велосипед": "Velosiped", "Скутер": "Skuter", "Самокат": "Samokat", "Скейт": "Skeyt",
	"Поздороваться": "Salomlashish", "Познакомиться": "Tanishish", "Бросить: ну, куда?": "Xo'sh, qayoqqa?", "Молчать": "Jim turish", "Поддержать": "Qo'llab-quvvatlash", "Пошутить": "Hazillashish", "Давайте помолчим": "Keling, jim ketaylik", "Пожелать хорошего дня": "Xayrli kun tilash", "Попросить пять звёзд": "Besh yulduz so'rash",
	# меню, пауза, настройки
	"ЕДИНЫЙ ГОРОД · ГЛАВА 1": "YAGONA SHAHAR · 1-BOB", "НАВОИ": "NAVOIY", "Продолжить": "Davom etish", "На место старта": "Boshlang'ich joydan", "Играть": "O'ynash",
	"Точно? Место, где вы вышли, забудется": "Aniqmi? Chiqqan joyingiz unutiladi", "Настройки": "Sozlamalar", "Выход": "Chiqish", "Загружаю Навои": "Navoiy yuklanmoqda",
	"Пауза": "Pauza", "Выйти из миссии": "Missiyadan chiqish", "Выход из игры": "O'yindan chiqish", "Графика": "Grafika", "Язык": "Til",
	"авто": "avto", "низкая": "past", "обычная": "o'rtacha", "красивая": "chiroyli", "Громкость": "Ovoz balandligi", "Чувствительность": "Sezgirlik", "Назад": "Orqaga",
	# магазин и банк
	"МАГАЗИН": "DO'KON", "БАНК": "BANK", "ЗАКРЫТЬ": "YOPISH", "Вода": "Suv", "Чай": "Choy", "Лепёшка": "Non", "Самса": "Somsa", "Плов": "Osh",
	"Положить %s": "Qo'yish: %s", "Снять %s": "Yechish: %s", "всё": "hammasi", "Наличные %s · В банке %s": "Naqd: %s · Bankda: %s", " млн": " mln",
	"Нет такой операции": "Bunday amal yo'q", "Нет такой суммы": "Bunday summa yo'q", "Не хватает денег": "Pul yetmaydi", "Нет такого товара": "Bunday mahsulot yo'q",
	"Магазин далеко": "Do'kon uzoqda", "Вы не голодны": "Qorningiz to'q", "%s куплено": "%s sotib olindi", "Банкомат далеко": "Bankomat uzoqda",
	"Положено %s": "Qo'yildi: %s", "Снято %s": "Yechildi: %s",
	# автосалон и гараж
	"КУПИТЬ": "SOTIB OLISH", "УЛУЧШИТЬ": "YAXSHILASH", "ГАРАЖ": "GARAJ", "Такси": "Taksi",
	"Хэтчбек": "Xetchbek", "Минивэн": "Miniven", "Кроссовер": "Krossover", "Бизнес-седан": "Biznes sedan", "Кабриолет": "Kabriolet", "Семейный джип": "Oilaviy jip",
	"Купе-кроссовер": "Kupe-krossover", "Электромобиль": "Elektromobil", "Купе": "Kupe", "Спорт-седан": "Sport sedan", "Суперкар": "Superkar",
	"Мотор": "Motor", "Тормоза": "Tormozlar", "Шины": "Shinalar", "быстрее разгон": "tezroq tezlanadi", "короче путь до остановки": "qisqaroq tormoz yo'li", "быстрее в повороте": "burilishda tezroq",
	"Белый": "Oq", "Чёрный": "Qora", "Серебро": "Kumushrang", "Красный": "Qizil", "Синий": "Ko'k", "Голубой": "Havorang", "Зелёный": "Yashil", "Жёлтый": "Sariq",
	"Оранжевый": "To'q sariq", "Фиолетовый": "Binafsha", "Бежевый": "Och jigarrang", "Бордовый": "To'q qizil",
	"уже ваша": "allaqachon sizniki", "%s · с рейтинга %d": "%s · %d-reytingdan", "Не хватает %s": "Yana %s kerak", "Сначала закончите миссию": "Avval missiyani tugating",
	"Куплено: %s": "Sotib olindi: %s", "%s. Дорога занята, выкатите её на странице «Гараж»": "%s. Yo'l band, uni «Garaj» sahifasidan chiqaring", "%s. Стоит у входа": "%s. Kirish oldida turibdi",
	"Своей машины нет": "O'z mashinangiz yo'q", "Машина: %s": "Mashina: %s", "Наличные %s · Рейтинг %d": "Naqd: %s · Reyting: %d",
	"%s %d из %d · %s · %s": "%s %d/%d · %s · %s", "готово": "tayyor", "Цвет, %s": "Rang, %s", "Гудок, %s": "Signal, %s", " · стоит": " · o'rnatilgan",
	"%s: ступень %d": "%s: %d-daraja", "Цвет: %s": "Rang: %s", "Гудок: %s": "Signal: %s",
	" · на улице, подогнать к салону": " · ko'chada, salonga olib kelish", " · выкатить": " · chiqarish", "Угнанные машины в гараж не ставят": "Olib qochilgan mashinalar garajga qo'yilmaydi",
	# гудки и багажник
	"Заводской": "Zavodniki", "Звонкий": "Jarangdor", "Двойной": "Qo'shaloq", "Грузовой": "Yuk mashinasiniki", "Теплоход": "Teploxod",
	"Открыть багажник": "Yukxonani ochish", "Закрыть багажник": "Yukxonani yopish", "Открыть капот": "Kapotni ochish", "Закрыть капот": "Kapotni yopish",
	"Открыть борт": "Bortni ochish", "Закрыть борт": "Bortni yopish", "Открыть ящик": "Qutini ochish", "Закрыть ящик": "Qutini yopish",
	# управление и экран
	"Управление": "Boshqaruv", "Полный экран": "To'liq ekran", "да": "ha", "нет": "yo'q", "Кадры в секунду": "Kadr/soniya", "без предела": "cheklovsiz",
	"Пешком": "Piyoda", "В машине": "Mashinada", "Меню": "Menyu", "идти": "yurish", "бег": "yugurish", "сесть, взять, помочь": "o'tirish, olish, yordam", "сесть пассажиром": "yo'lovchi bo'lib o'tirish",
	"поговорить": "gaplashish", "магазин": "do'kon", "банк": "bank", "пауза, назад": "pauza, orqaga", "пропустить": "o'tkazib yuborish",
	# комнаты: вывески, кнопки и реплики (world/room_text.gd, room_use.gd)
	"Стул": "Stul", "Трибуна": "Tribuna", "Заказать": "Buyurtma berish", "Оплатить": "To'lash",
	"Запустить": "Ishga tushirish", "Читать": "O'qish", "Купить": "Sotib olish", "Сделать": "Tayyorlash",
	"Посмотреть": "Ko'rish", "Открыть или закрыть": "Ochish yoki yopish", "Стоп или пуск": "To'xtatish yoki yurgizish", "Кофе": "Qahva",
	"Торт": "Tort", "Сок": "Sharbat", "Полка": "Tokcha", "Фрукты": "Mevalar",
	"Хлеб": "Non", "Касса": "Kassa", "Холодильник": "Muzlatkich", "Табурет": "Kursi",
	"Диван": "Divan", "Скамейка": "Skameyka", "Книги": "Kitoblar", "Стиральная машина": "Kir yuvish mashinasi",
	"Сушилка": "Quritgich", "Мыло": "Sovun", "Дверь": "Eshik", "Круг": "Aylanma supa",
	"Об этой машине": "Shu mashina haqida", "Стойка": "Qabulxona", "Цвета краски": "Bo'yoq ranglari", "Глава первая. Шёл дождь, а кофе был хорош.": "Birinchi bob. Yomg'ir yog'ardi, qahva esa zo'r edi.",
	"Коробка мыла. Пахнет лимоном.": "Bir quti sovun. Limon hidi keladi.", "Наша гордость. Каждую линию рисовали руками.": "Bizning faxrimiz. Har bir chizig'i qo'lda chizilgan.", "Её любят: легко водить и легко ставить.": "Buni yaxshi ko'rishadi: haydash ham, qo'yish ham oson.", "Приехала на этой неделе. Сиденья ещё пахнут новым.": "Shu haftada keldi. O'rindiqlari hali yangi hidlaydi.",
	"Добро пожаловать! Какая машина нравится?": "Xush kelibsiz! Qaysi mashina yoqdi?", "Двенадцать цветов. Фиолетовая быстрее на секунду. Наверное.": "O'n ikki xil rang. Binafshasi bir soniya tezroq. Balki.", "Горячий кофе!": "Issiq qahva!", "Свежий, холодный!": "Yangi, muzdek!",
	"Вкусно! Ещё один?": "Mazali! Yana bitta?", "С НОВЫМ ГОДОМ!": "YANGI YILINGIZ BILAN!", "НАВОИ  2027": "NAVOIY  2027", "ДО 2027": "2027 GACHA",
	"СКОРО ПРАЗДНИК": "BAYRAM YAQIN", "ГОРЯЧИЙ ЧАЙ": "ISSIQ CHOY", "СЛАДОСТИ": "SHIRINLIKLAR", "Открыть": "Ochish",
	"Подарок": "Sovg'a", "Поговорить": "Gaplashish", "Корбобо": "Qorbobo", "Коркиз": "Qorqiz",
	"Погладить": "Silash", "Верблюд": "Tuya", "Снеговик": "Qorbola", "Горячий чай": "Issiq choy",
	"Новвот": "Novvot", "С Новым годом! Хорошо себя вели в этом году?": "Yangi yilingiz bilan! Bu yil o'zingizni yaxshi tutdingizmi?", "Здравствуйте! Как вам наша ёлка?": "Assalomu alaykum! Archamiz yoqdimi?", "Верблюд фыркает: он пришёл из самых Кызылкумов.": "Tuya pishqiradi: u naq Qizilqumdan kelgan.",
	"Столько снега в Навои бывает редко, вот он и гордится.": "Navoiyda bunday qor kam yog'adi, shuning uchun u faxrlanadi.", "Наконец согрелись!": "Nihoyat isindik!", "Хрустит! Как сладко.": "Qars-qurs! Qanday shirin.", "С Новым годом!": "Yangi yil muborak!",
	"МАКАРОНЫ  РИС": "MAKARON  GURUCH", "СВЕЖИЙ\nПРИВОЗ": "YANGI\nMOLLAR", "ЗАКУСКИ": "GAZAKLAR", "КРУПЫ  ЧАЙ": "YORMA  CHOY",
	"ХЛЕБ": "NON", "ФРУКТЫ  И  ОВОЩИ": "MEVA  VA  SABZAVOTLAR", "КОРЗИНЫ": "SAVATLAR", "СЕГОДНЯ": "BUGUN",
	"КОФЕ  15 000\nСОК  15 000": "QAHVA  15 000\nSHARBAT  15 000", "ТОРТ  30 000": "TORT  30 000", "СУШКА": "QURITISH", "СТИРКА И СУШКА": "YUVISH VA QURITISH",
	"МЫЛО": "SOVUN", "НАПИТКИ": "ICHIMLIKLAR", "1  БЕЛЬЁ\n2  МЫЛО\n3  ПУСК": "1  KIR\n2  SOVUN\n3  START", "ДО ВСТРЕЧИ!": "KO'RISHGUNCHA!",
	"1  ПЕНА": "1  KO'PIK", "2  ЩЁТКИ": "2  CHO'TKALAR", "3  ОПОЛАСКИВАНИЕ": "3  CHAYISH", "4  СУШКА": "4  QURITISH",
	"ЕДЬТЕ\nТИХО": "SEKIN\nYURING", "ОФИС": "OFIS", "ЗВЕЗДА\nСАЛОНА": "SALON\nYULDUZI", "ХИТ\nПРОДАЖ": "ENG KO'P\nSOTILGAN",
	"НОВИНКА": "YANGILIK", "ДОБРО ПОЖАЛОВАТЬ": "XUSH KELIBSIZ", "МЕСТО\nСБОРА": "YIG'ILISH\nJOYI", "ВИЛЛА  НАВРУЗ": "VILLA  NAVRUZ",
	"ВЫБЕРИТЕ МАШИНУ": "MASHINA TANLANG", "КОЛЁСА": "G'ILDIRAKLAR", "ВЫБЕРИТЕ ЦВЕТ": "RANG TANLANG", "Здравствуйте! Всё свежее.": "Assalomu alaykum! Hammasi yangi.",
	"Заходите, берите корзину.": "Kiring, savat oling.", "Добрый день! Касса здесь.": "Xayrli kun! Kassa shu yerda.", "Здравствуйте! Кофе горячий.": "Assalomu alaykum! Qahva issiq.", "Добро пожаловать, садитесь.": "Xush kelibsiz, o'tiring.",
	"Добрый день! Есть свежий торт.": "Xayrli kun! Yangi tort bor.", "Здравствуйте! Есть свободные машины.": "Assalomu alaykum! Bo'sh mashinalar bor.", "Заходите, постираем.": "Kiring, yuvib beramiz.", "Добрый день! Сушка слева.": "Xayrli kun! Quritgich chapda.",
	"Здравствуйте! Заезжайте на мойку.": "Assalomu alaykum! Yuvishga kiring.", "Помоем до блеска.": "Yaltiratib yuvamiz.", "Добрый день! Ворота открыты.": "Xayrli kun! Darvoza ochiq.", "Здравствуйте! Посмотрите новинки.": "Assalomu alaykum! Yangiliklarni ko'ring.",
	"Добро пожаловать в салон.": "Salonimizga xush kelibsiz.", "Добрый день! Выбирайте.": "Xayrli kun! Tanlang.", "Встать": "Turish", "Купить машину": "Mashina sotib olish",
	"Улучшить и покрасить": "Yaxshilash va bo'yash", "Мой гараж": "Mening garajim", "Бенгальский огонь! Здоровья вашей семье.": "Bengal olovi! Oilangizga sog'lik.", "Не хватает денег: %s сум.": "Pul yetmaydi: %s so'm.",
	"%s, %s сум. Пожалуйста!": "%s, %s so'm. Marhamat!", "В корзине: %d": "Savatda: %d", "Корзина пустая. Сначала возьмите товар.": "Savat bo'sh. Avval mahsulot oling.", "С вас %s сум. Спасибо, заходите ещё!": "Hisob: %s so'm. Rahmat, yana keling!",
	"Не хватает денег: нужно %s сум.": "Pul yetmaydi: %s so'm kerak.", "Ещё стирает. Подождите.": "Hali yuvyapti. Kuting.", "Запустил. 12 секунд.": "Ishga tushdi. 12 soniya.", "Готово: тёплое и чистое.": "Tayyor: issiq va toza.",
	"Ремонт %s сум. Не нужно: выезжайте назад.": "Ta'mir %s so'm. Kerak bo'lmasa, orqaga chiqing.", "Машина чистая!": "Mashina toza!", "Чисто и починено. %s сум.": "Tozalandi va tuzatildi. %s so'm.", "Помыли бесплатно. Ремонт: %s сум.": "Bepul yuvildi. Ta'mir: %s so'm.",
	"все кнопки": "barcha tugmalar", "В мирных не стреляем": "Tinch aholiga o'q uzmaymiz",
}
## причина провала -> [что попробовать, по-узбекски]
const TIPS := {
	"car_destroyed": ["Бей бортом и не бейся о стены. Чёрный дым: машина на пределе, уезжай", "Yon tomon bilan uring, devorga urilmang. Qora tutun: mashina tugayapti, qoching"],
	"knocked_out": ["Держи {block}: блок. Отходи, когда бьют двое", "{block} bosib turing: himoya. Ikkitasi ursa, chekining"],
	"hurt": ["Здоровье само растёт до половины, еда из магазина лечит дальше", "Sog'liq yarmigacha o'zi tiklanadi, qolganini do'kondagi ovqat davolaydi"],
	"busted": ["Не останавливайся рядом с полицией. Заезжай во двор: метка «Д»", "Politsiya yonida to'xtamang. «Д» belgili hovliga kiring"],
	"time": ["Езжай по линии на карте, не сворачивай", "Xaritadagi chiziq bo'ylab yuring"],
	"time_chase": ["Тарань красную сзади и в бок: каждый сильный удар укорачивает её полоску", "Qizil mashinani orqadan va yondan uring: har kuchli zarba chizig'ini qisqartiradi"],
	"time_firefight": ["Сначала туши снаружи из машины, потом сразу в дом: людей можно вести вместе", "Avval mashinadan tashqarini o'chiring, keyin uyga kiring: odamlarni birga olib chiqsa bo'ladi"],
	"knocked_out_firefight": ["Не подходи к огню ближе 2 метров, туши издалека", "Olovga 2 metrdan yaqin bormang, uzoqdan o'chiring"],
	"target_lost": ["Держись ближе 200 м: смотри на стрелку сверху", "200 metrdan uzoqlashmang: tepadagi strelkaga qarang"],
	"cargo_lost": ["Тормози заранее, поворачивай мягко", "Oldindan tormoz bering, yumshoq buriling"],
	"race_lost": ["Тормози до поворота, а не в нём", "Burilishdan oldin tormoz bering"],
}
const KEYS_UZ := {"A и D": "A va D", "джойстик": "joystik", "ЛКМ": "sichqoncha chap tugmasi", "ПКМ": "sichqoncha o'ng tugmasi", "Пробел": "probel"}


static func t(text: String) -> String:
	if not uz or text == "":
		return text
	if UZ.has(text):
		return UZ[text]
	for part: String in ["Сесть за руль", "Угнать", "взять заказ"]: # подсказки других систем: перевод куска
		if text.contains(part):
			return text.replace(part, UZ[part])
	return text


static func f(text: String, args: Array) -> String:
	return t(text) % args


## поле данных этапа: goal или goal_uz
static func of(from: Dictionary, key: String) -> String:
	return str(from.get(key + "_uz" if uz and from.has(key + "_uz") else key, ""))


static func keys(text: String, phone: bool) -> String:
	for key: String in Keys.TAGS:
		var tag: Array = Keys.TAGS[key]
		var name_: String = tag[2] if phone else Keys.labels(tag[0], tag[1])
		if uz:
			name_ = KEYS_UZ.get(name_, t(name_))
		text = text.replace("{%s}" % key, name_)
	return text


static func tip(reason: String, stage := "") -> String:
	return TIPS.get(reason + "_" + stage, TIPS.get(reason, ["", ""]))[1 if uz else 0]


static func far(metres: float) -> String:
	return f("%.1f км", [metres / 1000.0]).replace(".", ",") if metres >= 1000.0 else f("%d м", [int(metres / 10.0) * 10 if metres > 50.0 else int(metres)])
