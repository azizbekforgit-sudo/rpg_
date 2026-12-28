#!/usr/bin/env python3
"""Цели прохожих по всему городу -> assets/data/npc_goals.json (план 21, задача 15). Читает NpcLife (scripts/people/npc_life.gd).
И assets/data/npc_links.json: короткие связки между кусками тротуаров, без них до цели нет пути. Читает FootGraph.
  python tools/port/goals.py [--dry]      --dry: только посчитать и напечатать
Имена только с вывесок и из паспортов Умара (inbox/buildings) и из данных игры, выдуманных нет. Повторный запуск даёт то же самое.
Запускать после blocks.py, own_houses.py и streets_foot.py: берёт готовые дома и тротуары.
Строка: id, kind, uz, ru, x, y, z (узел тротуара), hours, door; ещё tag (что это: food, bread, med...) и at [x, z]: сама дверь, если известна."""
import collections, heapq, json, math, pathlib, re, sys
import numpy as np
from scipy import spatial, sparse
from scipy.sparse import csgraph
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
sys.path.insert(1, str(pathlib.Path(__file__).resolve().parents[1]))
import shapely
import city_new, road_audit

for _s in (sys.stdout, sys.stderr): _s.reconfigure(encoding='utf-8', errors='replace')
ROOT, S = city_new.ROOT, city_new.STUD
DATA = ROOT / 'assets/data'
OUT = DATA / 'npc_goals.json'
LINKS = DATA / 'npc_links.json'
JOIN, OVER = 26.0, 34.0      # м: длиннее связку по тротуару и через дорогу не делаем
BODY = 0.35                  # м от стены до середины человека
CLOSE, STEP, FAR = 1.5, 9.0, 520.0      # клетка прокладки дорожек, шаг их узлов, дальше FAR не тянем
DETOUR = 4.0                 # обход длиннее прямой во столько раз: связываем напрямую
PIECE, SCHOOL = 20, 12.6     # узлов в куске, ради которого стоит вести дорожку; м от середины школы до крыльца
REACH = 25.0      # м: дальше от здания до тротуара цель не берём
FREE = 0.9        # м перед вывеской: тут стоит дверь
SAME = 40.0       # м: та же вывеска ближе не повторяется
PER_NODE = 3      # целей на один узел тротуара
CELL, AROUND, LEAST = 192, 400.0, 3      # клетка города; в стольких метрах должно быть хотя бы столько целей
WALK_Y, WALK_JOIN = .17, 12.0            # как в foot_graph.gd
KINDS = ('home', 'work', 'study', 'bazaar', 'shop', 'cafe', 'park', 'clinic', 'bank', 'mosque', 'station', 'sport', 'kinder', 'salon', 'stop', 'hotel')
HOURS = {'home': None, 'work': [7, 19], 'study': [7, 19], 'bazaar': [6, 19], 'shop': [8, 22], 'cafe': [8, 23], 'park': [6, 23], 'clinic': [8, 18],
         'bank': [9, 17], 'mosque': [4, 22], 'station': None, 'sport': [7, 22], 'kinder': [7, 19], 'salon': [9, 19], 'stop': [5, 23], 'hotel': None}
OPEN = {'park', 'bazaar', 'stop'}        # сюда не входят в дверь

