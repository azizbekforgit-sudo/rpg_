#!/usr/bin/env python3
"""Пишет assets/data/work/fire.json: точки задач (считает из домов, школ и дорог) и реплики. Сначала spots.gd.
Точка «at» это место, куда ведёт метка: свободно, рядом есть где встать машине."""
import json, math, pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import numpy as np
from pick import Grid, ROOT, road
import park
S = json.load(open(ROOT / '.agents/work/spots.json')); G = Grid(-1300, 500, 600, 1900); GB = Grid(200, 900, -600, 0); GP = Grid(-850, -600, -180, 60); GC = Grid(0, 350, 0, 330)
r2 = lambda *p: [round(float(v), 2) for v in p]

def stand(g, x, z, a, b, room=1.0, way=0.0, toward=None):
    """свободная точка в кольце a..b вокруг x, z; ближе к toward"""
    best = None
    for r in np.arange(a, b + .1, .5):
        for t in range(48):
            px, pz = x + math.cos(t * math.pi / 24) * r, z + math.sin(t * math.pi / 24) * r
            if g.at(g.all, px, pz) < room or g.at(g.way, px, pz) < way: continue
            k = math.hypot(px - toward[0], pz - toward[1]) if toward is not None else r
            if best is None or k < best[0]: best = (k, px, pz)
    if best is None: raise SystemExit(f'нет свободного места у {x}, {z}')
    return r2(best[1], best[2])

def balcony(id_, floor):
    """точка на перилах балкона, наружу; балкон с самым свободным двором"""
    h = next(h for h in S['p5'] if h['id'] == id_); o = h['out']
    p = max(h['at'], key=lambda p: min(G.at(G.all, p[0] + o[0] * 7, p[2] + o[2] * 7), 4) - .01 * G.at(G.way, p[0], p[2]))
    return p, o, p[1] + .9 + 2.8 * (floor - 1)

def cat_tree(name, x, z, ground, reach, high):
    q = road(x, z)[1]; best = None
    for t in range(16):
        c, s = math.cos(t * math.pi / 8), math.sin(t * math.pi / 8)
        k = min(G.at(G.all, x + c * 7, z + s * 7), G.at(G.way, x + c * reach, z + s * reach) - 1.5)
        if best is None or k > best[0]: best = (k, c, s)
    c, s = best[1:]; cx, cz = x + c * reach, z + s * reach
    return dict(id=name, at=stand(G, cx, cz, 3, 8, .8, 4.2, (x + c * 9, z + s * 9)), cat=r2(cx, ground + high, cz), trunk=r2(x, ground, z), prop='branch')

def cat_balcony(name, id_):
    p, o, y = balcony(id_, 3); return dict(id=name, at=stand(G, p[0] + o[0] * 4, p[2] + o[2] * 4, 0, 6, .9, 3.8), cat=r2(p[0] + o[0] * -.06, y + 1.06, p[2] + o[2] * -.06))

def school(id_, name):
    h = next(h for h in S['school'] if h['id'] == id_); X, Z, O = (np.array(v) for v in h['xf']); W = h['width']; low = h['low']; zc = h['zc']
    P = lambda x, y, z: O + X * x + Z * z + np.array([0, y, 0]); a, b = h['rooms'][0][:2]; c, d = h['rooms'][1][:2]; w = b - a; back = zc - .15 - h['deep']
    f = P((a + b) / 2, 0, -W / 2 - 14); g = P(0, 0, W / 2 + 13); step = min(.6, (d - c - 2.7) / 3)
    return dict(id=name, at=stand(G, f[0], f[2], 0, 12, 2.4), yard=stand(G, g[0], g[2], 0, 10, 1.6), windows=[r2(*P(a + w * k, low + 1.5, -W / 2 - .3)) for k in (.28, .74)],
        inside=[r2(*P(a + w * .3, low + .3, back + 1.2)), r2(*P(a + w * .75, low + .3, back + 2.4))], smoke=r2(*P((a + b) / 2, low, back + h['deep'] / 2)), door=r2(*P(a + 1.1, low, zc - 1.0)),
        people=[r2(*P(c + 1.7, low, zc - 1.5))] + [r2(*P(c + 2.3 + i * step, low, zc - 1.5 - .5 * (i % 2))) for i in range(4)])

