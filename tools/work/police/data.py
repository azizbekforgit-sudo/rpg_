#!/usr/bin/env python3
"""Собирает assets/data/work/police.json: места, плата, все реплики. Правь здесь, потом: python tools/work/police/data.py
Заодно проверяет, что у точек пешеходов есть место, а каждый ключ реплики из scripts/work/police записан."""
import json, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/work/police"))
OUT = ROOT / "assets/data/work/police.json"

# ---------- места, м ----------
DEBTOR = [
    dict(id="v1", at=[-374.6, 1122.2], yaw=-1.95, look="man_40", mode="goes"),
    dict(id="v2", at=[-360.2, 830.3], yaw=-1.95, look="man_60", mode="argues"),
    dict(id="v3", at=[-569.7, 1200.6], yaw=0.5, look="man_20", mode="runs"),
    dict(id="v4", at=[-212.5, 947.3], yaw=1.2, look="man_40", mode="argues"),
    dict(id="v5", at=[-230.0, 1271.8], yaw=-0.37, look="man_20", mode="runs"),
]
SHOP = [
    dict(id="v1", at=[312.0, 124.1], out=[-0.36, -0.93], gang=3, seller="man_40"),
    dict(id="v2", at=[262.0, 423.9], out=[-0.96, 0.30], gang=3, seller="man_60"),
    dict(id="v3", at=[1254.3, -56.4], out=[-0.30, 0.96], gang=4, seller="man_40"),
    dict(id="v4", at=[686.4, 1354.6], out=[0.38, 0.92], gang=4, seller="man_60"),
]
CHASE = [
    dict(id="v1", kind="coupe", color="#8c1c1f", look="man_20", loop=[[11.5, 689.9], [83.9, 876.9], [95.9, 1038.1], [18.9, 1144.4], [37.4, 1324.1], [155.0, 1285.0], [288.8, 1164.1], [462.8, 1097.9], [429.9, 926.9], [352.4, 728.8], [277.3, 531.1], [132.5, 530.9], [-17.9, 612.7]]),
    dict(id="v2", kind="sport_sedan", color="#22262b", look="man_40", loop=[[-671.2, 433.9], [-725.5, 260.0], [-571.8, 170.1], [-387.3, 99.8], [-215.4, 33.2], [-42.5, -34.4], [69.0, 27.6], [140.1, 211.5], [211.2, 395.4], [165.1, 518.5], [-7.1, 586.1], [-192.0, 655.6], [-394.0, 732.6], [-546.8, 757.1], [-622.4, 561.8]]),
    dict(id="v3", kind="gentra", color="#d9dcdf", look="man_20", loop=[[-254.9, 41.3], [-424.0, 105.6], [-612.3, 178.0], [-740.4, 273.6], [-672.6, 452.8], [-594.7, 653.2], [-488.3, 768.7], [-299.5, 696.5], [-114.7, 626.8], [65.4, 556.9], [252.9, 484.9], [195.8, 317.5], [123.1, 131.7], [52.4, -51.2], [-113.3, -15.4]]),
    dict(id="v4", kind="krossover", color="#1f3557", look="man_40", loop=[[811.0, 964.3], [621.7, 1038.4], [498.8, 1140.9], [583.2, 1329.8], [739.2, 1445.2], [918.5, 1546.4], [1087.6, 1636.1], [1241.4, 1522.3], [1413.8, 1452.7], [1581.2, 1387.2], [1697.7, 1247.7], [1604.9, 1123.3], [1450.7, 1015.3], [1291.6, 905.7], [1117.2, 844.5], [947.1, 910.1]]),
]
RADAR = [
    {"id": "v1", "at": [-297.7, 701.3], "from": [-542.9, 789.9], "to": [-95.4, 619.6]},
    {"id": "v2", "at": [123.7, 992.2], "from": [44.2, 775.8], "to": [206.7, 1195.8]},
    {"id": "v3", "at": [-39.2, 604.1], "from": [-280.0, 689.1], "to": [181.4, 512.2]},
]
BAZAAR = [
    dict(id="v1", at=[535.0, -311.0], walk=[[504.0, -311.0], [543.0, -331.0], [537.0, -321.0]]),
    dict(id="v2", at=[702.0, 1358.0], walk=[[704.0, 1360.0], [664.0, 1281.0], [690.0, 1360.0]]),
    dict(id="v3", at=[48.0, -152.0], walk=[[50.0, -136.0], [46.0, -148.0], [48.0, -156.0]]),
]
KID = [  # look: люди из people.json с приметной одеждой
    dict(id="v1", right=1, kids=[dict(look="Jaden", at=[-35, -103]), dict(look="Luka", at=[-43, -105]), dict(look="Nico", at=[-25, -97])]),
    dict(id="v2", right=0, kids=[dict(look="Marisol", at=[844, 406]), dict(look="Chloe", at=[856, 402]), dict(look="Mei", at=[842, 412])]),
    dict(id="v3", right=2, kids=[dict(look="Luka", at=[140, 484]), dict(look="Champ Charlie", at=[148, 464]), dict(look="Nico", at=[140, 472])]),
]
ESCORT = [
    dict(id="v1", kind="ambulance", road=[[-473.5, 966.2], [357.3, 1814.0]]),
    dict(id="v2", kind="wedding", road=[[259.1, 482.4], [947.5, 306.3]]),
    dict(id="v3", kind="ambulance", road=[[-267.9, 1317.0], [-5.5, 2160.6]]),
    dict(id="v4", kind="wedding", road=[[-95.4, 619.6], [947.5, 306.3]]),
]