# вывеска: (вид, что это, узбекское имя, русское)
SIGNS = {
    'DORIXONA': ('shop', 'med', 'Dorixona', 'Аптека'), 'APTEKA': ('shop', 'med', 'Dorixona', 'Аптека'), 'DORIXONA 24': ('shop', 'med', 'Dorixona', 'Аптека'),
    'OZIQ-OVQAT': ('shop', 'food', "Oziq-ovqat do'koni", 'Продуктовый'), 'MARKET': ('shop', 'food', 'Market', 'Маркет'), 'MINI MARKET': ('shop', 'food', 'Mini market', 'Мини-маркет'),
    'SUPERMARKET': ('shop', 'food', 'Supermarket', 'Супермаркет'), 'OLMA MARKET': ('shop', 'food', 'Olma Market', 'Olma Market'), 'DAVRON MARKET': ('shop', 'food', 'Davron Market', 'Davron Market'),
    'LION': ('shop', 'food', 'LION Market', 'LION Market'), 'MARKET  24/7': ('shop', 'food', 'Market', 'Маркет'),
    'NON': ('shop', 'bread', "Non do'koni", 'Хлебный'), 'NONLAR': ('shop', 'bread', "Non do'koni", 'Хлебный'), 'NOVVOYXONA': ('shop', 'bread', 'Novvoyxona', 'Пекарня'),
    'NONVOYXONA': ('shop', 'bread', 'Novvoyxona', 'Пекарня'), 'VODIY NONLARI': ('shop', 'bread', 'Vodiy nonlari', 'Пекарня «Водий»'), "NON DO'KONI": ('shop', 'bread', "Non do'koni", 'Хлебный'),
    'NON VA TORT': ('shop', 'cake', 'Non va tort', 'Кондитерская'), 'QANDOLATXONA': ('shop', 'cake', 'Qandolatxona', 'Кондитерская'),
    'GULLAR': ('shop', 'flower', "Gul do'koni", 'Цветочный'), 'FIORI GULLAR': ('shop', 'flower', 'Fiori', 'Цветочный Fiori'),
    'KIYIMLAR': ('shop', 'clothes', "Kiyim do'koni", 'Магазин одежды'), 'POYABZAL': ('shop', 'clothes', "Poyabzal do'koni", 'Обувной'),
    'BOLALAR KIYIMI': ('shop', 'clothes', "Bolalar kiyimi do'koni", 'Магазин детской одежды'),
    'QURILISH MOLLARI': ('shop', 'build', "Qurilish mollari do'koni", 'Магазин стройматериалов'), 'SANTEXNIKA': ('shop', 'build', "Santexnika do'koni", 'Магазин сантехники'),
    "XO'JALIK MOLLARI": ('shop', 'build', "Xo'jalik mollari do'koni", 'Хозяйственный'),
    'KITOBLAR': ('shop', 'book', "Kitob do'koni", 'Книжный'), 'KANSTOVARLAR': ('shop', 'book', "Kanstovarlar do'koni", 'Канцтовары'),
    'TELEFON': ('shop', 'tech', "Telefon do'koni", 'Магазин телефонов'), 'TELEFONLAR': ('shop', 'tech', "Telefon do'koni", 'Магазин телефонов'),
    'SARTAROSH': ('shop', 'hair', 'Sartaroshxona', 'Парикмахерская'), 'SARTAROSHXONA': ('shop', 'hair', 'Sartaroshxona', 'Парикмахерская'),
    "GO'ZALLIK SALONI": ('shop', 'hair', "Go'zallik saloni", 'Салон красоты'),
    'SAVDO MARKAZI': ('shop', 'mall', 'Savdo markazi', 'Торговый центр'), 'SAVDO UYI': ('shop', 'mall', 'Savdo uyi', 'Торговый дом'),
    'POCHTA': ('shop', 'post', 'Pochta', 'Почта'), "POCHTA BO'LIMI": ('shop', 'post', 'Pochta', 'Почта'),
    'KAFE': ('cafe', 'cafe', 'Kafe', 'Кафе'), 'CHOYXONA': ('cafe', 'osh', 'Choyxona', 'Чайхана'), 'OSHXONA': ('cafe', 'osh', 'Oshxona', 'Столовая'), 'OSH MARKAZI': ('cafe', 'osh', 'Osh markazi', 'Центр плова'),
    'RESTORAN': ('cafe', 'cafe', 'Restoran', 'Ресторан'), 'SOMSA': ('cafe', 'somsa', 'Somsaxona', 'Самса'), 'SOMSAXONA': ('cafe', 'somsa', 'Somsaxona', 'Самса'),
    'MILLION KAFE': ('cafe', 'cafe', 'Million kafe', 'Кафе Million'), 'ZIRA KAFE': ('cafe', 'cafe', 'Zira kafe', 'Кафе Zira'), 'UMID KAFE': ('cafe', 'cafe', 'Umid kafe', 'Кафе Umid'),
    'BAXMAL KAFE': ('cafe', 'cafe', 'Baxmal kafe', 'Кафе Baxmal'), 'RAYHON KAFE': ('cafe', 'cafe', 'Rayhon kafe', 'Кафе Rayhon'), 'FAUNA KAFE': ('cafe', 'cafe', 'Fauna kafe', 'Кафе Fauna'),
    'MAJOR KAFESI': ('cafe', 'cafe', 'Major kafesi', 'Кафе Major'), 'NAVOIY CHOYXONASI': ('cafe', 'osh', 'Navoiy choyxonasi', 'Чайхана «Навои»'), 'MARJON CHOYXONASI': ('cafe', 'osh', 'Marjon choyxonasi', 'Чайхана «Маржон»'),
    'STOMATOLOGIYA': ('clinic', 'tooth', 'Stomatologiya', 'Стоматология'), 'TISH SHIFOKORI': ('clinic', 'tooth', 'Tish shifokori', 'Стоматология'),
    'POLIKLINIKA': ('clinic', 'doctor', 'Poliklinika', 'Поликлиника'), 'KLINIKA': ('clinic', 'doctor', 'Klinika', 'Клиника'), 'TIBBIYOT MARKAZI': ('clinic', 'doctor', 'Tibbiyot markazi', 'Медицинский центр'),
    'LABORATORIYA': ('clinic', 'test', 'Laboratoriya', 'Лаборатория'), 'DIAGNOSTIKA MARKAZI': ('clinic', 'test', 'Diagnostika markazi', 'Диагностический центр'),
    'BANK': ('bank', 'bank', 'Bank', 'Банк'), 'KAPITALBANK': ('bank', 'bank', 'Kapitalbank', 'Капиталбанк'), 'SANOAT BANKI': ('bank', 'bank', 'Sanoat banki', 'Санаот-банк'),
    "O'QUV MARKAZI": ('study', 'course', "O'quv markazi", 'Учебный центр'), 'INGLIZ TILI': ('study', 'course', 'Ingliz tili kursi', 'Курсы английского'), 'INGLIZ TILI MARKAZI': ('study', 'course', 'Ingliz tili markazi', 'Центр английского языка'),
    'AVTOMAKTAB': ('study', 'course', 'Avtomaktab', 'Автошкола'), 'AVTO MAKTAB': ('study', 'course', 'Avtomaktab', 'Автошкола'),
    'NOTARIUS': ('work', 'paper', 'Notarius', 'Нотариус'), 'DAVLAT XIZMATLARI': ('work', 'paper', 'Davlat xizmatlari markazi', 'Центр госуслуг'), 'DAVLAT XIZMATLARI MARKAZI': ('work', 'paper', 'Davlat xizmatlari markazi', 'Центр госуслуг'),
    'BIZNES MARKAZ': ('work', 'office', 'Biznes markaz', 'Бизнес-центр'), 'BIZNES MARKAZI': ('work', 'office', 'Biznes markaz', 'Бизнес-центр'), 'OFISLAR': ('work', 'office', 'Ofislar', 'Офисы'), 'OFIS MARKAZI': ('work', 'office', 'Ofis markazi', 'Офисный центр'),
    'MAHALLA MARKAZI': ('work', 'paper', 'Mahalla markazi', 'Махаллинский центр'), 'AVTOSERVIS': ('work', 'craft', 'Avtoservis', 'Автосервис'), 'USTAXONA': ('work', 'craft', 'Ustaxona', 'Мастерская'), 'TIKUVCHILIK': ('work', 'craft', 'Tikuvchilik', 'Ателье'),
    'SPORT ZALI': ('sport', 'gym', 'Sport zali', 'Спортзал'), 'SPORT ZAL': ('sport', 'gym', 'Sport zali', 'Спортзал'), 'SPORT MAKTABI': ('sport', 'gym', 'Sport maktabi', 'Спортшкола'),
    'BEKAT': ('stop', 'stop', 'Bekat', 'Остановка'), 'YOTOQXONA': ('home', 'home', 'Yotoqxona', 'Общежитие'),
    "BOG'CHA": ('kinder', 'kinder', "Bog'cha", 'Детский сад'), "BOLALAR BOG'CHASI": ('kinder', 'kinder', "Bolalar bog'chasi", 'Детский сад'),
}
# здание Умара: (вид, что это, узбекское имя, русское, вывеска-вход или ''). Без вывески: ближний к стене тротуар
FOLDERS = {
    'amir_avto_bozor': [('salon', 'salon', 'Avtosalon', 'Автосалон', 'AVTOSALON'), ('bazaar', 'car', 'Avto bozor', 'Авторынок', 'AVTO BOZOR')],
    'depo_avtosalon': [('salon', 'salon', 'Avtosalon', 'Автосалон', 'AVTOSALON')],
    'vatan_avtosalon_oq': [('salon', 'salon', 'Auto Navoiy', 'Автосалон Auto Navoiy', 'AUTO')],
    'vatan_avtosalon_qizil': [('salon', 'salon', 'Avto Motors', 'Автосалон Avto Motors', 'AVTO MOTORS')],
    'dacha_avto': [('work', 'craft', 'Avto kompleks', 'Автоцентр', 'AVTO KOMPLEKS')],
    'amir_ilm_bogi': [('park', 'park', "Ilm-Ma'rifat bog'i", 'Сад Ilm-Ma’rifat', '')],
    'amir_kollej': [('study', 'college', 'Kasb-hunar maktabi', 'Профессиональный колледж', 'KASB-HUNAR MAKTABI')],
    'amir_kombinat_hovli': [('work', 'office', "Kadrlar bo'limi", 'Отдел кадров комбината', "KADRLAR BO'LIMI")],
    'kombinat_idorasi': [('work', 'office', 'Kombinat bosh idorasi', 'Управление комбината', 'BOSH IDORA')],
    'amir_mehmonxona': [('hotel', 'hotel', 'Navoiy hotel', 'Гостиница Navoiy', 'HOTEL')],
    'amir_milliy_bank': [('bank', 'bank', 'Milliy bank', 'Национальный банк', 'MILLIY BANK')],
    'amir_bogchalar': [('kinder', 'kinder', "27-bog'cha", 'Детский сад № 27', "27-BOG'CHA"), ('kinder', 'kinder', "28-bog'cha", 'Детский сад № 28', "28-BOG'CHA GULDASTA")],
    'amir_qizil_tomlar': [('kinder', 'kinder', "3-bog'cha", 'Детский сад № 3', "3-BOG'CHA")],
    'amir_shahar_hokimligi': [('work', 'office', 'Shahar hokimligi', 'Городской хокимият', 'NAVOIY SHAHAR HOKIMLIGI')],
    'amir_sport_baza': [('sport', 'gym', 'Sport majmuasi', 'Спортивный комплекс', 'SPORT MAJMUASI')],
    'amir_uy_joy_idorasi': [('work', 'paper', 'Uy-joy kommunal boshqarmasi', 'Жилищно-коммунальное управление', 'UY-JOY KOMMUNAL BOSHQARMASI')],
    'bank_agrobank': [('bank', 'bank', 'Agrobank', 'Агробанк', 'AGROBANK')],
    'bank_ipak_yoli_bank': [('bank', 'bank', "Ipak Yo'li banki", 'Ипак Йули банк', "IPAK YO'LI BANKI")],
    'bank_ipoteka_bank': [('bank', 'bank', 'Ipoteka bank', 'Ипотека-банк', 'IPOTEKA BANK')],
    'bank_markaziy_bank': [('bank', 'bank', 'Markaziy bank', 'Центральный банк', 'MARKAZIY BANK')],
    'chinor_biznes_bank': [('bank', 'bank', 'Biznesni rivojlantirish banki', 'Банк развития бизнеса', 'BIZNESNI RIVOJLANTIRISH BANKI')],
    'bank_favvora_bogi': [('park', 'park', "Favvora bog'i", 'Сад с фонтаном', '')],
    'bank_koz_klinikasi': [('clinic', 'doctor', "Ko'z klinikasi", 'Глазная клиника', "KO'Z KLINIKASI")],
    'bank_vagus': [('clinic', 'doctor', 'Vagus klinikasi', 'Клиника Vagus', 'VAGUS')],
    'bank_madaniyat_kolleji': [('study', 'college', "San'at va madaniyat kolleji", 'Колледж искусства и культуры', "SAN'AT VA MADANIYAT")],
    'bank_olimpiya_kolleji': [('study', 'college', 'Olimpiya zaxiralari kolleji', 'Колледж олимпийского резерва', 'OLIMPIYA ZAXIRALARI KOLLEJI')],
    'yosh_kollej': [('study', 'college', 'Olimpiya zaxiralari kolleji', 'Колледж олимпийского резерва', 'OLIMPIYA ZAXIRALARI KOLLEJI')],
    'bank_kollej_stadion': [('sport', 'stadium', 'Kollej stadioni', 'Стадион колледжа', '')],
    'bank_royal_hotel': [('hotel', 'hotel', 'Royal hotel', 'Гостиница Royal', 'ROYAL')],
    'bank_sport_fakulteti': [('study', 'uni', "San'at va sport fakulteti", 'Факультет искусства и спорта', "SAN'AT VA SPORT FAKULTETI")],
    'bank_universitet_darvoza': [('study', 'uni', 'Davlat universiteti', 'Государственный университет', 'NAVOIY DAVLAT UNIVERSITETI')],
    'bank_universitet_minora': [('study', 'uni', 'Davlat universiteti', 'Государственный университет', 'NAVOIY DAVLAT UNIVERSITETI')],
    'ped_universitet': [('study', 'uni', 'Davlat universiteti', 'Государственный университет', 'NAVOIY DAVLAT UNIVERSITETI')],
    'ped_pedagogika_fakulteti': [('study', 'uni', "Boshlang'ich ta'lim fakulteti", 'Факультет начального образования', "BOSHLANG'ICH TA'LIM FAKULTETI")],
    'shifo_tibbiyot_fakulteti': [('study', 'uni', 'Tibbiyot fakulteti', 'Медицинский факультет', 'TIBBIYOT FAKULTETI')],
    'shifo_xususiy_universitet': [('study', 'uni', 'Xususiy universitet', 'Частный университет', 'XUSUSIY UNIVERSITET')],
    'dacha_fakultet': [('study', 'uni', 'Aniq fanlar fakulteti', 'Факультет точных наук', 'ANIQ FANLAR FAKULTETI')],
    'kon_universiteti': [('study', 'uni', 'Konchilik universiteti', 'Горный университет', '')],
    'kon_universiteti_korpuslari': [('study', 'uni', 'Konchilik universiteti', 'Горный университет', "3-O'QUV BINOSI")],
    'inst_konchilik_instituti': [('study', 'uni', 'Konchilik instituti', 'Горный институт', 'KONCHILIK INSTITUTI')],
    'inst_sharq_universiteti': [('study', 'uni', 'Sharq universiteti', 'Университет Sharq', 'SHARQ')],
    'sohil_konchilik_kolleji': [('study', 'college', 'Konchilik kolleji', 'Горный колледж', 'KONCHILIK KOLLEJI')],
    'gum_kollej_institut': [('study', 'college', 'Kollej', 'Колледж', 'KOLLEJ')],
    'bsh_yuridik_texnikum': [('study', 'college', 'Yuridik texnikum', 'Юридический техникум', 'TEXNIKUM')],
    'buny_tibbiyot_texnikumi': [('study', 'college', 'Tibbiyot texnikumi', 'Медицинский техникум', 'ABU ALI IBN SINO NOMIDAGI JAMOAT SALOMATLIGI TEXNIKUMI')],
    'jshoh_litsey': [('study', 'college', 'Akademik litsey', 'Академический лицей', 'AKADEMIK LITSEY')], 'kino_litsey': [('study', 'college', 'Akademik litsey', 'Академический лицей', 'AKADEMIK LITSEY')],
    'chinor_musiqa_maktabi': [('study', 'course', 'Musiqa maktabi', 'Музыкальная школа', "BOLALAR MUSIQA VA SAN'AT MAKTABI")], 'shoh_musiqa': [('study', 'course', 'Musiqa maktabi', 'Музыкальная школа', "BOLALAR MUSIQA VA SAN'AT MAKTABI")],
    'bog_xiyoboni': [('park', 'park', "Istirohat bog'i", 'Парк отдыха', '')], 'bog_kirish_maydoni': [('park', 'park', "Istirohat bog'i", 'Парк отдыха', '')],
    'galaba_bog': [('park', 'park', "G'alaba bog'i", 'Сквер Галаба', '')], 'markaz_bog': [('park', 'park', "Mehmonxona bog'i", 'Сад у гостиницы', '')], 'markaz_maydon': [('park', 'park', 'Markaziy maydon', 'Центральная площадь', '')],
    'shoh_bog': [('park', 'park', "Ma'rifat bog'i", 'Сад Ma’rifat', '')], 'shoh_xiyobon': [('park', 'park', 'Shoh xiyoboni', 'Аллея на проспекте', '')], 'mikro5_bog': [('park', 'park', "Farhod bog'i", 'Парк «Фархад»', '')],
    'farhyo_uch_opa_singil': [('park', 'park', 'Uch opa-singil xiyoboni', 'Сквер «Три сестры»', '')], 'shifo_perinatal_bogi': [('park', 'park', "Perinatal markaz bog'i", 'Сад у перинатального центра', '')],
    'ped_pedagogika_bogi': [('park', 'park', "Universitet bog'i", 'Университетский сад', '')], 'vyol_vokzal_bogi': [('park', 'park', "Vokzal bog'i", 'Сквер у вокзала', '')], 'uni_darvoza_bog': [('park', 'park', "Universitet bog'i", 'Университетский сад', '')],
    'jshoh_favvora_maydoni': [('park', 'park', 'Favvora maydoni', 'Площадь с фонтаном', '')], 'mikro8_maydon': [('park', 'park', '8-mikrorayon maydoni', 'Площадь 8-го микрорайона', '')], 'gum_bog_burchagi': [('park', 'park', "Istirohat bog'i", 'Парк отдыха', '')],
    'park_xiyobon': [('park', 'park', "Ko'l bo'yidagi bog'", 'Парк у озера', '')], 'park_sohil': [('park', 'park', "Ko'l sohili", 'Набережная у озера', '')], 'park_attraksion': [('park', 'park', 'Attraksionlar', 'Аттракционы', '')],
    'park_charxpalak': [('park', 'park', 'Charxpalak', 'Колесо обозрения', '')], 'park_yodgorlik': [('park', 'park', "Ko'l bo'yidagi bog'", 'Парк у озера', '')], 'park_choyxona': [('cafe', 'osh', "Bog'dagi choyxona", 'Чайхана в парке', '')],
    'park_majmua': [('park', 'park', "San'at saroyi", 'Дворец искусств в парке', '')], 'inst_kol_boyi': [('park', 'park', "Ko'l bo'yi", 'Берег озера', '')],
    'bsh_poliklinika': [('clinic', 'doctor', '4-oilaviy poliklinika', 'Поликлиника № 4', '4-OILAVIY POLIKLINIKA')], 'inst_poliklinika_3': [('clinic', 'doctor', '3-oilaviy poliklinika', 'Поликлиника № 3', '3-SONLI OILAVIY')],
    'shifo_poliklinika': [('clinic', 'doctor', 'Poliklinika', 'Поликлиника', 'POLIKLINIKA')], 'buny_travmatologiya': [('clinic', 'doctor', 'Travmatologiya', 'Травматология', 'TRAVMATOLOGIYA')],
    'jshoh_klinika_lider': [('clinic', 'doctor', 'Markaziy klinika', 'Центральная клиника', 'MARKAZIY KLINIKA')], 'yosh_klinika': [('clinic', 'doctor', 'Shifo markazi', 'Клиника Shifo', 'SHIFO MARKAZI')], 'vyol_klinika': [('clinic', 'doctor', 'Mehr Shifo', 'Клиника Mehr Shifo', 'MEHR SHIFO')],
    'shifo_onkologiya': [('clinic', 'doctor', 'Onkologiya markazi', 'Онкологический центр', 'ONKOLOGIYA MARKAZI')], 'shifo_perinatal': [('clinic', 'doctor', 'Perinatal markaz', 'Перинатальный центр', 'PERINATAL MARKAZ')],
    'shifo_shoshilinch': [('clinic', 'doctor', 'Shoshilinch tibbiy yordam', 'Экстренная медпомощь', 'QABULXONA')], 'shifo_shoshilinch_2': [('clinic', 'doctor', 'Viloyat shifoxonasi', 'Областная больница', 'VILOYAT SHIFOXONASI')],
    'shifo_tibbiyot_markazi': [('clinic', 'doctor', 'Tibbiyot markazi', 'Медицинский центр', 'TIBBIYOT MARKAZI')], 'shifo_teri_kasalliklari': [('clinic', 'doctor', 'Teri kasalliklari shifoxonasi', 'Кожная больница', 'TERI KASALLIKLARI SHIFOXONASI')],
    'bsh_gulzor_bozori': [('bazaar', 'food', 'Gulzor bozori', 'Базар «Гулзор»', '')], 'buny_navroz_bozori': [('bazaar', 'food', "Navro'z savdo markazi", 'Рынок «Навруз»', '')], 'mikro8_gul_bozori': [('bazaar', 'flower', 'Gul bozori', 'Цветочный рынок', '')],
    'gum_bozor_darvoza': [('bazaar', 'food', 'Navoiy savdo kompleksi', 'Рынок у GUM', '')], 'gum_bozor_rastalar': [('bazaar', 'food', 'Navoiy savdo kompleksi', 'Рынок у GUM', '')],
    'markaziy_bozor': [('bazaar', 'food', 'Markaziy bozor', 'Центральный базар', '')], 'markaziy_bozor_rastalari': [('bazaar', 'food', 'Markaziy bozor', 'Центральный базар', '')], 'markaziy_bozor_shimol': [('bazaar', 'food', 'Markaziy bozor', 'Центральный базар', '')],
    'markaziy_bozor_sharq': [('bazaar', 'food', 'Markaziy bozor', 'Центральный базар', '')], 'markaziy_bozor_janub': [('bazaar', 'clothes', 'Kiyim bozori', 'Вещевой ряд базара', '')], 'vosxod_guliston': [('bazaar', 'food', 'Guliston bozori', 'Базар «Гулистан»', '')],
    'gul3_rastalar': [('bazaar', 'food', 'Rastalar', 'Торговые ряды', '')], 'gum_gum_markazi': [('shop', 'mall', 'GUM', 'ГУМ', 'GUM')], 'mikro7_darxon': [('shop', 'mall', 'Darxon savdo markazi', 'Торговый центр Darxon', 'DARXON')],
    'depo_shodlik': [('shop', 'mall', 'Shodlik', 'Торговый центр «Шодлик»', 'SHODLIK')], 'mikro7_texno': [('shop', 'tech', 'Texno Plaza', 'Texno Plaza', 'TEXNO')], 'gum_yangi_hayot_2': [('shop', 'mall', 'Yangi Hayot', 'Торговый центр Yangi Hayot', 'SAVDO MARKAZI')],
    'zavod_mebel_qatori': [('shop', 'build', 'Mebel olami', 'Мебельный ряд', 'MEBEL OLAMI')], 'markaz_pochta': [('shop', 'post', 'Pochta', 'Почта', 'POCHTA')],
    'masjid': [('mosque', 'mosque', 'Alisher Navoiy masjidi', 'Мечеть Алишера Навои', 'HAZRATI ALISHER NAVOIY')], 'masjid_hovlisi': [('mosque', 'mosque', 'Alisher Navoiy masjidi', 'Мечеть Алишера Навои', '')],
    'navoiy_vokzali_ichi': [('station', 'station', 'Navoiy vokzali', 'Вокзал', 'VOKZALGA KIRISH')], 'navoiy_vokzali_maydoni': [('station', 'station', 'Navoiy vokzali', 'Вокзал', '')],
    'sogdiyona_stadioni': [('sport', 'stadium', "So'g'diyona stadioni", 'Стадион «Согдиана»', '')], 'sogdiyona_darvozasi': [('sport', 'stadium', "So'g'diyona stadioni", 'Стадион «Согдиана»', '')],
    'buny_bunyodkor_stadion': [('sport', 'stadium', 'Bunyodkor stadioni', 'Стадион «Бунёдкор»', 'STADION')], 'inst_suzish_havzasi': [('sport', 'pool', 'Suzish havzasi', 'Бассейн', 'SUZISH')], 'shoh_delfin': [('sport', 'pool', 'Delfin', 'Бассейн «Дельфин»', 'DELFIN')],
    'jshoh_boks_markazi': [('sport', 'gym', 'Boks markazi', 'Центр бокса', 'BOKS')], 'inst_olympia_va_uylar': [('sport', 'gym', 'Olympia', 'Фитнес Olympia', 'OLYMPIA')], 'yosh_majmua_darvoza': [('sport', 'stadium', 'Yoshlar sport majmuasi', 'Молодёжный спорткомплекс', 'YOSHLAR SPORT MAJMUASI')],
    'minoralar_stadion': [('sport', 'stadium', 'Stadion', 'Стадион', 'STADION')], 'mikro7_sport_maydon': [('sport', 'gym', 'Sport maktabi', 'Спортшкола', 'SPORT MAKTABI')], 'vyol_sport_maydon': [('sport', 'gym', 'Sport maydoni', 'Спортплощадка', '')],
    'navoiy_mehmonxonasi': [('hotel', 'hotel', 'Navoiy mehmonxonasi', 'Гостиница «Навои»', 'HOTEL')], 'kol_mehmonxonasi': [('hotel', 'hotel', "Ko'l bo'yi mehmonxonasi", 'Гостиница у озера', 'MEHMONXONA')], 'inst_zarafshan_mehmonxona': [('hotel', 'hotel', 'Zarafshan', 'Гостиница Zarafshan', 'ZARAFSHAN')],
    'chinor_shedevr_mehmonxona': [('hotel', 'hotel', 'Shedevr Plaza', 'Гостиница Shedevr Plaza', 'SHEDEVR PLAZA')], 'minoralar_mehmonxona': [('hotel', 'hotel', 'Tinchlik Plaza', 'Гостиница Tinchlik Plaza', 'TINCHLIK')], 'shoh_grand': [('hotel', 'hotel', 'Grand hotel', 'Гостиница Grand', 'GRAND')],
    'vyol_mehmonxona': [('hotel', 'hotel', 'Maximum Hotel Plaza', 'Гостиница Maximum', 'MAXIMUM')],
    'inst_idoralar': [('work', 'office', 'Iqtisodiyot va moliya boshqarmasi', 'Управление экономики и финансов', 'IQTISODIYOT VA MOLIYA')], 'inst_matbuot_uyi': [('work', 'office', 'Matbuot uyi', 'Дом печати', 'MATBUOT')], 'minoralar_prokuratura': [('work', 'office', 'Prokuratura', 'Прокуратура', 'PROKURATURA')],
    'minoralar_texnopark': [('work', 'office', 'Texnopark', 'Технопарк', 'INNOVATSIYA')], 'bsh_televideniye': [('work', 'office', 'Navoiy teleradio', 'Телерадиокомпания', 'NAVOIY TELERADIO')], 'shifo_adliya': [('work', 'paper', 'Adliya boshqarmasi', 'Управление юстиции', 'ADLIYA BOSHQARMASI')],
    'shifo_sud': [('work', 'paper', 'Viloyat sudi', 'Областной суд', 'NAVOIY VILOYAT SUDI')], 'vyol_idoralar': [('work', 'office', "Temir yo'l idorasi", 'Контора железной дороги', "TEMIR YO'L IDORASI")], 'sohil_yangi_idora': [('work', 'office', "Ma'muriy bino", 'Административное здание', "MA'MURIY BINO")],
    'depo_avtobaza': [('work', 'craft', 'Avtobaza', 'Автобаза', 'AVTOBAZA')], 'depo_zavod': [('work', 'plant', "Ta'mirlash zavodi", 'Ремонтный завод', "TA'MIRLASH ZAVODI")], 'zavod_un_zavodi': [('work', 'plant', 'Un zavodi', 'Мукомольный завод', 'UN ZAVODI')],
    'zavod_toqimachilik': [('work', 'plant', "To'qimachilik fabrikasi", 'Текстильная фабрика', "TO'QIMACHILIK FABRIKASI")], 'zavod_davlat_xizmatlari': [('work', 'paper', 'Davlat xizmatlari markazi', 'Центр госуслуг', 'DAVLAT XIZMATLARI MARKAZI')],
    'gul3_imperial': [('cafe', 'cafe', 'Imperial', 'Ресторан Imperial', 'IMPERIAL')], 'gul3_marokand': [('cafe', 'cafe', 'Marokand', 'Кафе Marokand', 'MAROKAND')], 'gul3_piramida': [('cafe', 'cafe', 'Piramida', 'Ресторан Piramida', 'PIRAMIDA')], 'gul3_oshxonalar': [('cafe', 'osh', 'Rayhon', 'Кафе Rayhon', 'RAYHON')],
    'jshoh_kafe_aladdin': [('cafe', 'cafe', 'Aladdin', 'Кафе Aladdin', 'ALADDIN')], 'maktab16_jaxon': [('cafe', 'cafe', 'Jahon kafe', 'Кафе Jahon', 'JAHON KAFE')], 'chinor_tarona_restoran': [('cafe', 'cafe', 'Tarona', 'Ресторан Tarona', 'TARONA')], 'buny_yangi_zamin': [('cafe', 'cafe', 'Yangi Zamin', 'Ресторан Yangi Zamin', 'YANGI ZAMIN')],
    'inst_mumtoz_restoran': [('cafe', 'cafe', 'Mumtoz', 'Ресторан Mumtoz', 'Mumtoz')], 'mikro5_kafelar': [('cafe', 'cafe', 'Tojmahal', 'Кафе Tojmahal', 'TOJMAHAL')], 'mikro5_minoralar': [('cafe', 'cafe', 'Maskan', 'Ресторан Maskan', 'MASKAN RESTORANI')], 'mikro7_kafelar': [('cafe', 'cafe', 'Al Jasur', 'Кафе Al Jasur', 'AL JASUR')],
    'mx18_vstrecha': [('cafe', 'cafe', 'Vstrecha', 'Ресторан Vstrecha', 'VSTRECHA')], 'gum_kafe_banklar': [('cafe', 'cafe', 'Qizilqum kafesi', 'Кафе Qizilqum', 'QIZILQUM KAFESI')], 'chinor_dokonlar': [('cafe', 'osh', 'Durdona choyxonasi', 'Чайхана Durdona', 'DURDONA')], 'vosxod_turkiston': [('cafe', 'cafe', 'Turkiston', 'Ресторан Turkiston', 'TURKISTON')],
    'galaba_bogcha': [('kinder', 'kinder', "Bolalar bog'chasi", 'Детский сад', "BOLALAR BOG'CHASI")], 'gul3_bogcha': [('kinder', 'kinder', "Bog'cha", 'Детский сад', '')], 'vyol_bogcha': [('kinder', 'kinder', "Quyosh bog'chasi", 'Детский сад Quyosh', '')], 'jshoh_bogcha_tabassum': [('kinder', 'kinder', "Tabassum bog'chasi", 'Детский сад Tabassum', "TABASSUM BOG'CHASI")],
    'mikro7_bogcha_binafsha': [('kinder', 'kinder', "Binafsha bog'chasi", 'Детский сад Binafsha', "BINAFSHA BOG'CHASI")], 'mikro7_bogcha_kamalak': [('kinder', 'kinder', "Kamalak bog'chasi", 'Детский сад Kamalak', "KAMALAK BOG'CHASI")], 'chinor_bogcha_ertak': [('kinder', 'kinder', "Ertak bog'chasi", 'Детский сад Ertak', "ERTAK BOG'CHASI")],
    'mikro7_quyoshli_bolalik': [('kinder', 'kinder', 'Quyoshli bolalik', 'Детский сад Quyoshli bolalik', 'QUYOSHLI BOLALIK')], 'maktab16_bogcha_13': [('kinder', 'kinder', "13-bog'cha", 'Детский сад № 13', 'KICHKINTOY 13')],
}
NUMBER = re.compile(r"^(\d+)(?:-SON|-BOLALAR)? ?-?BOG'CHA(SI)?$")      # 22-SON BOG'CHA, 15-BOLALAR BOG'CHASI
BIG = {'park': 5, 'bazaar': 4}      # у больших мест несколько точек входа
PRIVATE = re.compile(r'_(uy|hovli|hovlilar|hovlilari|hovlilar_\w+|xovli|uylar5|kichik_uylar)(_|$)')     # частные дома: калитки на улицу
ALIAS = re.compile(r'^(kino_uylar|gul3_uy|yosh_uylar)')      # тоже дома, но входы в них даёт places.json
UZ_CYR = {'Барака': 'Baraka', 'Зарафшон': 'Zarafshon', 'Нур': 'Nur', 'Дўстлик': "Do'stlik", 'Баҳор': 'Bahor', 'Қуёш': 'Quyosh'}
PLACES = {'FoodShop': ('shop', 'food', "{}", 'Магазин «{}»'), 'Cafe': ('cafe', 'cafe', '{} kafesi', 'Кафе «{}»'), 'CarShowroom': ('salon', 'salon', '{} avtosaloni', 'Автосалон «{}»'),
          'Tsum': ('shop', 'mall', 'TSUM', 'ЦУМ'), 'Farhod': ('park', 'show', 'Farhod saroyi', 'Дворец «Фарход»'), 'SportPalace': ('sport', 'gym', 'Sport saroyi', 'Дворец спорта'), 'NewYearSquare': ('park', 'show', 'Yangi yil maydoni', 'Площадь с ёлкой')}