def lot(name, kind, x, z, fires, spread, g=G, **more):
    """вещь стоит лицом (-Z) к дороге; точки огня в осях вещи"""
    q = road(x, z)[1]; yaw = math.atan2(x - q[0], z - q[1]); c, s = math.cos(yaw), math.sin(yaw); W = lambda p: r2(x + p[0] * c + p[2] * s, p[1], z - p[0] * s + p[2] * c) + [p[3]]
    o = ((q[0] - x) / math.hypot(q[0] - x, q[1] - z), (q[1] - z) / math.hypot(q[0] - x, q[1] - z))
    return dict(id=name, kind=kind, at=r2(x, z), yaw=round(math.degrees(yaw), 1), fires=[W(p) for p in fires], spread=[W(p) for p in spread], owner_at=stand(g, x, z, 5, 11, 1.0, 4.2, (x + o[0] * 7, z + o[1] * 7)), **more)

def fire_balcony(id_):
    p, o, y = balcony(id_, 3); s = (-o[2], o[0]); at = lambda u, v: r2(p[0] + s[0] * u, y + v, p[2] + s[1] * u) + [False]
    return dict(id='balcony', kind='balcony', at=stand(G, p[0] + o[0] * 8, p[2] + o[2] * 8, 0, 5, 1.8), fires=[at(-.7, 1.0), at(.7, 1.1)], spread=[at(0, 2.9), at(.4, 4.2)], owner='woman_40', owner_at=stand(G, p[0] + o[0] * 5, p[2] + o[2] * 5, 0, 8, .9, 3.8))

def cafe():
    x0, z0, t = 582.1 * .28, 571.4 * .28, math.radians(-70); c, s = math.cos(t), math.sin(t)
    y0 = next(p['y'] for p in json.load(open(ROOT / 'assets/data/places.json', encoding='utf-8')) if p['id'] == 'p02') * .28
    W = lambda x, y, z, out: r2(x0 + (x * c + z * s) * .28, y0 + y * .28, z0 + (-x * s + z * c) * .28) + [out]
    a = W(0, 0, 44, True); b = W(-10, 0, 38, True)
    return dict(id='cafe', kind='cafe', at=r2(a[0], a[2]), fires=[W(-12, 4.6, -13.5, False), W(-2, 4.6, -13.5, False), W(9, 9.5, 21.4, True)], spread=[W(-7, 7.5, -14.5, False), W(-12, 9.5, 21.4, True)], owner='man_50', owner_at=r2(b[0], b[2]))

def crash(name, x, z, kind):
    q = road(x, z); d = math.radians(q[2])
    if (x - q[1][0]) * math.cos(d) - (z - q[1][1]) * math.sin(d) < 0: d += math.pi # обочина справа
    return dict(id=name, at=r2(q[1][0] + math.cos(d) * 2.3, q[1][1] - math.sin(d) * 2.3), yaw=round(math.degrees(d) % 360, 1), kind=kind)