def task(id, first, rank, pay, variants, **more):
    return dict(id=id, script=f"res://scripts/work/police/{id}.gd", first=first, rank=rank, pay=pay, variants=variants, **more)


TASKS = [
    task("debtor", 1, 1, [60000, 90000], DEBTOR, car=True, siren=False),
    task("shop_fight", 2, 1, [80000, 120000], SHOP, car=True),
    task("pursuit", 3, 1, [90000, 150000], CHASE, car=True),
    task("radar", 0, 2, [60000, 90000], RADAR, car=True, siren=False),
    task("pickpocket", 0, 2, [70000, 100000], BAZAAR, car=True, siren=False),
    task("lost_kid", 0, 2, [50000, 70000], KID, siren=False),
    task("escort", 0, 3, [90000, 130000], ESCORT, car=True),
]

# ---------- реплики: ключ: (кто, голос, uz, ru) ----------
B = ("boss", "m3")
SAY = {
    "hire_1": (*B, "Assalomu alaykum, o'rtoq leytenant! Men Botir aka, uchastka boshlig'iman.", "Ассалому алайкум, товарищ лейтенант! Я Ботир-ака, начальник участка."),
    "hire_2": (*B, "Tuman katta, odam kam. Qarzdorlar, o'g'rilar, poygachilar... hammasi bizda.", "Район большой, людей мало. Должники, воры, гонщики... всё наше."),
    "hire_3": (*B, "Forma javonda, mashina hovlida. Odamlarga muloyim bo'l, uka. Omad!", "Форма в шкафу, машина во дворе. С людьми помягче, ука. Удачи!"),
    "again": (*B, "Keldingmi, leytenant? Choy qaynadi, ish ham tayyor.", "Пришёл, лейтенант? Чай вскипел, и работа готова."),
    "bye": (*B, "Rahmat, uka, tuman tinch. Uyga bor, dam ol!", "Спасибо, ука, в районе тихо. Иди домой, отдыхай!"),
    "ban": (*B, "Uka, seni o'zingni qidirishyapti-ku! Formani yech, avval o'sha ishni hal qil.", "Ука, да тебя самого ищут! Снимай форму, сначала это уладь."),
    "busy": (*B, "Avval boshlagan ishingni tugat, leytenant.", "Сначала закончи начатое, лейтенант."),
    "refuse": (*B, "Mayli, bu ishga boshqasini yuboraman.", "Ладно, на это дело отправлю другого."),
    "hint": (*B, "Leytenant, qayerdasan? Xaritaga qara, joyni belgilab qo'yganman.", "Лейтенант, ты где? Посмотри на карту, я место отметил."),
    "new_car": (*B, "Xizmat mashinasini nima qilding? Eh, uka... Hovlida boshqasi bor, pulini ushlayman.", "Что ты сделал со служебной? Эх, ука... Во дворе есть другая, деньги удержу."),
    "free": (*B, "Yaxshi, dam ol. Kerak bo'lsam, shu yerdaman.", "Хорошо, отдыхай. Понадоблюсь, я здесь."),
    "thanks_1": (*B, "Barakalla, leytenant! Toza ish.", "Молодец, лейтенант! Чистая работа."),
    "thanks_2": (*B, "Qoyil, uka! Ota-onangga rahmat.", "Здорово, ука! Спасибо твоим родителям."),
    "thanks_3": (*B, "Mana shunaqa ishlash kerak! Pulingni ol.", "Вот так и надо работать! Держи деньги."),
    "rank_2": (*B, "Tabriklayman, endi katta leytenantsan! Radar ham, bozor ham senga.", "Поздравляю, теперь ты старший лейтенант! И радар, и базар твои."),
    "rank_3": (*B, "O'rtoq kapitan! Endi kortejlarni ham o'zing boshlab yurasan.", "Товарищ капитан! Теперь и колонны водишь сам."),
    "brief_debtor": (*B, "Bir qarzdor olti oydan beri yashirinib yuribdi. Telefonini GPS bo'yicha topdik, bor, olib kel.", "Один должник полгода прячется. Телефон нашли по GPS, съезди и привези."),
    "brief_shop_fight": (*B, "Do'konda niqobli bolalar to'polon qilyapti! Tez yetib bor, ehtiyot bo'l.", "В магазине ребята в масках буянят! Езжай скорее, осторожней там."),
    "brief_pursuit": (*B, "Qochoqning mashinasini topdik. Sekin yaqinlash, sezsa qochadi!", "Нашли машину беглеца. Подъезжай тихо, заметит и рванёт!"),
    "brief_radar": (*B, "Yo'lda uchib yurishibdi. Tayoqchani ol, beshta qoidabuzarni to'xtat.", "На дороге летают. Возьми жезл и останови пятерых нарушителей."),
    "brief_pickpocket": (*B, "Bozorda karmonchi paydo bo'libdi. Piyoda aylanib chiq, qulog'ing ding bo'lsin.", "На базаре завёлся карманник. Обойди пешком и держи ухо востро."),
    "brief_lost_kid": (*B, "Bir ona yig'lab turibdi, bolasi yo'qolibdi. Chiq, gaplash.", "Там мама плачет, ребёнок потерялся. Выйди, поговори с ней."),
    "brief_escort": (*B, "Kolonnani kuzatib borasan. Sirenani yoq, oldinda yur, uzoqlashib ketma.", "Проводишь колонну. Включи сирену, держись впереди и не отрывайся."),
    "down": (*B, "Leytenant, tirikmisan? Dam ol, qolganini biz qilamiz.", "Лейтенант, живой? Отдыхай, остальное мы сами."),
    "busted": (*B, "O'zimiznikilar seni ushlabdi-ya! Uyat bo'ldi, uka.", "Свои же тебя и взяли! Стыдно вышло, ука."),
    "far": (*B, "Qayoqqa ketding, leytenant? Bo'ldi, boshqa ekipaj boradi.", "Ты куда уехал, лейтенант? Всё, поедет другой экипаж."),
    "car_lost": (*B, "Mashina yo'q, ish ham yo'q. Qaytib kel.", "Нет машины, нет и дела. Возвращайся."),
    "timeout": (*B, "Vaqt ketdi, uka. Qilganingga yozib qo'yaman.", "Время вышло, ука. Запишу за то, что успел."),
    "escaped": (*B, "Qochib ketdi-ya! Eh, leytenant... Moshinani o'rganish kerak.", "Ушёл ведь! Эх, лейтенант... Водить учиться надо."),
    "radar_none": (*B, "Bittasini ham to'xtatmabsan-ku! Yo'lga qarab turdingmi o'zi?", "Ты же ни одного не остановил! Ты на дорогу-то смотрел?"),
    "escort_lost": (*B, "Kolonna orqada qolib ketdi. Bunday kuzatish bo'lmaydi, uka.", "Колонна отстала. Так не сопровождают, ука."),
    "to_station": (*B, "Qabul qildim. Orqaga o'tqaz, uchastkaga olib kel.", "Принял. Сажай назад и вези на участок."),
    "backup": (*B, "Furgon yo'lda, hozir yetib boradi. Joyingdan qimirlama!", "Фургон уже едет, сейчас будет. Стой на месте!"),
    # должник
    "debt_ask": ("player", "player", "Assalomu alaykum. Politsiya. Hujjatingizni ko'rsam maylimi?", "Ассалому алайкум. Полиция. Можно ваши документы?"),
    "debt_law": ("player", "player", "Qarz bor, sud qarori bor. Uchastkaga boramiz, aka.", "Долг есть, решение суда есть. Поедем на участок, ака."),
    "debt_insist": ("player", "player", "Aka, tortishmaylik. Bolalar qarab turibdi.", "Ака, не будем спорить. Дети смотрят."),
    "debt_v1_1": ("debtor", "m2", "Voy, uka... Bilardim kelishingizni. Oyligim kechikdi-da.", "Ох, ука... Знал, что придёте. Зарплату задержали."),
    "debt_v1_2": ("debtor", "m2", "Mayli, boraman. Faqat xotinimga aytmang, xo'pmi?", "Ладно, поеду. Только жене не говорите, хорошо?"),
    "debt_v2_1": ("debtor", "m5", "Qanaqa qarz, bolam? Men hech kimdan bir so'm ham olmaganman!", "Какой долг, сынок? Я ни у кого ни сума не брал!"),
    "debt_v2_2": ("debtor", "m5", "Yo'q, hech qayoqqa bormayman! Choyim sovib qoladi.", "Нет, никуда не поеду! У меня чай стынет."),
    "debt_v2_3": ("debtor", "m5", "Xo'p, xo'p, bolam. Lekin choy sizdan!", "Ладно, ладно, сынок. Но чай с вас!"),
    "debt_v3_1": ("debtor", "m1", "Men... men emasman, aka! Bu akamning telefoni!", "Я... это не я, ака! Это телефон брата!"),
    "debt_v3_2": ("debtor", "m1", "Kechirasiz, shoshib turibman!", "Извините, я спешу!"),
    "debt_v3_3": ("debtor", "m1", "Bo'ldi, bo'ldi, taslimman! Nafasim qolmadi...", "Всё, всё, сдаюсь! Дышать нечем..."),
    "debt_v4_1": ("debtor", "m4", "Ha, qarzim bor. Kimda yo'q hozir, leytenant?", "Да, есть долг. У кого его сейчас нет, лейтенант?"),
    "debt_v4_2": ("debtor", "m4", "Ertaga o'zim boraman, rost! Bugun futbol bor.", "Завтра сам приду, правда! Сегодня футбол."),
    "debt_v4_3": ("debtor", "m4", "Eh, mayli. Hisobini radiodan eshitarman.", "Эх, ладно. Счёт по радио послушаю."),
    "debt_v5_1": ("debtor", "m2", "GPS? Telefonni o'chirib qo'yishim kerak ekan-da...", "GPS? Надо было телефон выключить..."),
    "debt_v5_2": ("debtor", "m2", "Avval yetib oling, o'rtoq leytenant!", "Сначала догоните, товарищ лейтенант!"),
    "debt_v5_3": ("debtor", "m2", "Voy, belim... Zo'r chopar ekansiz, uka.", "Ой, спина... Хорошо бегаете, ука."),
    # магазин
    "rob_1": ("robber", "m4", "Bir o'zingmisan, ment? Qani, kel-chi!", "Ты один, мент? А ну, иди сюда!"),
    "rob_2": ("robber", "m4", "Yigitlar, o'rab oling uni!", "Ребята, окружай его!"),
    "rob_3": ("robber", "m4", "Aralashma, bo'lmasa pushaymon qilasan!", "Не лезь, а то пожалеешь!"),
    "seller_thanks": ("seller", "m5", "Umringizdan baraka toping, uka! Do'konga kiring, choy damlab qo'yaman.", "Дай вам бог здоровья, ука! Заходите в магазин, чай заварю."),
    # погоня
    "chase_go": (*B, "Qochdi! Orqasidan, leytenant! Odamlarga ehtiyot bo'l!", "Рванул! За ним, лейтенант! Людей береги!"),
    "chase_got": (*B, "Qisib qo'yding, zo'r! Kishanla uni.", "Прижал, отлично! Надевай наручники."),
    "chase_stall": (*B, "Motori o'chib qoldi, omading bor ekan! Ushla!", "У него мотор заглох, повезло тебе! Бери его!"),
    # радар
    "radar_start": (*B, "Oltmishdan oshganini to'xtat. Halol haydovchini bezovta qilma!", "Останавливай тех, кто быстрее шестидесяти. Честных не трогай!"),
    "radar_stop": ("player", "player", "Assalomu alaykum. Tezlikni oshirdingiz, aka.", "Ассалому алайкум. Скорость превысили, ака."),
    "radar_bad_1": ("driver", "m1", "Aka, to'yga kech qolyapman, tushuning!", "Ака, на свадьбу опаздываю, поймите!"),
    "radar_bad_2": ("driver", "m2", "Rostdanmi? Spidometrim buzuq edi...", "Правда? У меня спидометр сломан..."),
    "radar_bad_3": ("driver", "m4", "Uka, osh sovib qoladi-da!", "Ука, плов же стынет!"),
    "radar_bad_4": ("driver", "m5", "Kechir, bolam, radioda yaxshi qo'shiq edi.", "Прости, сынок, песня по радио хорошая была."),
    "radar_ok_1": ("driver", "m2", "Leytenant, men ellikda ketyapman-ku!", "Лейтенант, я же пятьдесят еду!"),
    "radar_ok_2": ("driver", "m5", "Bolam, qirq yildan beri haydayman, bitta ham jarimam yo'q!", "Сынок, я сорок лет за рулём, ни одного штрафа!"),
    "radar_sorry": ("player", "player", "Uzr, aka, xato bo'libdi. Oq yo'l!", "Извините, ака, ошибка вышла. Счастливого пути!"),
    "radar_fine": ("player", "player", "Mana jarima qog'ozi. Shoshmang, uyda kutishyapti.", "Вот квитанция. Не спешите, вас дома ждут."),
    # карманник
    "thief_cry": ("granny", "f3", "O'g'ri! Ushlang uni! Hamyonimni olib qochdi!", "Вор! Держите его! Кошелёк мой унёс!"),
    "thief_got": ("thief", "m1", "Bo'ldi, aka, urmang! Mana hamyon, mana!", "Всё, ака, не бейте! Вот кошелёк, вот!"),
    "thief_thanks": ("granny", "f3", "Voy, bolam, pensiyam edi-ya! Baraka top, mana senga olma.", "Ой, сынок, там же пенсия! Дай бог здоровья, вот тебе яблоко."),
    # ребёнок
    "kid_mum_1": ("mum", "f1", "O'rtoq leytenant, yordam bering! Bolam parkda yo'qolib qoldi!", "Товарищ лейтенант, помогите! Ребёнок в парке потерялся!"),
    "kid_v1": ("mum", "f1", "O'g'lim boshdan oyoq to'q sariq kiyingan, apelsinga o'xshaydi.", "Сын с головы до ног в оранжевом, как апельсин."),
    "kid_v2": ("mum", "f1", "Qizim sariq ko'ylakda, shimi esa qora.", "Дочка в жёлтой кофте, а штаны тёмные."),
    "kid_v3": ("mum", "f1", "O'g'limning ko'ylagi havorang, shimi esa to'q sariq.", "У сына кофта бирюзовая, а штаны оранжевые."),
    "kid_promise": ("player", "player", "Xavotir olmang, opa. Hozir topib kelaman.", "Не волнуйтесь, опа. Сейчас найду."),
    "kid_wrong_1": ("kid", "f1", "Yo'q, amaki, onam hov ana o'tiribdi!", "Нет, дядя, моя мама вон там сидит!"),
    "kid_wrong_2": ("kid", "f1", "Men yo'qolmaganman, bekinmachoq o'ynayapman!", "Я не потерялся, я в прятки играю!"),
    "kid_ask": ("player", "player", "Salom, polvon! Onang seni qidiryapti. Ketdikmi?", "Привет, богатырь! Тебя мама ищет. Пойдём?"),
    "kid_yes": ("kid", "f1", "Rostdanmi? Politsiya mashinasida-ya? Ketdik!", "Правда? На полицейской машине? Пошли!"),
    "kid_mama": ("kid", "f1", "Oyijon! Men politsiya mashinasida keldim!", "Мамочка! Я на полицейской машине приехал!"),
    "kid_thanks": ("mum", "f1", "Jonim bolam! Rahmat sizga, uka, umringizdan baraka toping!", "Родной мой! Спасибо вам, ука, дай вам бог здоровья!"),
    # сопровождение
    "escort_go": (*B, "Oldinga o't, sirenani yoq. Kolonna orqangdan boradi.", "Выходи вперёд, включай сирену. Колонна пойдёт за тобой."),
    "escort_slow": (*B, "Sekinroq, leytenant! Kolonna orqada qolyapti.", "Потише, лейтенант! Колонна отстаёт."),
    "escort_thanks_ambulance": ("driver", "m2", "Ulgurdik! Rahmat, uka, bir odamning joniga ora kirdingiz.", "Успели! Спасибо, ука, вы человеку жизнь спасли."),
    "escort_thanks_wedding": ("driver", "m4", "Rahmat, o'rtoq kapitan! To'yga kiring, osh tayyor!", "Спасибо, товарищ капитан! Заходите на свадьбу, плов готов!"),
    # начальник по рации, если игрок стоит без дела: help_<ключ шага>
    "help_g_sit": (*B, "Mashina seni kutyapti, eshigi yonida sariq doira bor. O'tir.", "Машина ждёт, у двери жёлтый круг. Садись."),
    "help_g_go": (*B, "Mashinani yo'l chetidagi ko'k to'rtburchakka qo'y, u shu atrofda yuribdi.", "Поставь машину в синий прямоугольник у дороги, он гуляет рядом."),
    "help_g_meet": (*B, "Sariq doira o'sha odamning yonida. Mashinadan tush va gaplash.", "Жёлтый круг как раз у него. Выйди из машины и поговори."),
    "help_g_talk": (*B, "Shoshma, gapini oxirigacha eshit.", "Не спеши, дослушай его."),
    "help_g_insist": (*B, "Yoniga bor va yana bir marta ayt, ko'nadi.", "Подойди к нему и скажи ещё раз, согласится."),
    "help_g_run": (*B, "Orqasidan yugur! Uzoqqa bormaydi, charchaydi.", "Беги за ним! Далеко не уйдёт, устанет."),
    "help_g_cuff": (*B, "Sariq doiraga kirib, unga kishan taq.", "Зайди в жёлтый круг и надень на него наручники."),
    "help_g_take": (*B, "U seni kutib turibdi. Yoniga qaytib, qo'lidan ol.", "Он стоит и ждёт. Вернись и возьми его под руку."),
    "help_g_to_car": (*B, "Mashinaning orqa eshigi yonida sariq doira bor, shu yerga olib kel.", "У задней двери машины жёлтый круг, веди его туда."),
    "help_g_station": (*B, "Hovliga kir, shlagbaum o'zi ochiladi. Ko'k to'rtburchakda to'xta.", "Заезжай во двор, шлагбаум сам откроется. Встань в синий прямоугольник."),
    "help_e_out": (*B, "Mashinadan tush va orqa eshikdan uni chiqar.", "Выйди из машины и выведи его через заднюю дверь."),
    "help_g_desk": (*B, "Zinadan ko'tarilib, navbatchi oldidagi sariq doiraga olib kir.", "Поднимись по ступенькам, веди его в жёлтый круг перед дежурным."),
    "help_st_van": (*B, "Shu yerda tur, furgon yaqin qoldi.", "Стой там, фургон уже близко."),
    "help_g_shop": (*B, "Do'kon yonida ko'k to'rtburchak bor, mashinani shu yerga qo'y.", "У магазина синий прямоугольник, ставь машину туда."),
    "help_g_gang": (*B, "Mashinadan tush va eshik oldidagi doiraga yaqinlash.", "Выйди из машины и подойди к кругу у входа."),
    "help_g_fight": (*B, "O'zingni yo'qotma! Bittadan ur, orqangni ochiq qoldirma.", "Не теряйся! Бей по одному, спину не подставляй."),
    "help_g_cuff_all": (*B, "Hammasi yotibdi. Doiradan doiraga o'tib, kishan taq.", "Все лежат. Иди от круга к кругу и надевай наручники."),
    "help_g_pursuit": (*B, "Qizil strelka o'sha mashinaning ustida. Sekin yaqinlash.", "Красная стрелка над его машиной. Подъезжай тихо."),
    "help_g_chase": (*B, "Oldiga o't va yo'lini to's, yoki chetga qisib to'xtat!", "Обгони и перекрой дорогу, или прижми к обочине!"),
    "help_g_radar_go": (*B, "Yo'l bo'yida sariq doira bor. Mashinani chetga qo'yib, piyoda kel.", "У дороги жёлтый круг. Оставь машину в стороне и подойди пешком."),
    "help_g_radar": (*B, "Tepasida qizil raqam yonganini to'xtat, o'zing doiradan chiqma.", "Останавливай тех, у кого над машиной красное число, из круга не уходи."),
    "help_g_bazaar": (*B, "Mashinani bozor yonidagi ko'k to'rtburchakka qo'y.", "Поставь машину в синий прямоугольник у базара."),
    "help_g_patrol": (*B, "Piyoda doiradan doiraga yur, atrofga qara.", "Иди пешком от круга к кругу и смотри по сторонам."),
    "help_g_thief": (*B, "O'g'ri qochyapti, orqasidan yugur! U ham charchaydi.", "Вор убегает, беги за ним! Он тоже устанет."),
    "help_g_wallet": (*B, "Buvi seni kutyapti, doira uning yonida. Hamyonini ber.", "Бабушка ждёт, круг возле неё. Отдай ей кошелёк."),
    "help_g_mum": (*B, "Onasi uchastka oldida, ko'chada turibdi. Doiraga bor.", "Мама стоит на улице у участка. Подойди в круг."),
    "help_g_kid_go": (*B, "Parkka bor, mashinani ko'k to'rtburchakka qo'y.", "Езжай к парку и поставь машину в синий прямоугольник."),
    "help_g_kid_look": (*B, "Doira eng yaqin bolani ko'rsatadi. Kiyimi to'g'ri kelsa, so'ra.", "Круг показывает ближнего ребёнка. Подходит одежда, тогда спроси."),
    "help_g_kid_take": (*B, "Bola seni kutib turibdi, qo'lidan ushla.", "Ребёнок ждёт тебя, возьми его за руку."),
    "help_g_kid_home": (*B, "Onasi uchastka oldida kutyapti, bolani o'shanga olib bor.", "Мама ждёт у участка, веди ребёнка к ней."),
    "help_g_escort_go": (*B, "Kolonnaning oldida ko'k to'rtburchak bor, o'sha yerga tur.", "Перед колонной синий прямоугольник, вставай туда."),
    "help_g_escort": (*B, "Belgi ortidan yur, uzoqlashib ketma, sirena yoqilgan bo'lsin.", "Держись метки, не отрывайся, и пусть сирена работает."),
}