# двери старого центра (npc_poi.json): имя -> цель
DOORS = {'Кафе "Мажор"': ('cafe', 'cafe', 'Major kafesi', 'Кафе «Мажор»'), 'Кафе Тадж Махал': ('cafe', 'cafe', 'Toj Mahal kafesi', 'Кафе «Тадж-Махал»'), 'Магазин "Davron Market"': ('shop', 'food', 'Davron Market', 'Davron Market'),
         'Кафе "Мухаббат"': ('cafe', 'cafe', 'Muhabbat kafesi', 'Кафе «Мухаббат»'), 'Кафе Ширин': ('cafe', 'cafe', 'Shirin kafesi', 'Кафе «Ширин»'), 'Кафе "Клубничка"': ('cafe', 'cafe', 'Klubnichka kafesi', 'Кафе «Клубничка»'),
         'Навоийский областной филиал Ипотекабанк': ('bank', 'bank', 'Ipoteka bank', 'Ипотека-банк'), 'Инфин Банк': ('bank', 'bank', 'Infin bank', 'Инфин-банк'), 'Банк': ('bank', 'bank', 'Bank', 'Банк'),
         'Хокимият Навоийской области': ('work', 'office', 'Viloyat hokimligi', 'Областной хокимият'), 'Дворец спорта ФСК "Согдиана"': ('sport', 'gym', 'Sport saroyi', 'Дворец спорта'),
         'Музыкальная школа': ('study', 'course', 'Musiqa maktabi', 'Музыкальная школа'), 'ЦУМ': ('shop', 'mall', 'TSUM', 'ЦУМ'), 'Маркет': ('shop', 'food', 'Market', 'Маркет'), 'Кафе': ('cafe', 'cafe', 'Kafe', 'Кафе'), 'Аптека': ('shop', 'med', 'Dorixona', 'Аптека'),
         'Нон': ('shop', 'bread', "Non do'koni", 'Хлебный'), 'Стоматология': ('clinic', 'tooth', 'Stomatologiya', 'Стоматология'), 'Ресторан': ('cafe', 'cafe', 'Restoran', 'Ресторан'), 'Бассейн «Дельфин»': ('sport', 'pool', 'Delfin', 'Бассейн «Дельфин»'),
         'Детский сад': ('kinder', 'kinder', "Bog'cha", 'Детский сад'), 'Магазин на проспекте': ('shop', 'food', "Do'kon", 'Магазин на проспекте'), 'Торговый центр': ('shop', 'mall', 'Savdo markazi', 'Торговый центр'),
         'Детский сад на Галаба': ('kinder', 'kinder', "Bog'cha", 'Детский сад'), 'Горный университет': ('study', 'uni', 'Konchilik universiteti', 'Горный университет'), 'Мечеть': ('mosque', 'mosque', 'Alisher Navoiy masjidi', 'Мечеть Алишера Навои')}