wheel_at = stand(GP, -727.8, -53.0, 5, 10, 1.6)
T = lambda id_, script, first, rank, pay, vs, **m: dict(id=id_, script=f'res://scripts/work/fire/{script}.gd', first=first, rank=rank, pay=pay, car=True, variants=vs) | m
tasks = [
    T('cat', 'cat', 1, 1, [70000, 90000], [cat_balcony('balcony_1', 'kino_uylar_f15_1:569'), cat_tree('tree_1', -407.03, 1098.79, .28, 3.9, 3.8),
        (lambda x, z: dict(id='garage', at=stand(G, x, z, 5, 9, .8, 4.2), cat=r2(x, 2.75, z), prop='garage', yaw=round(math.degrees(math.atan2(x + 429.4, z - 1078.5)), 1), girl=True))(-439.5, 1082.5),
        cat_tree('tree_2', -296.44, 1441.64, .28, 4.2, 4.0), cat_balcony('balcony_2', 'buny_uylar_f1_1:179') | dict(girl=True)]),
    T('school', 'school', 2, 1, [100000, 160000], [school('kino_maktab_13:0', 'maktab_13'), school('kino_maktab_13:103', 'maktab_13_katta'), school('buny_maktab_15:178', 'maktab_15'), school('buny_maktab_15:0', 'maktab_15_kichik')]),
    T('fire', 'city_fire', 3, 1, [80000, 140000], [fire_balcony('dacha_uylar5:678'),
        lot('stall', 'stall', 500.5, -300.5, [(-.9, 1.4, 0, True), (.8, 1.4, .2, True)], [(0, 2.7, 0, True), (1.6, .5, .4, True)], GB, owner='woman_40'),
        lot('bins', 'bins', -330, 1100, [(-1.5, 1.3, 0, True), (0, 1.3, 0, True)], [(1.5, 1.3, 0, True), (-2.4, .4, .4, True)], owner='man_60'),
        lot('car', 'car', -235.5, 1246, [(0, 1.0, -1.6, True), (.3, 1.3, .2, True)], [(-.3, .9, 1.6, True), (1.4, .3, 0, True)], owner='man_40'), cafe(),
        lot('booth', 'booth', -607.5, 1352.5, [(-.6, 1.6, -1.35, False), (.7, .6, -1.35, False)], [(0, 2.9, -.6, False), (1.5, .8, .3, False)], owner='man_50')]),
    T('crash', 'crash', 0, 2, [80000, 110000], [crash('a', -540, 1262, 'sedan'), crash('b', -330, 1100, 'pickup'), crash('c', -651.5, 1358.5, 'sedan'), crash('d', -235.5, 1246, 'sedan')]),
    T('grass', 'grass', 0, 2, [70000, 100000], [dict(id=k, at=r2(*p)) for k, p in dict(a=(-653, 1161), b=(-499.5, 1438), c=(-342, 1357)).items()]),
    T('drill', 'drill', 0, 1, [30000, 50000], [dict(id='yard')], car=False, siren=False),
    T('wheel', 'wheel', 0, 3, [120000, 160000], [dict(id='park', at=wheel_at, cabin=[-727.8, 6.8, -53.0])])]
for t in tasks: # синий прямоугольник для машины
    for v in t['variants']:
        g = {'stall': GB, 'cafe': GC, 'park': GP}.get(v['id'], G); n = t['id'] + ':' + v['id']; a = v.get('at'); p = None
        if t['id'] == 'cat': c = v['cat']; p = park.find(g, n, c[0], c[2], c[1], out=(a[0] - c[0], a[1] - c[2]) if 'balcony' in v['id'] else None)
        elif t['id'] == 'wheel': c = v['cabin']; p = park.find(g, n, c[0], c[2], c[1] + .4)
        elif t['id'] == 'fire':
            f = v['fires'][0]; high = v['kind'] == 'balcony'
            p = park.find(g, n, f[0], f[2], f[1], out=(a[0] - f[0], a[1] - f[2])) if high else park.find(g, n, a[0], a[1], near=7, far=24)
        elif t['id'] in ('crash', 'grass'): p = park.find(g, n, *a, near=10 if t['id'] == 'crash' else 14, far=26 if t['id'] == 'crash' else 20)
        if p: v['park'] = p