# ---------- подсказки и строки цели ----------
TEXT = {
    "e_cuff": ("Kishan taqish", "Надеть наручники"), "e_lead": ("Olib ketish", "Повести"), "e_seat": ("Orqaga o'tqazish", "Посадить назад"),
    "e_out": ("Mashinadan tushirish", "Вывести из машины"), "e_give": ("Navbatchiga topshirish", "Сдать дежурному"), "e_grab": ("Ushlash", "Схватить"),
    "e_talk": ("Gaplashish", "Поговорить"), "e_insist": ("Qattiq turish", "Настоять"), "e_wave": ("To'xtatish", "Остановить жезлом"),
    "e_fine": ("Jarima yozish", "Выписать штраф"), "e_wallet": ("Hamyonni berish", "Отдать кошелёк"), "e_kid": ("Boladan so'rash", "Спросить ребёнка"),
    "e_hand": ("Qo'lidan ushlash", "Взять за руку"),
    "g_go": ("GPS nuqtasiga bor", "Езжай к точке GPS"), "g_meet": ("Qarzdorni top va gaplash", "Найди должника и поговори"), "g_talk": ("Gaplashyapsan", "Идёт разговор"),
    "g_insist": ("Yana bir bor ayt", "Скажи ещё раз"), "g_run": ("Qochdi! Yetib ol", "Убегает! Догони"), "g_cuff": ("Kishan taq", "Надень наручники"),
    "g_take": ("Uni yoningga ol", "Возьми его под руку"), "g_to_car": ("Xizmat mashinasiga olib bor", "Веди к служебной машине"), "g_station": ("Uchastkaga olib bor", "Вези на участок"),
    "g_sit": ("Xizmat mashinasiga o'tir", "Садись в служебную машину"),
    "st_van": ("Furgonni kut", "Подожди фургон"),
    "g_desk": ("Navbatchining oldiga olib kir", "Веди к стойке дежурного"),
    "g_shop": ("Do'konga yetib bor", "Езжай к магазину"), "g_gang": ("Mashinadan tush, ular eshik oldida", "Выйди из машины, они у крыльца"),
    "g_fight": ("Bosqinchilarni yotqiz", "Уложи грабителей"), "g_cuff_all": ("Hammasiga kishan taq", "Надень наручники на всех"),
    "g_pursuit": ("Qochoqning mashinasiga yaqinlash", "Подъезжай к машине беглеца"), "g_chase": ("Mashinasini to'xtat: yo'lini to's yoki qisib qo'y", "Останови машину: перекрой дорогу или прижми"),
    "g_radar_go": ("Yo'l bo'yidagi postga bor", "Езжай на пост у дороги"), "g_radar": ("60 dan oshganlarni to'xtat", "Останови тех, кто быстрее 60"),
    "g_bazaar": ("Bozorga bor", "Езжай на базар"), "g_patrol": ("Bozorni piyoda aylan", "Обойди базар пешком"), "g_thief": ("O'g'rini ushla", "Догони вора"),
    "g_wallet": ("Hamyonni buviga ber", "Верни кошелёк бабушке"),
    "g_mum": ("Onasi bilan gaplash", "Поговори с мамой"), "g_kid_go": ("Parkka bor", "Езжай в парк"), "g_kid_look": ("Kiyimiga qarab bolani top", "Найди ребёнка по одежде"),
    "g_kid_take": ("Bolaning qo'lidan ushla", "Возьми ребёнка за руку"), "g_kid_home": ("Bolani onasiga olib bor", "Отведи ребёнка к маме"),
    "g_escort_go": ("Kolonnaga yaqinlash", "Подъезжай к колонне"), "g_escort": ("Oldinda bor, 80 metrdan uzoqlashma", "Веди колонну, не дальше 80 м"),
}
CAST = {"debtor": ("Qarzdor", "Должник"), "robber": ("Bosqinchi", "Грабитель"), "seller": ("Sotuvchi", "Продавец"), "driver": ("Haydovchi", "Водитель"),
        "granny": ("Buvi", "Бабушка"), "thief": ("O'g'ri", "Вор"), "mum": ("Ona", "Мама"), "kid": ("Bola", "Ребёнок")}