def read(f): return json.load(open(f, encoding='utf-8'))


class Foot:
    """тротуары как в FootGraph.ensure (foot_graph.gd): те же узлы и номера, метры. nodes[0] пустой"""
    def __init__(self, root=ROOT):
        g = read(root / 'assets/data/foot_graph.json'); self.pos = [(0., 0., 0.)] + [(n[0] * S, n[1] * S, n[2] * S) for n in g['nodes']]
        self.adj = [dict() for _ in self.pos]      # сосед -> переход ли
        L = g['links']
        for a, b, f in L:
            if a and b: self.adj[a][b] = self.adj[b][a] = bool(f % 2)
        def close(rows):
            for i in rows:
                a, b, _ = L[int(i) - 1]; self.adj[a].pop(b, None); self.adj[b].pop(a, None)
        blocks = read(root / 'assets/data/road_blocks.json'); close(blocks.get('foot', [])); self.walks(blocks.get('walks', []), root)
        f = root / 'assets/blocks/schools.json'
        if f.exists(): close(read(f).get('foot', []))
        foot = read(root / 'assets/data/signals.json').get('foot', {}); close(foot.get('close', [])); first = len(self.pos)
        for x, z in foot.get('nodes', []): self.add(x, z)
        for l in foot.get('links', []):
            a, b = (int(v) if v > 0 else first - int(v) - 1 for v in l[:2])
            if b not in self.adj[a]: self.adj[a][b] = self.adj[b][a] = bool(l[2])
        self.group()

    def join(self, links):
        """связки из npc_links.json, как FootGraph._add_joins"""
        tree = spatial.cKDTree([(self.pos[i][0], self.pos[i][2]) for i in self.live]); new = {}
        def at(x, z):
            d, j = tree.query((x, z)); k = (x, z)
            if d < .3: return self.live[j]
            if k not in new: new[k] = self.add(x, z)
            return new[k]
        for x, z, u, v, over in links:
            a, b = at(x, z), at(u, v)
            if a != b and b not in self.adj[a]: self.adj[a][b] = self.adj[b][a] = bool(over)
        self.group()

    def add(self, x, z): self.pos.append((float(x), WALK_Y, float(z))); self.adj.append({}); return len(self.pos) - 1

    def walks(self, runs, root):
        r = read(root / 'assets/data/road_graph.json'); N = np.array([n[:2] for n in r['nodes']], float) * S; E = np.array([l[:2] for l in r['links']], int) - 1
        p, q = N[E[:, 0]], N[E[:, 1]]; mid = spatial.cKDTree((p + q) / 2); far = float(np.hypot(*(p - q).T).max() / 2 + WALK_JOIN)
        def over(a, b):
            """отрезок пересекает ось дороги"""
            i = np.array(mid.query_ball_point(a, far), int)
            if not len(i): return False
            c = lambda o, u, v: (u[..., 0] - o[..., 0]) * (v[..., 1] - o[..., 1]) - (u[..., 1] - o[..., 1]) * (v[..., 0] - o[..., 0])
            a, b = np.array(a), np.array(b); P, Q = p[i], q[i]
            return bool(((c(a, b, P) * c(a, b, Q) <= 0) & (c(P, Q, a[None]) * c(P, Q, b[None]) <= 0)).any())
        ends = []
        for run in runs:
            ids = [self.add(x, z) for x, z in run]
            for a, b in zip(ids, ids[1:]): self.adj[a][b] = self.adj[b][a] = False
            ends += [(ids[0], ids[0], ids[-1]), (ids[-1], ids[0], ids[-1])]
        live = [i for i in range(1, len(self.pos)) if self.adj[i]]; T = spatial.cKDTree([(self.pos[i][0], self.pos[i][2]) for i in live])
        for e, first, last in ends:
            at = (self.pos[e][0], self.pos[e][2])
            for j in sorted(T.query_ball_point(at, WALK_JOIN), key=lambda j: math.dist(at, T.data[j])):
                o = live[j]
                if not first <= o <= last and not over(at, tuple(T.data[j])): self.adj[e].setdefault(o, False); self.adj[o].setdefault(e, False); break

    def group(self):
        """part[узел]: номер связного куска, 1 самый большой; near(): ближний живой узел"""
        self.part = [0] * len(self.pos); sizes = []
        for s in range(1, len(self.pos)):
            if self.part[s] or not self.adj[s]: continue
            mark = len(sizes) + 1; todo = [s]; self.part[s] = mark; n = 0
            while todo:
                a = todo.pop(); n += 1
                for b in self.adj[a]:
                    if not self.part[b]: self.part[b] = mark; todo.append(b)
            sizes.append(n)
        order = {m + 1: k + 1 for k, m in enumerate(sorted(range(len(sizes)), key=lambda m: -sizes[m]))}
        self.part = [order.get(m, 0) for m in self.part]; self.sizes = sorted(sizes, reverse=True)
        self.live = [i for i in range(1, len(self.pos)) if self.adj[i]]; self.tree = spatial.cKDTree([(self.pos[i][0], self.pos[i][2]) for i in self.live])

    def around(self, x, z, r): return [self.live[j] for j in self.tree.query_ball_point((x, z), r)]