# ключ | кто | голос | узбекский | русский. Без голоса: цели и подсказки, их только читают
L = '''hire_1|boss|m3|Assalomu alaykum, uka! Kechagina bitta o'g'lon keldi, sirenani eshitib qochib ketdi.|Ассаламу алейкум, ука! Вчера один парень пришёл, сирену услышал и убежал.
hire_2|boss|m3|Qoida bitta: avval odam, keyin mol-mulk. Bir ming marta aytaman, zerikma.|Правило одно: сначала люди, потом вещи. Повторю тысячу раз, не скучай.
hire_3|boss|m3|Kaska senda, mashina ikkinchi darvozada. Yuvilgan, tirnab kelma!|Каска на тебе, машина у вторых ворот. Мытая, не поцарапай!
again|boss|m3|Keldingmi, uka? Choy damlandi, lekin ichishga ulgurmaymiz shekilli.|Пришёл, ука? Чай заварен, но выпить, похоже, не успеем.
bye|boss|m3|Bugun shahar butun. Bor, dam ol, uka, rahmat senga.|Сегодня город цел. Иди отдыхай, ука, спасибо тебе.
ban|boss|m3|Uka, orqangda militsiya yuribdi. Avval ular bilan gaplash, keyin kel.|Ука, за тобой милиция ходит. Сначала с ними разберись, потом приходи.
busy|boss|m3|Boshqa ishing borku. Ikki qovunni bir qo'lda ko'tarib bo'lmaydi.|У тебя же другое дело. Две дыни в одной руке не унесёшь.
refuse|boss|m3|Mayli, boshqa ekipaj boradi. Lekin yong'in kutib turmaydi, uka.|Ладно, поедет другой расчёт. Но пожар ждать не умеет, ука.
hint|boss|m3|Uka, adashdingmi? Xaritadagi belgiga qara.|Ука, заблудился? Смотри метку на карте.
new_car|boss|m3|Mashinani nima qilding, a? Hovlida yangisi turibdi. Buni eson-omon qaytar.|Что ты с машиной сделал, а? Во дворе стоит новая. Эту верни целой.
thanks_1|boss|m3|Barakalla! Onangga aytaman, o'g'ling yigit bo'pti deb.|Молодец! Маме твоей скажу: сын у вас мужчиной стал.
thanks_2|boss|m3|Zo'r ish, uka! Osh sendan emas, bizdan.|Отличная работа, ука! Плов сегодня не с тебя, а с нас.
thanks_3|boss|m3|Toza ish. O'zim ham bunaqa qilolmasdim, lekin hech kimga aytma.|Чисто сработал. Я бы сам так не смог, только никому не говори.
rank_2|boss|m3|Endi sen katta o't o'chiruvchisan. Avariya va dala yong'inlari ham seniki.|Теперь ты старший пожарный. Аварии и пожары в поле тоже твои.
rank_3|boss|m3|Bo'linma komandiri! Endi choyni senga boshqalar damlaydi.|Командир отделения! Теперь чай тебе заваривают другие.
brief_cat|boss|m3|Mushuk tepada qolib ketibdi, bola yig'layapti. Kulma, bu ham chaqiruv!|Кот застрял наверху, ребёнок плачет. Не смейся, это тоже вызов!
brief_school|boss|m3|Maktabda bitta sinf yonyapti! Avval derazalar, keyin ichkari. Tez!|В школе горит класс! Сначала окна, потом внутрь. Быстро!
brief_fire|boss|m3|Shaharda yong'in! Kutsang tarqaladi, gazni bos, uka.|Пожар в городе! Будешь ждать, разойдётся. Жми, ука.
brief_crash|boss|m3|Avariya. Haydovchi ichkarida qolgan, eshik ochilmayapti. Motor tutayapti.|Авария. Водитель внутри, дверь не открывается. Мотор дымит.
brief_grass|boss|m3|Yo'l bo'yida quruq o't yonyapti, shamol ham bor. O'tdan tezroq bo'l.|У дороги горит сухая трава, ещё и ветер. Будь быстрее огня.
brief_drill|boss|m3|O'quv mashqi! Rekord taxtada turibdi. Mening rekordim ham bor edi, o'chib ketgan.|Учения! Рекорд висит на щите. Мой тоже там был, стёрся.
brief_wheel|boss|m3|Parkda charxpalak to'xtab qolibdi, kabinada uch kishi. Pastga qaramasinlar.|В парке встало колесо, в кабине трое. Скажи, пусть вниз не смотрят.
down|boss|m3|Uka, tirikmisan? Shifokorlar olib ketdi. Tuzalib kel, ish qochmaydi.|Ука, живой? Врачи тебя забрали. Поправляйся, работа не убежит.
busted|boss|m3|O't o'chiruvchini militsiyadan olib chiqaman, bu qanaqasi? Uyat, uka.|Пожарного из милиции забирать, это как? Стыдно, ука.
far|boss|m3|Qayerga ketding? Yong'in u yoqda edi! Boshqasini yubordim.|Ты куда уехал? Пожар в другой стороне был! Я послал другого.
car_lost|boss|m3|Mashina yo'q, ish ham yo'q. Hovliga qayt, uka.|Машины нет, и работы нет. Возвращайся во двор, ука.
timeout|boss|m3|Vaqt tugadi. Qolganini biz tugatamiz, qilgan ishing uchun haq olasan.|Время вышло. Остальное доделаем мы, за сделанное заплатим.
cat_kid|kid|f3|Amaki! Mosh tepada, tushishni bilmaydi! Men o'rgatmaganman!|Дядя! Мош наверху, слезать не умеет! Я его не научил!
cat_calm|player|m1|Kel, Mosh, tirnama. Men ham balandlikni yoqtirmayman.|Иди сюда, Мош, не царапайся. Я тоже высоту не люблю.
cat_thanks|kid|f3|Rahmat, amaki! Mosh, endi faqat divanga chiqasan!|Спасибо, дядя! Мош, теперь лазишь только на диван!
school_window|teacher|f2|Bolalar qo'shni sinfda! Koridor tutunga to'ldi, chiqolmayapmiz!|Дети в соседнем классе! В коридоре дым, выйти не можем!
school_in|boss|m3|Derazalar o'chdi. Endi o't o'chirgichni ol, egilib yur, tutunni yutma.|Окна потушил. Теперь бери огнетушитель, иди пригнувшись, дым не глотай.
school_go|teacher|f2|Bolalar, qo'l ushlashamiz! Karim, daftaringni qoldir, uyga vazifa bekor!|Дети, беремся за руки! Карим, оставь тетрадь, домашку отменяю!
school_thanks|teacher|f2|Hammasi shu yerda, beshovimiz ham butun. Rahmat sizga, uka!|Все здесь, все пятеро целы. Спасибо вам, ука!
school_guard|guard|m4|Men qorovulman, maktabni tashlab ketolmayman... Mayli, ketdik, tez!|Я сторож, школу бросить не могу... Ладно, пошли, быстрее!
school_guard_thanks|guard|m4|Rahmat, bolam. Choynagim ichkarida qoldi, mayli, jonim butun.|Спасибо, сынок. Чайник внутри остался, ну и ладно, сам зато цел.
fire_balcony|owner|f2|Uchinchi qavat! Dazmolni o'chirmabman shekilli, voy sho'rim!|Третий этаж! Кажется, утюг не выключила, ой, беда!
fire_stall|owner|f2|Pomidorlarim! Hali qovurma qilmoqchi emasdim!|Мои помидоры! Я их ещё жарить не собиралась!
fire_bins|owner|m4|Kimdir sigaret tashlabdi. Axlat qutisi kul idish emas-ku, axir!|Кто-то окурок бросил. Бак это же не пепельница!
fire_car|owner|m1|Ichida hech kim yo'q! Faqat magnitofonim... yangi edi!|Внутри никого! Только магнитола... новая была!
fire_cafe|owner|m3|Oshxona yonyapti! Oshpazga aytgandim, yog'ni ko'p quyma deb!|Кухня горит! Говорил же повару: не лей столько масла!
fire_booth|owner|m3|Suv sepmang, tok uradi! O't o'chirgichni oling!|Водой нельзя, ударит током! Берите огнетушитель!
fire_spread|boss|m3|Uka, olov yoniga o'tdi! Tezroq!|Ука, огонь перекинулся! Быстрее!
fire_thanks|owner||O'chdi! Baraka toping, uka, bo'lmasa hammasi kul bo'lardi.|Потушили! Дай бог вам здоровья, ука, а то всё бы сгорело.
crash_help|driver|m1|Aka, eshik qisilib qoldi! Motor tutayapti, tezroq!|Ака, дверь зажало! Мотор дымит, быстрее!
crash_hold|player|m1|Ushladim, qo'yvormayman. Nafas oling, aka.|Держу, не отпущу. Дышите, ака.
crash_burn|boss|m3|Motor yonib ketdi! Odamni ol, keyin o'chirasan!|Мотор загорелся! Сначала человек, потом туши!
crash_thanks|driver|m1|Rahmat, aka. Endi xotinimga aytmang, tez haydaganimni.|Спасибо, ака. Только жене не говорите, что я гнал.
grass_wind|boss|m3|Shamol kuchli, har o'n ikki soniyada olov sakraydi. Mashinadan o'chir!|Ветер сильный, огонь прыгает каждые двенадцать секунд. Туши из машины!
grass_jump|player|m1|Yana sakradi! Bu o't emas, chigirtka ekan.|Опять прыгнул! Это не огонь, а кузнечик какой-то.
grass_done|boss|m3|Dala tinch. Kelasi yil u yerga pomidor ekamiz.|Поле спокойно. На следующий год помидоры там посадим.
drill_go|boss|m3|Vaqt ketdi! Yengni ol va yugur, yugur!|Время пошло! Хватай рукав и беги, беги!
drill_climb|boss|m3|Zinadan derazaga! Qo'g'irchoqni ehtiyot qil, u bizda yolg'iz.|По лестнице в окно! Куклу береги, она у нас одна.
drill_record|boss|m3|Yangi rekord! Taxtaga yozdim. Endi uni kim uradi?|Новый рекорд! Записал на щит. Кто теперь его побьёт?
drill_done|boss|m3|Yaxshi, lekin rekord joyida. Qo'g'irchoq ham hansirab qoldi.|Хорошо, но рекорд на месте. Даже кукла запыхалась.
wheel_kid|kid|f3|Amaki, biz yana bir aylanamizmi yoki tushamizmi?|Дядя, мы ещё кружок или уже слезаем?
wheel_1|granny|f1|Voy, bolam, o'ttiz yildan beri zinaga chiqmaganman!|Ой, сынок, я тридцать лет на лестницу не лазила!
wheel_2|kid|f3|Men qo'rqmayapman! Faqat ko'zimni yumib oldim.|Я не боюсь! Я просто глаза закрыл.
wheel_3|father|m1|Aka, men oxirgisi. Telefonim tepada qoldi, mayli, qolsin.|Ака, я последний. Телефон наверху остался, ну и пусть.
wheel_thanks|granny|f1|Rahmat, bolam! Endi faqat skameykada o'tiraman.|Спасибо, сынок! Теперь я только на скамейке сижу.
ask_pole|||Ustundan sirpanib tushish|Съехать по шесту
ask_drill|||Vaqtga mashq|Учения на время
ask_park|||Mashinani ko'k to'rtburchakka qo'ying|Поставь машину в синий прямоугольник
ask_climb|||Zinaga chiqish|Подняться по лестнице
ask_down|||Zinadan tushish|Спуститься по лестнице
ask_cat|||Mushukni olish|Взять кота
ask_give|||Mushukni berish|Отдать кота
ask_lead|||Hovliga olib chiqish|Вывести во двор
ask_fire_first|||Avval yonidagi olovni o'chiring|Сначала потуши огонь рядом
ask_door|||Eshikni ochish: bosib turing|Вскрыть дверь: держи
ask_start|||Mashqni boshlash|Начать учения
ask_hose|||Yengni olish|Взять рукав
ask_doll|||Qo'g'irchoqni olish|Взять куклу
ask_person|||Pastga olib tushish|Спустить вниз
park|||Mashinani ko'k to'rtburchakka qo'ying|Поставь машину в синий прямоугольник
cat_drive|||Joyga boring|Езжай к месту
cat_climb|||Mushuk uchun tepaga chiqing|Поднимись за котом
cat_down|||Mushukni bolaga bering|Отдай кота ребёнку
school_drive|||Maktabga boring|Езжай к школе
school_park|||Mashinani ko'k to'rtburchakka qo'ying|Поставь машину и туши окна
school_cannon|||Derazalarni o'chiring: {water} bosib turing|Туши окна из пушки: держи {water}
school_inside|||Asosiy eshikdan kirib, sinfni o'chiring|Зайди через главный вход и потуши класс
school_people|||Odamlarni olib chiqing|Выведи людей
school_yard|||Hovligacha olib boring|Доведи до двора
fire_drive|||Yong'inga boring|Езжай на пожар
fire_cannon|||Mashinadan o'chiring: {water} bosib turing|Туши из пушки: держи {water}
fire_foot|||Tushib, o't o'chirgich bilan o'chiring: {water} bosib turing|Выйди и туши огнетушителем: держи {water}
fire_climb|||Zinadan tepaga chiqing|Поднимись по лестнице
fire_top|||Zinadan o'chiring: {water} bosib turing|Туши с лестницы: держи {water}
fire_down|||O'chdi, pastga tushyapmiz|Потушено, спускаемся
crash_drive|||Avariya joyiga boring|Езжай к месту аварии
crash_door|||Haydovchi eshigini oching|Вскрой дверь водителя
crash_carry|||Haydovchini 8 metr nariga olib boring|Отнеси водителя на 8 метров
crash_engine|||Motorni o'chiring: {water} bosib turing|Потуши мотор: держи {water}
grass_drive|||Yonayotgan dalaga boring|Езжай к горящей траве
grass_fight|||Mashinadan o'tni o'chiring: {water} bosib turing|Туши траву из пушки: держи {water}
drill_start|||Hovlidagi chiziqqa turing|Встань на старт во дворе
drill_reel|||Yengni oling|Возьми рукав
drill_hose|||Yengni minoraga torting|Протяни рукав к башне
drill_up|||Zinadan chiqib, qo'g'irchoqni oling|Поднимись в окно и возьми куклу
drill_out|||Zinadan pastga tushing|Спустись по лестнице
drill_down|||Qo'g'irchoqni marraga olib tushing|Вынеси куклу к финишу
wheel_drive|||Parkdagi charxpalakka boring|Езжай к колесу в парке
wheel_climb|||Kabinadan odamni oling|Поднимись и сними человека
wheel_down|||Odamni pastga olib tushing|Спусти человека вниз
help_park|boss|m3|Mashinani ko'k to'rtburchakka qo'y, qaysi tomoni bilan bo'lsa ham mayli. To'xtasang, yashil bo'ladi.|Поставь машину в синий прямоугольник, хоть передом, хоть задом. Остановишься, он станет зелёным.
help_cat_drive|boss|m3|Mashinaga o'tir va xaritadagi belgiga hayda.|Садись в машину и езжай по стрелке.
help_cat_climb|boss|m3|Mashinaning orqasidagi sariq doiraga tur va tugmani bos. Zina o'zi ko'tariladi.|Встань в жёлтый круг сзади машины и нажми кнопку. Лестница поднимется сама.
help_cat_down|boss|m3|Mushukni bolaga olib bor, sariq doiraga.|Отнеси кота ребёнку, он в жёлтом круге.
help_school_drive|boss|m3|Maktabga strelka bo'yicha hayda.|Езжай к школе по стрелке.
help_school_park|boss|m3|Mashinani ko'k to'rtburchakka qo'y, keyin suv.|Сначала поставь машину в синий прямоугольник, потом вода.
help_school_cannon|boss|m3|Mashinadan tushma. Suv tugmasini bosib tur, to'p o'zi mo'ljalga oladi.|Из машины не выходи. Держи кнопку воды, пушка сама наведётся.
help_school_inside|boss|m3|Asosiy eshikdan kir, sariq doira olov yonida. Suv tugmasini bosib tur.|Заходи через главный вход, круг стоит у огня. Держи кнопку воды.
help_school_people|boss|m3|Odamlar qo'shni sinfda. Ustozning oldiga bor va tugmani bos.|Люди в соседнем классе. Подойди к учительнице и нажми кнопку.
help_school_yard|boss|m3|Hovliga olib chiq, sekin yur, ular orqangdan keladi.|Веди во двор, не спеши, они идут за тобой.
help_fire_drive|boss|m3|Strelka bo'yicha hayda, sirena yoniq.|Езжай по стрелке, сирена включена.
help_fire_cannon|boss|m3|Mashinadan tushma. Suv tugmasini bosib tur, to'p o'zi mo'ljalga oladi.|Из машины не выходи. Держи кнопку воды, пушка сама наведётся.
help_fire_foot|boss|m3|Mashinadan tush, sariq doiraga tur va suv tugmasini bosib tur.|Выйди из машины, встань в жёлтый круг и держи кнопку воды.
help_fire_climb|boss|m3|Mashinaning orqasidagi sariq doiraga tur va tugmani bos.|Встань в жёлтый круг сзади машины и нажми кнопку.
help_fire_top|boss|m3|Suv tugmasini bosib tur, balkon oldingda.|Держи кнопку воды, балкон перед тобой.
help_crash_drive|boss|m3|Strelka bo'yicha hayda, haydovchi kutyapti.|Езжай по стрелке, водитель ждёт.
help_crash_door|boss|m3|Haydovchi eshigi yonidagi doiraga tur, tugmani to'rt soniya bosib tur.|Встань в круг у двери водителя и держи кнопку четыре секунды.
help_crash_carry|boss|m3|Odamni sariq doiraga olib bor.|Неси человека в жёлтый круг.
help_crash_engine|boss|m3|Motor yonidagi doiraga tur va suv tugmasini bosib tur.|Встань в круг у мотора и держи кнопку воды.
help_grass_drive|boss|m3|Strelka bo'yicha dalaga hayda.|Езжай к полю по стрелке.
help_grass_fight|boss|m3|Mashinada qol va suv tugmasini bosib tur.|Оставайся в машине и держи кнопку воды.
help_drill_start|boss|m3|Hovlidagi sariq doiraga tur va tugmani bos.|Встань в жёлтый круг во дворе и нажми кнопку.
help_drill_reel|boss|m3|Yeng sariq doirada, borib ol.|Рукав в жёлтом круге, иди и возьми.
help_drill_hose|boss|m3|Yeng bilan minora oldidagi doiraga yugur.|Беги с рукавом к кругу у башни.
help_drill_up|boss|m3|Zina yonida tugmani bos, o'zing chiqasan. Keyin qo'g'irchoqni ol.|Нажми кнопку у лестницы, герой залезет сам. Потом возьми куклу.
help_drill_out|boss|m3|Deraza yonidagi doirada tugmani bos.|Нажми кнопку в круге у окна.
help_drill_down|boss|m3|Qo'g'irchoqni marradagi doiraga olib bor.|Неси куклу в круг у финиша.
help_wheel_drive|boss|m3|Parkka strelka bo'yicha hayda.|Езжай в парк по стрелке.
help_wheel_climb|boss|m3|Mashinaning orqasidagi doirada tugmani bos, tepada yana bir marta.|Нажми кнопку в круге сзади машины, наверху ещё раз.'''
lines = {}
for row in L.split('\n'):
    k, who, voice, uz, ru = row.split('|'); lines[k] = ({'who': who} if who else {}) | ({'voice': voice} if voice else {}) | dict(uz=uz, ru=ru)