# вставляем в строку число из кода: ключи, которые скрипты собирают на ходу
MADE = {"rob_%d", "debt_", "radar_bad_%d", "radar_ok_%d", "kid_%s", "kid_wrong_%d", "escort_thanks_%s", "debt_%s_%d"}


def main():
    place = json.loads((ROOT / "assets/work/police/place.json").read_text(encoding="utf-8"))
    cars = [c for c in place["cars"]] if "cars" in place else [[16 + 3 * k, 0.12, 10.6, 180] for k in range(3)]
    lines = {k: dict(who=w, voice=v, uz=uz, ru=ru) for k, (w, v, uz, ru) in SAY.items()}
    lines.update({k: dict(uz=uz, ru=ru) for k, (uz, ru) in TEXT.items()})
    book = dict(id="police", title=dict(uz="Politsiyachi", ru="Полицейский"), icon="star",
        boss=dict(name=dict(uz="Botir aka", ru="Ботир-ака"), look="man_50", voice="m3", at=place["points"]["boss"], yaw=180),
        cast={k: dict(uz=u, ru=r) for k, (u, r) in CAST.items()},
        car=dict(kind="police", spots=cars), dress=dict(hat="cap_police", top="#2b3f6b", legs="#1c2333"),
        ranks=[dict(need=0, uz="Leytenant", ru="Лейтенант"), dict(need=6, uz="Katta leytenant", ru="Старший лейтенант"), dict(need=18, uz="Kapitan", ru="Капитан")],
        tasks=TASKS, lines=lines)
    bad = []
    code = "".join(p.read_text(encoding="utf-8") for p in (ROOT / "scripts/work/police").glob("*.gd"))
    keys = set(re.findall(r'"((?:e|g|st|debt|rob|radar|thief|kid|escort|chase)_[a-z_0-9]+)"', code)) | set(re.findall(r'(?:fail|radio)\("([a-z_]+)"', code))
    bad += [f"нет реплики {k}" for k in sorted(keys - set(lines)) if not k.endswith("_")]
    bad += [f"лишняя строка {k}" for k in TEXT if k not in keys]
    import places
    spots = [("debtor " + v["id"], *v["at"]) for v in DEBTOR] + [("radar " + v["id"], *v["at"]) for v in RADAR]
    spots += [("pickpocket " + v["id"], *p) for v in BAZAAR for p in v["walk"] + [v["at"]]]
    spots += [("kid " + v["id"], *k["at"]) for v in KID for k in v["kids"]]
    bad += [f"тесно {n} {x} {z}: {places.room(x, z)} м" for n, x, z in spots if places.room(x, z) < 1.0]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(book, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print("реплик", len(SAY), "надписей", len(TEXT), "вариантов", sum(len(t["variants"]) for t in TASKS))
    print("\n".join(bad) if bad else "замечаний нет")


if __name__ == "__main__":
    main()