def box(x, z, yaw, L, W):
    c, s = math.cos(yaw), math.sin(yaw); return shapely.Polygon([(x + a * L / 2 * c + b * W / 2 * s, z - a * L / 2 * s + b * W / 2 * c) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))])


def walls():
    """всё твёрдое на высоте тела: собранная карта, районы, дома из blocks, школы. Дерево прямоугольников shapely"""
    hf = ROOT / 'assets/districts/hide.json'; hid = road_audit.hidden(read(hf) if hf.exists() else {}); out = []
    for kind in ('map', 'districts'):
        d = ROOT / 'assets' / kind
        if not (d / 'index.json').exists(): continue
        for name in read(d / 'index.json')['chunks']:
            if not (d / f'{name}.nvm').exists(): continue
            a = road_audit.boxes(d, name, (0, 0) if name.endswith('big') else tuple(int(v) * 64. for v in name.split('_')))
            if not len(a): continue
            R = a[:, [0, 1, 2, 4, 5, 6, 8, 9, 10]].reshape(-1, 3, 3); h = np.abs(a[:, 12:15]) / 2; ey = (np.abs(R[:, 1]) * h).sum(1); y = a[:, 7]
            ok = (y - ey < road_audit.ROAD + road_audit.HIGH) & (y + ey > road_audit.ROAD + road_audit.LOW)
            if kind == 'map': ok &= ~np.array([hid(x, z) for x, z in a[:, [3, 11]]], bool)
            R, h, c = R[ok], h[ok], a[ok][:, [3, 11]]
            # тень коробки на землю: восемь углов, выпуклая оболочка
            k = np.array([[i, j, l] for i in (-1, 1) for j in (-1, 1) for l in (-1, 1)], float); v = np.einsum('nij,nkj->nki', R, h[:, None] * k[None])[:, :, [0, 2]] + c[:, None]
            out += list(shapely.convex_hull(shapely.multipoints(v.reshape(-1, 2), indices=np.repeat(np.arange(len(v)), 8)))) if len(v) else []
    f = ROOT / 'assets/blocks/places.json'; own = ROOT / 'assets/blocks/own.json'
    for c in (read(f)['cells'].values() if f.exists() else ()): out += [box(r[2], r[4], r[5], r[6], r[7]) for r in c]
    for c in (read(own)['cells'].values() if own.exists() else ()): out += [box(h['x'], h['z'], h['yaw'], h['length'], h['width']) for h in c]
    f = ROOT / 'assets/blocks/schools.json'
    for s in (read(f)['schools'] if f.exists() else ()): out.append(box(s['x'], s['z'], s['yaw'], 66. if s['kind'] == 'M' else 48., 15.6))
    return shapely.STRtree(out)