bi = lambda uz, ru: dict(uz=uz, ru=ru)
book = dict(id='fire', title=bi("O't o'chiruvchi", 'Пожарный'), icon='flame', boss=dict(name="Rustam aka", look='man_50', voice='m3', at=[-1.5, .1, 2.7]),
    car=dict(kind='fire', spots=[[2.25, .1, -6.2, 180], [4, .1, 9.5, 180]]), dress=dict(hat='hat_fire', top='#b5522a', legs='#3a3f4a'),
    ranks=[dict(need=0) | bi("O't o'chiruvchi", 'Пожарный'), dict(need=6) | bi("Katta o't o'chiruvchi", 'Старший пожарный'), dict(need=18) | bi("Bo'linma komandiri", 'Командир отделения')],
    tasks=tasks, cast=dict(teacher=bi("Ustoz Nilufar", 'Учительница Нилуфар'), kid=bi('Bola', 'Ребёнок'), guard=bi('Qorovul', 'Сторож'), owner=bi('Guvoh', 'Очевидец'), driver=bi('Haydovchi', 'Водитель'), granny=bi('Buvi', 'Бабушка'), father=bi('Ota', 'Отец')), lines=lines)
out = ROOT / 'assets/data/work/fire.json'; out.write_text(json.dumps(book, ensure_ascii=False, indent=1), encoding='utf-8')
print('реплик с голосом', sum('voice' in l for l in lines.values()), 'всего', len(lines), 'вариантов', sum(len(t['variants']) for t in tasks)); [print(json.dumps(v)) for t in tasks for v in t['variants']]