class Solid:
    """стены и дороги: прокладывает новые дорожки в обход домов по клеткам CLOSE"""
    def __init__(self, foot):
        self.foot, self.tree, self.lines = foot, walls(), []
        r = read(DATA / 'road_graph.json'); N = np.array([n[:2] for n in r['nodes']], float) * S; L = r['links']
        ln = shapely.linestrings([[N[l[0] - 1], N[l[1] - 1]] for l in L]); self.road = shapely.STRtree(shapely.buffer(ln, [((l[2] + l[3]) * l[4] + l[5]) * S / 2 + .3 for l in L], cap_style='flat'))

    def on(self, tree, p, d=0.):
        out = np.zeros(len(p), bool); q = shapely.points(p); out[(tree.query(q, 'dwithin', distance=d) if d else tree.query(q, 'intersects'))[0]] = True; return out

    def free(self, two): return not len(self.tree.query(shapely.LineString(two), 'dwithin', distance=BODY))

    def way(self, start, goals, wide):
        """дорожка [(x, z, по дороге ли)] от точки до самого дешёвого узла goals; [] если не пройти. Окно wide м вокруг старта"""
        GRID = CLOSE if wide < 150 else CLOSE * 1.5; n = int(wide / GRID); g = np.stack(np.meshgrid(np.arange(-n, n + 1), np.arange(-n, n + 1), indexing='ij'), -1).reshape(-1, 2) * GRID + np.array(start); W = 2 * n + 1
        shut = self.on(self.tree, g, BODY); road = self.on(self.road, g); cost = np.where(road, 5., 1.)
        c0 = n * W + n; near = np.hypot(*(g - start).T); shut &= near > 2.5          # старт у самой двери
        T = [i for i in goals if abs(self.foot.pos[i][0] - start[0]) < wide - GRID and abs(self.foot.pos[i][2] - start[1]) < wide - GRID]
        if not T: return [], 0
        at = np.array([[self.foot.pos[i][0], self.foot.pos[i][2]] for i in T]); k = np.rint((at - g[0]) / GRID).astype(int); cell = k[:, 0] * W + k[:, 1]
        idx = np.arange(W * W).reshape(W, W); A, B, D = [], [], []
        for dx, dz in ((1, 0), (0, 1), (1, 1), (1, -1)):
            a = idx[:W - dx, max(0, -dz):W - max(0, dz)].ravel(); b = a + dx * W + dz; ok = ~shut[a] & ~shut[b]; a, b = a[ok], b[ok]
            A.append(a); B.append(b); D.append((cost[a] + cost[b]) / 2 * GRID * math.hypot(dx, dz))
        m = sparse.csr_matrix((np.concatenate(D), (np.concatenate(A), np.concatenate(B))), (W * W, W * W))
        dist, prev = csgraph.dijkstra(m, False, c0, return_predecessors=True); best = int(np.argmin(dist[cell]))
        if not np.isfinite(dist[cell[best]]): return [], 0
        path = [int(cell[best])]
        while path[-1] != c0: path.append(int(prev[path[-1]]))
        path.reverse(); return self.pull(g[path], road[path], start, at[best]), T[best]

    def pull(self, p, road, start, end):
        """клетки -> редкие точки: прямо, пока не задевает стену; переход через дорогу отдельным прямым куском"""
        p = [tuple(start)] + [tuple(q) for q in p[1:-1]] + [tuple(end)]; road = [False] + list(road[1:-1]) + [False]; cuts = [0]
        for i in range(1, len(p)):
            if road[i] and not road[i - 1]: cuts.append(i - 1)
            if not road[i] and road[i - 1]: cuts.append(i)
        cuts = sorted(set(cuts + [len(p) - 1])); out = [(*p[0], 0)]
        for a, b in zip(cuts, cuts[1:]):
            over = any(road[a + 1:b])
            i = a
            while i < b:
                j = b
                while j > i + 1 and len(self.tree.query(shapely.LineString([p[i], p[j]]), 'dwithin', distance=BODY)) : j -= 1
                k = 1 if over else max(1, math.ceil(math.dist(p[i], p[j]) / STEP))
                out += [(p[i][0] + (p[j][0] - p[i][0]) * t / k, p[i][1] + (p[j][1] - p[i][1]) * t / k, int(over)) for t in range(1, k + 1)]; i = j
        return out

    def lay(self, start, wide, node=0):
        """новая дорожка от точки (или узла node) до главного куска; узел у её начала, 0: не вышло"""
        main = [i for i in self.foot.around(*start, wide * 1.42) if self.foot.part[i] == 1]; way, last = self.way(start, main, wide)
        if not way: return 0
        ids = [node or self.foot.add(*np.round(way[0][:2], 2))] + [self.foot.add(*np.round(q[:2], 2)) for q in way[1:-1]] + [last]
        for a, b, q in zip(ids, ids[1:], way[1:]):
            if a == b: continue
            self.foot.adj[a][b] = self.foot.adj[b][a] = bool(q[2]); p, r = self.foot.pos[a], self.foot.pos[b]; self.lines.append([round(p[0], 2), round(p[2], 2), round(r[0], 2), round(r[2], 2), q[2]])
        return ids[0]


def pave(foot, solid, town):
    """новые дорожки: от больших отрезанных кусков, от школ и от важных зданий, рядом с которыми тротуара нет"""
    main = spatial.cKDTree([(foot.pos[i][0], foot.pos[i][2]) for i in foot.live if foot.part[i] == 1]); done = []; groups = collections.defaultdict(list)
    for i in foot.live: groups[foot.part[i]].append(i)
    for k, ids in sorted(groups.items()):
        if k == 1 or len(ids) < PIECE: continue
        d = main.query([(foot.pos[i][0], foot.pos[i][2]) for i in ids])[0]; order = np.argsort(d); i = ids[int(order[0])]
        if d[order[0]] < FAR: done.append((f'кусок {len(ids)}', bool(solid.lay((foot.pos[i][0], foot.pos[i][2]), float(d[order[0]]) + 70, i))))
    foot.group(); f = ROOT / 'assets/blocks/schools.json'
    def reach(name, x, z, less):
        near = [math.hypot(foot.pos[i][0] - x, foot.pos[i][2] - z) for i in foot.around(x, z, FAR) if foot.part[i] == 1]
        if not near or min(near) > less: done.append((name, bool(solid.lay((x, z), (min(near) if near else FAR) + 60)))); foot.group()
    for s in (read(f)['schools'] if f.exists() else ()): v = math.sin(s['yaw']), math.cos(s['yaw']); reach(s['id'], s['x'] + v[0] * SCHOOL, s['z'] + v[1] * SCHOOL, 6.)
    for name, rows in FOLDERS.items():
        if name not in town.b: continue
        w, signs = town.b[name]
        for kind, _, _, _, word in rows:
            s = next((s for s in signs if word and s[0] == word), None)
            if s:
                reach(name, s[1] + s[3] * 1.5, s[2] + s[4] * 1.5, REACH - 3)
                if not done or done[-1] != (name, False): continue      # вывеска внутри двора или зала: тогда от края здания
                done.pop()
            if not len(w): continue
            t = spatial.cKDTree([(foot.pos[i][0], foot.pos[i][2]) for i in foot.live if foot.part[i] == 1]); c = shapely.union_all([box(*q[:3], 2 * q[3], 2 * q[4]).buffer(1.5) for q in w]); e = np.array(shapely.get_coordinates(shapely.segmentize(c, 4.)))
            e = e[~solid.on(solid.tree, e, BODY)]
            if len(e): d = t.query(e)[0]; q = e[int(d.argmin())]; reach(name, *q, REACH - 5)
    for x, z in work_spots(): reach('работа', x, z, REACH - 5)
    print('новых дорожек', sum(ok for _, ok in done), 'не вышло', [n for n, ok in done if not ok], 'метров', round(sum(math.dist(l[:2], l[2:4]) for l in solid.lines)), 'куски', foot.sizes[:8])
    return solid.lines


def work_spots():
    """ворота трёх строек, пожарная часть и участок милиции, метры"""
    w = {k: read(ROOT / f'assets/work/{k}/place.json') for k in ('build', 'fire', 'police')}
    return [turned(s, w['build']['points']['gate']) for s in w['build']['sites']] + [turned(w['fire'], [4, 0, 19]), turned(w['police'], w['police']['points']['street'])]


def turned(p, q): a = math.radians(p['yaw']); return p['x'] + q[0] * math.cos(a) + q[2] * math.sin(a), p['z'] - q[0] * math.sin(a) + q[2] * math.cos(a)


def stitch(foot):
    """связки между кусками тротуаров [x, z, x, z, через дорогу ли]: сначала вдоль, потом поперёк дорог, самые короткие и не сквозь стены.
    Через дорогу лучше у зебры и у тихих улиц: такая связка для людей обычный переход, машин они ждут"""
    solid = Solid(foot); par = list(range(len(foot.sizes) + 1)); out = []; was = len(foot.sizes)
    def root(a):
        while par[a] != a: par[a] = par[par[a]]; a = par[a]
        return a
    P, q, over, cost = nearby(foot, solid)
    for k in np.argsort(cost, kind='stable'):
        i, j = foot.live[q[k, 0]], foot.live[q[k, 1]]; a, b = root(foot.part[i]), root(foot.part[j])
        if a == b or not solid.free(P[q[k]]): continue
        par[a] = b; foot.adj[i][j] = foot.adj[j][i] = bool(over[k]); out.append([*P[q[k, 0]].round(2).tolist(), *P[q[k, 1]].round(2).tolist(), int(over[k])])
    foot.group(); print('связок', len(out), 'из них через дорогу', sum(l[4] for l in out), 'кусков было', was, 'стало', len(foot.sizes), foot.sizes[:10], 'узлов вне главного', sum(foot.sizes[1:]))
    return out, solid


def nearby(foot, solid):
    """пары узлов, которые можно связать прямо: (места, пары, через дорогу ли, цена). Через большую дорогу не у зебры дорого"""
    P = np.array([(foot.pos[i][0], foot.pos[i][2]) for i in foot.live]); q = spatial.cKDTree(P).query_pairs(OVER, output_type='ndarray'); r = read(DATA / 'road_graph.json')
    N = np.array([n[:2] for n in r['nodes']], float) * S; axis = shapely.STRtree(shapely.linestrings([[N[l[0] - 1], N[l[1] - 1]] for l in r['links']])); quiet = np.array([l[6] < 1 for l in r['links']])
    part = np.array([foot.part[i] for i in foot.live]); end = np.array([len(foot.adj[i]) < 2 for i in foot.live]); q = q[(part[q[:, 0]] != part[q[:, 1]]) | end[q[:, 0]] | end[q[:, 1]]]
    line = shapely.linestrings(P[q]); far = shapely.length(line); i, j = axis.query(line, 'intersects'); over = np.zeros(len(q), bool); over[i] = True; big = np.zeros(len(q), bool); big[i[~quiet[j]]] = True
    close = spatial.cKDTree([z[:2] for z in read(DATA / 'signals.json')['zebras']]).query(shapely.get_coordinates(shapely.centroid(line)))[0] < 14
    cost = far + np.where(over, 40, 0) + np.where(big & ~close, 60, 0); ok = far < np.where(over, OVER, JOIN); return P, q[ok], over[ok], cost[ok]


def shorten(foot, solid):
    """тупики: если сосед рядом, а обходить до него далеко, связать напрямую. Иначе люди идут к цели петлями"""
    P, q, over, cost = nearby(foot, solid); out = []; todo = collections.defaultdict(list)
    for k in np.argsort(cost, kind='stable'): todo[cost[k] // 2].append(k)
    def around(a, b, most):
        """обход по тротуарам короче most"""
        seen = {a: 0.}; heap = [(0., a)]
        while heap:
            d, i = heapq.heappop(heap)
            if i == b: return True
            if d > seen[i]: continue
            for j in foot.adj[i]:
                e = d + math.dist(foot.pos[i], foot.pos[j])
                if e < most and e < seen.get(j, 1e9): seen[j] = e; heapq.heappush(heap, (e, j))
        return False
    for c in sorted(todo):
        for k in todo[c]:
            i, j = foot.live[q[k, 0]], foot.live[q[k, 1]]
            if foot.part[i] != foot.part[j] or j in foot.adj[i] or around(i, j, max(DETOUR * math.dist(P[q[k, 0]], P[q[k, 1]]), 200. if over[k] else 45.)) or not solid.free(P[q[k]]): continue
            foot.adj[i][j] = foot.adj[j][i] = bool(over[k]); out.append([*P[q[k, 0]].round(2).tolist(), *P[q[k, 1]].round(2).tolist(), int(over[k])])
    print('спрямлений', len(out), 'из них через дорогу', sum(l[4] for l in out)); return out


class Town:
    """здания Умара на карте: {файл: (стены [ось X, ось Z, полуразмеры, середина], вывески [(текст, x, z, nx, nz)])}"""
    def __init__(self):
        import districts
        self.b = {}
        for p in districts.districts() + city_new.places():
            Y = city_new.turn(0, p['yaw'], 0); o = np.array([p['x'], p.get('y', 0), p['z']])
            for name in p['files']:
                f = ROOT / f'inbox/buildings/{name}/{name}.json'
                if not f.exists() or name in self.b: continue
                d = read(f); q = [w for g in d['GROUPS'] for w in g['parts'] if len(w) > 7 and w[1] * S > 1.2 and max(w[0], w[2]) * S > 1.5 and (w[4] - w[1] / 2) * S < 1.5]
                walls = [(*(Y @ np.array(w[3:6], float) * S + o)[[0, 2]], math.radians(p['yaw'] + (w[9] if len(w) > 9 and w[9] else 0)), w[0] * S / 2, w[2] * S / 2) for w in q]
                signs = []
                for s in d['SIGNS']:
                    a = math.radians(s[3]) + math.pi; n = Y @ np.array([math.sin(a), 0, math.cos(a)]); c = Y @ np.array(s[:3], float) * S + o
                    signs.append((' '.join(str(s[6]).split('\n')).strip(), float(c[0]), float(c[2]), float(n[0]), float(n[2])))
                self.b[name] = (np.array(walls, float).reshape(-1, 5), signs)

    def edge(self, name, x, z):
        """(расстояние до ближней стены здания, точка на ней)"""
        w = self.b[name][0]
        if not len(w): return 1e9, (x, z)
        c, s = np.cos(w[:, 2]), np.sin(w[:, 2]); dx, dz = x - w[:, 0], z - w[:, 1]      # ось X детали: (cos, -sin), ось Z: (sin, cos)
        u, v = np.clip(dx * c - dz * s, -w[:, 3], w[:, 3]), np.clip(dx * s + dz * c, -w[:, 4], w[:, 4])
        px, pz = w[:, 0] + u * c + v * s, w[:, 1] - u * s + v * c; d = np.hypot(px - x, pz - z); i = int(d.argmin())
        return float(d[i]), (float(px[i]), float(pz[i]))


class Goals:
    def __init__(self, foot): self.f, self.rows, self.count, self.near, self.lost = foot, [], collections.Counter(), collections.defaultdict(list), collections.Counter()

    def node(self, x, z, nx=0., nz=0.):
        """узел у двери: ближний в главном куске тротуаров, лучше с той стороны, куда смотрит дверь"""
        best, bd = 0, 1e9
        for i in self.f.around(x, z, REACH):
            p = self.f.pos[i]; d = math.hypot(p[0] - x, p[2] - z)
            if self.f.part[i] != 1 or self.count[i] >= PER_NODE or all(self.f.adj[i].values()): continue
            if (p[0] - x) * nx + (p[2] - z) * nz < -.5: d += 15
            if d < bd: best, bd = i, d
        return best

    def add(self, kind, tag, uz, ru, node, at=None, hours=0, gap=SAME):
        if not node: self.lost[kind] += 1; return False
        x, y, z = self.f.pos[node]
        if any(math.hypot(x - a, z - b) < gap for a, b in self.near[kind, tag, uz]): return False
        self.near[kind, tag, uz].append((x, z)); self.count[node] += 1
        g = {'kind': kind, 'tag': tag, 'uz': uz, 'ru': ru, 'x': round(x, 2), 'y': round(y, 2), 'z': round(z, 2), 'hours': HOURS[kind] if hours == 0 else hours, 'door': kind not in OPEN}
        if at and kind not in OPEN and math.hypot(at[0] - x, at[1] - z) > .5: g['at'] = [round(at[0], 2), round(at[1], 2)]
        self.rows.append(g); return True

    def spot(self, row, x, z, nx=0., nz=0., **k):
        """цель у двери или вывески: дверь на FREE перед стеной"""
        at = (x + nx * FREE, z + nz * FREE); return self.add(*row, self.node(*at, nx, nz), at, **k)


def houses(goals):
    """подъезды из places.json (дома типа U: шахты из own.json) и единые школы"""
    f = ROOT / 'assets/blocks/places.json'; own = ROOT / 'assets/blocks/own.json'; H = ('home', 'home', 'Uyimiz', 'Наш дом')
    shafts = {h['id']: h for c in read(own)['cells'].values() for h in c} if own.exists() else {}
    for c in (read(f)['cells'].values() if f.exists() else ()):
        for r in c:
            i, t, x, _, z, yaw, L, W, _, n, yard = r[:11]
            if t == 'S': continue
            if i in shafts:
                h = shafts[i]; s, co = math.sin(h['yaw']), math.cos(h['yaw'])
                for q in h['shafts']:
                    a, b = q['x'] + (.61 if q['mirror'] else -.61), q['side'] * h['width'] / 2
                    goals.spot(H, h['x'] + co * a + s * b, h['z'] - s * a + co * b, s * q['side'], co * q['side'], gap=12)
                continue
            u, v = (math.cos(yaw) * yard, -math.sin(yaw) * yard), (math.sin(yaw) * yard, math.cos(yaw) * yard)      # вдоль дома и во двор
            if t == 'P5': w = L / n; at = 6.4 * (w - 2.6) / 14.8 + 1.3 - w / 2 - .61; xs = [-L / 2 + w * (k + .5) + (-at if k % 2 else at) for k in range(n)]
            else: xs = [-L / 4, L / 4] if L > 40 else [0.]
            for a in xs: goals.spot(H, x + u[0] * a + v[0] * W / 2, z + u[1] * a + v[1] * W / 2, *v, gap=12)
    f = ROOT / 'assets/blocks/schools.json'
    for s in (read(f)['schools'] if f.exists() else ()):
        v = math.sin(s['yaw']), math.cos(s['yaw']); own_ = 'PREZIDENT' in s['title']
        row = ('study', 'school', 'Prezident maktabi', 'Президентская школа') if own_ else ('study', 'school', f"{s['n']}-maktab", f"Школа № {s['n']}") if s['title'][0].isdigit() else ('study', 'school', 'Maktab', 'Школа')
        goals.spot(row, s['x'] + v[0] * (SCHOOL - FREE), s['z'] + v[1] * (SCHOOL - FREE), *v)


def buildings(goals, town):
    """имена из таблиц: здания целиком, потом вывески"""
    for name, rows in FOLDERS.items():
        if name not in town.b: print('нет на карте', name); continue
        walls, signs = town.b[name]
        for kind, tag, uz, ru, word in rows:
            row = (kind, tag, uz, ru); s = next((s for s in signs if s[0] == word), None) if word else None
            if s and goals.spot(row, *s[1:]): continue
            box = walls[:, :2] if len(walls) else np.array([s[1:3] for s in signs]).reshape(-1, 2)
            if not len(box): print('нет стен', name); continue
            near = sorted((town.edge(name, goals.f.pos[i][0], goals.f.pos[i][2]) + (i,) for i in goals.f.around(*(box.min(0) + box.max(0)) / 2, float(np.hypot(*(box.max(0) - box.min(0)))) / 2 + REACH)
                           if goals.f.part[i] == 1 and goals.count[i] < PER_NODE and not all(goals.f.adj[i].values())), key=lambda q: (max(0., q[0] - 6) if kind in BIG else q[0], q[2]))
            done = 0
            for d, at, i in near:
                if d > REACH or done >= BIG.get(kind, 1): break
                x, _, z = goals.f.pos[i]; k = max(0., d - FREE) / max(d, .01)
                done += goals.add(*row, i, (x + (at[0] - x) * k, z + (at[1] - z) * k), gap=60 if kind in BIG else SAME)
            if not done and not any(math.hypot(*(np.array(q) - (box.min(0) + box.max(0)) / 2)) < 150 for q in goals.near[kind, tag, uz]): print('далеко от тротуара', name, uz)
    for name in sorted(town.b):
        for s in town.b[name][1]:
            row = SIGNS.get(s[0]); m = NUMBER.match(s[0])
            if m: row = ('kinder', 'kinder', f"{m[1]}-bog'cha", f'Детский сад № {m[1]}')
            if row: goals.spot(row, *s[1:])


def rest(goals):
    """заведения, остановки и двери старого центра, места работ, супермаркет"""
    for p in read(DATA / 'places.json'):
        if p['kind'] in PLACES:
            kind, tag, uz, ru = PLACES[p['kind']]; a = math.radians(p['yaw']); half = {'CarShowroom': 8.5, 'FoodShop': 6., 'Cafe': 6.}.get(p['kind'], 0.); n = (math.sin(a), math.cos(a))
            clean = p['name'].translate(str.maketrans('ўқҳғЎҚҲҒ', 'укхгУКХГ'))
            goals.spot((kind, tag, uz.format(UZ_CYR.get(p['name'], '')), ru.format(clean)), p['x'] + n[0] * half, p['z'] + n[1] * half, *n)
    skip = set(read(DATA / 'district_life.json').get('skip_poi', []))
    for p in read(DATA / 'npc_poi.json'):
        x, z = p['x'] * S, p['z'] * S
        if p['id'] in skip: continue
        if p['kind'] == 'door' and p['name'] in DOORS: goals.spot(DOORS[p['name']], x, z)
        elif p['kind'] == 'stop': goals.spot(('stop', 'stop', 'Bekat', 'Остановка'), x, z)
        elif p['kind'] == 'home': goals.spot(('home', 'home', 'Uyimiz', 'Наш дом'), x, z, gap=12)
    *sites, fire, police = work_spots()
    for q in sites: goals.spot(('work', 'site', 'Qurilish', 'Стройка'), *q, hours=[7, 18])
    goals.spot(('work', 'office', "O't o'chirish qismi", 'Пожарная часть'), *fire); goals.spot(('work', 'paper', "Ichki ishlar bo'limi", 'Отдел милиции'), *police)
    f = ROOT / 'assets/korzinka/shop.json'
    if f.exists():
        d = read(f); p = d.get('place')
        if p: goals.spot(('shop', 'market', 'Korzinka', 'Korzinka'), *turned(p, [d['nodes']['street'][0], 0, d['nodes']['street'][1]]), hours=[8, 23])


def gates(goals, town):
    """частные дома: калитки там, где тротуар идёт вдоль стены или забора"""
    for name in sorted(town.b):
        if not PRIVATE.search(name) or ALIAS.match(name): continue
        w = town.b[name][0]
        if not len(w): continue
        lo, hi = w[:, :2].min(0), w[:, :2].max(0)
        for i in sorted(goals.f.around(*(lo + hi) / 2, float(np.hypot(*(hi - lo))) / 2 + 10)):
            if goals.f.part[i] != 1 or goals.count[i] or all(goals.f.adj[i].values()): continue
            x, _, z = goals.f.pos[i]; d, at = town.edge(name, x, z)
            if d < 9: k = max(0., d - FREE) / max(d, .01); goals.add('home', 'home', 'Uyimiz', 'Наш дом', i, (x + (at[0] - x) * k, z + (at[1] - z) * k), gap=30)


def empty(rows):
    """клетки жилого города, где в AROUND меньше LEAST целей: [(клетка, сколько, середина домов)]"""
    T = spatial.cKDTree([(g['x'], g['z']) for g in rows]); cells = collections.defaultdict(list)
    for c in read(ROOT / 'assets/blocks/places.json')['cells'].values():
        for r in c: cells[int(r[2] // CELL), int(r[4] // CELL)].append((r[2], r[4]))
    for p in read(DATA / 'npc_poi.json'):
        if p['kind'] == 'home': cells[int(p['x'] * S // CELL), int(p['z'] * S // CELL)].append((p['x'] * S, p['z'] * S))
    out = []
    for k, v in sorted(cells.items()):
        m = np.mean(v, 0); n = len(T.query_ball_point(m, AROUND))
        if n < LEAST: out.append((k, n, m.round().tolist()))
    return out, len(cells)


def main():
    foot = Foot(); links, solid = stitch(foot); town = Town(); links += pave(foot, solid, town); links += shorten(foot, solid); goals = Goals(foot)
    rest(goals); buildings(goals, town); houses(goals); gates(goals, town)
    n = collections.Counter()
    for g in goals.rows: n[g['kind']] += 1; g['id'] = f"g_{g['kind']}_{n[g['kind']]}"
    rows = [{'id': g.pop('id'), **g} for g in goals.rows]
    print('ЦЕЛЕЙ', len(rows), dict(n)); print('с дверью', sum('at' in g for g in rows), 'мимо тротуара', dict(goals.lost)); print('виды', dict(collections.Counter(g['kind'] + '/' + g['tag'] for g in rows)))
    if [k for k in KINDS if not n[k]]: raise SystemExit(f'СТОП: нет целей вида {[k for k in KINDS if not n[k]]}')
    bad, all_ = empty(rows); print('клеток жилого города', all_, 'из них пустых', len(bad), bad)
    if '--dry' in sys.argv: return
    LINKS.write_text('[\n' + ',\n'.join(json.dumps(l, separators=(',', ':')) for l in links) + '\n]\n', encoding='utf-8', newline='\n'); OUT.write_text('[\n' + ',\n'.join(json.dumps(g, ensure_ascii=False, separators=(',', ':')) for g in rows) + '\n]\n', encoding='utf-8', newline='\n'); print('записано', OUT.name, OUT.stat().st_size // 1024, 'КБ')


if __name__ == '__main__': main()
