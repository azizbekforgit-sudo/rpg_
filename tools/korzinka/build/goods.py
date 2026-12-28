"""Товары: рисунок упаковки, форма, цена. Марки выдуманы."""
import math, random
from kit import *
W = (255, 255, 255)
def fit(d, box, text, color, path=BOLD, most=200, anchor='mm'):
    x0, y0, x1, y1 = box; s = most
    while s > 6:
        f = font(s, path); b = d.multiline_textbbox((0, 0), text, font=f, spacing=s * .1, align='center')
        if b[2] - b[0] <= x1 - x0 and b[3] - b[1] <= y1 - y0: break
        s -= 2
    d.multiline_text(((x0 + x1) / 2, (y0 + y1) / 2), text, font=f, fill=color, anchor='mm', align='center', spacing=s * .1)
def pic(d, kind, x, y, r):
    """простые рисунки на упаковке"""
    c = lambda a, b, q, col: d.ellipse((a - q, b - q, a + q, b + q), fill=col)
    if kind == 'wheat':
        for i in range(-2, 3):
            d.line((x, y + r, x + i * r * .35, y - r * .3), fill=(196, 146, 40), width=max(2, int(r * .08)))
            for j in range(4): c(x + i * r * (.35 + j * .05), y - r * .3 - j * r * .18, r * .12, (232, 180, 62))
    elif kind == 'cow': d.rounded_rectangle((x - r, y - r * .5, x + r, y + r * .5), r * .4, fill=W); c(x - r * .4, y, r * .28, (40, 40, 46)); c(x + r * .4, y - r * .1, r * .22, (40, 40, 46)); c(x + r * .05, y + r * .3, r * .15, (40, 40, 46))
    elif kind == 'leaf':
        for s in (-1, 1): d.pieslice((x - r + s * r * .3, y - r, x + r + s * r * .3, y + r), 200 if s < 0 else 270, 340 if s < 0 else 50, fill=(74, 160, 70))
    elif kind == 'tomato': c(x, y, r, (222, 52, 40)); c(x - r * .35, y - r * .35, r * .22, (246, 120, 104)); d.polygon([(x - r * .5, y - r * .8), (x + r * .5, y - r * .8), (x, y - r * .4)], fill=(60, 140, 60))
    elif kind == 'apple': c(x, y, r, (120, 190, 60)); c(x - r * .3, y - r * .3, r * .2, (200, 236, 150)); d.line((x, y - r, x + r * .2, y - r * 1.3), fill=(110, 70, 40), width=max(2, int(r * .12)))
    elif kind == 'orange': c(x, y, r, (250, 150, 30)); [d.line((x, y, x + r * .8 * math.cos(a), y + r * .8 * math.sin(a)), fill=(255, 214, 130), width=max(2, int(r * .08))) for a in [k * math.pi / 4 for k in range(8)]]
    elif kind == 'bean': [c(x + i * r * .55, y + (i % 2) * r * .35, r * .32, (92, 54, 30)) for i in (-1, 0, 1)]
    elif kind == 'drop': d.polygon([(x, y - r), (x - r * .65, y + r * .25), (x + r * .65, y + r * .25)], fill=(110, 196, 240)); c(x, y + r * .3, r * .68, (110, 196, 240))
    elif kind == 'choc': [d.rounded_rectangle((x - r + i * r * .7, y - r * .5 + j * r * .55, x - r + i * r * .7 + r * .62, y - r * .5 + j * r * .55 + r * .47), 4, fill=(116, 66, 36)) for i in range(3) for j in range(2)]
    elif kind == 'chip': [c(x + i * r * .6, y + (i % 2) * r * .3, r * .45, (246, 200, 84)) for i in (-1, 0, 1)]
    elif kind == 'fish': d.ellipse((x - r, y - r * .45, x + r * .5, y + r * .45), fill=(150, 190, 214)); d.polygon([(x + r * .4, y), (x + r, y - r * .45), (x + r, y + r * .45)], fill=(150, 190, 214)); c(x - r * .6, y - r * .1, r * .08, (30, 30, 40))
    elif kind == 'star': d.polygon([(x + r * (1 if k % 2 == 0 else .45) * math.sin(k * math.pi / 5), y - r * (1 if k % 2 == 0 else .45) * math.cos(k * math.pi / 5)) for k in range(10)], fill=(255, 214, 60))
    elif kind == 'bubbles': [c(x + a * r, y + b * r, q * r, (214, 238, 255)) for a, b, q in ((-.4, .2, .4), (.35, -.1, .5), (0, -.6, .25), (.1, .6, .22))]
    elif kind == 'carrot': d.polygon([(x - r * .35, y - r * .6), (x + r * .35, y - r * .6), (x, y + r)], fill=(244, 130, 40)); d.polygon([(x - r * .4, y - r), (x + r * .4, y - r), (x, y - r * .5)], fill=(74, 160, 70))
    elif kind == 'heart': c(x - r * .42, y - r * .2, r * .48, (236, 70, 110)); c(x + r * .42, y - r * .2, r * .48, (236, 70, 110)); d.polygon([(x - r * .86, y), (x + r * .86, y), (x, y + r)], fill=(236, 70, 110))
def label(w, h, bg, bg2, brand, kind, under, ink=W, plate=None):
    im = Image.new('RGB', (w * 2, h * 2), bg); d = ImageDraw.Draw(im); w *= 2; h *= 2
    d.polygon([(0, h * .62), (w, h * .5), (w, h), (0, h)], fill=bg2)
    d.rectangle((0, h * .955, w, h), fill=tuple(int(v * .75) for v in bg2))
    if plate: d.rounded_rectangle((w * .06, h * .08, w * .94, h * .36), h * .06, fill=plate)
    fit(d, (w * .1, h * .09, w * .9, h * .35), brand, ink, most=int(h * .4)); pic(d, kind, w / 2, h * .57, min(w, h) * .17)
    fit(d, (w * .1, h * .78, w * .9, h * .93), under, W, most=int(h * .16)); return im.resize((w // 2, h // 2), Image.LANCZOS)

# id: (имя уз, имя рус, цена, форма, размер (ш, в, г), низ, верх, марка, рисунок, подпись, отдел, лечит, цвет букв, плашка)
G = {
 'guruch':   ('Guruch', 'Рис', 18990, 'bag', (.17, .26, .09), (240, 236, 220), (60, 130, 74), 'DALA', 'wheat', 'GURUCH 1 KG', 'grocery', 0, (36, 96, 50), None),
 'shakar':   ('Shakar', 'Сахар', 13990, 'bag', (.16, .22, .09), (250, 250, 250), (204, 40, 50), 'SHIRIN', 'star', 'SHAKAR 1 KG', 'grocery', 0, (204, 40, 50), None),
 'un':       ('Un', 'Мука', 11990, 'bag', (.18, .27, .10), (246, 240, 226), (44, 92, 168), 'OQ TOG', 'wheat', 'UN 2 KG', 'grocery', 0, (44, 92, 168), None),
 'makaron':  ('Makaron', 'Макароны', 9990, 'bag', (.15, .25, .08), (44, 84, 160), (240, 180, 50), 'BUG\'DOY', 'wheat', 'MAKARON', 'grocery', 0, W, None),
 'grechka':  ('Grechka', 'Гречка', 16990, 'box', (.13, .20, .06), (150, 92, 48), (92, 54, 30), 'DALA', 'bean', 'GRECHKA', 'grocery', 0, W, None),
 'mosh':     ('Mosh', 'Маш', 21990, 'box', (.13, .20, .06), (92, 140, 60), (52, 92, 40), 'DALA', 'bean', 'MOSH', 'grocery', 0, W, None),
 'yog':      ('Paxta yogʻi', 'Масло', 22990, 'bottle', (.09, .30, .09), (250, 214, 90), (46, 130, 66), 'QUYOSH', 'star', 'YOG\' 1 L', 'grocery', 0, (180, 60, 30), None),
 'choy_k':   ('Koʻk choy', 'Зелёный чай', 12990, 'box', (.10, .14, .07), (40, 120, 66), (24, 84, 44), 'SAFAR', 'leaf', '95 KO\'K CHOY', 'tea', 0, (250, 226, 140), None),
 'choy_q':   ('Qora choy', 'Чёрный чай', 14990, 'box', (.10, .14, .07), (150, 30, 40), (90, 16, 24), 'SAFAR', 'leaf', 'QORA CHOY', 'tea', 0, (250, 226, 140), None),
 'kofe':     ('Kofe', 'Кофе', 45990, 'jar', (.09, .19, .09), (70, 40, 24), (200, 150, 70), 'TONG', 'bean', 'KOFE', 'tea', 0, (250, 226, 170), None),
 'pechenye': ('Pechenye', 'Печенье', 8990, 'box', (.20, .07, .06), (246, 190, 60), (220, 90, 40), 'NON-NON', 'choc', 'PECHENYE', 'sweet', 10, (130, 50, 20), None),
 'shokolad': ('Shokolad', 'Шоколад', 14990, 'box', (.08, .14, .02), (96, 50, 140), (60, 28, 96), 'LOLA', 'choc', 'SUTLI', 'sweet', 15, W, None),
 'shokolad2':('Qora shokolad', 'Тёмный шоколад', 16990, 'box', (.08, .14, .02), (40, 26, 24), (190, 140, 60), 'LOLA', 'choc', 'QORA 70%', 'sweet', 15, (240, 200, 120), None),
 'konfet':   ('Konfet', 'Конфеты', 34990, 'bag', (.18, .22, .08), (226, 50, 90), (250, 170, 60), 'BAYRAM', 'heart', 'KONFET', 'sweet', 15, W, None),
 'chips':    ('Chips', 'Чипсы', 11990, 'bag', (.18, .26, .08), (230, 60, 40), (250, 190, 40), 'QARS', 'chip', 'PAPRIKA', 'snack', 10, W, None),
 'chips2':   ('Chips', 'Чипсы', 11990, 'bag', (.18, .26, .08), (50, 150, 80), (250, 210, 60), 'QARS', 'chip', 'KO\'KAT', 'snack', 10, W, None),
 'pista':    ('Pista', 'Семечки', 6990, 'bag', (.13, .20, .05), (30, 30, 36), (240, 180, 40), 'PISTAVOY', 'bean', 'PISTA', 'snack', 5, (250, 200, 70), None),
 'tomat':    ('Tomat', 'Томат', 9990, 'can', (.075, .11, .075), (240, 230, 210), (200, 40, 34), 'BOG\'BON', 'tomato', 'TOMAT', 'canned', 0, (180, 34, 30), None),
 'noxat':    ('Noʻxat', 'Нут', 10990, 'can', (.075, .11, .075), (250, 206, 90), (70, 130, 60), 'BOG\'BON', 'bean', 'NO\'XAT', 'canned', 0, (70, 90, 30), None),
 'baliq':    ('Baliq', 'Рыба', 17990, 'can', (.09, .05, .09), (30, 90, 150), (20, 50, 100), 'DENGIZ', 'fish', 'BALIQ', 'canned', 15, W, None),
 'ketchup':  ('Ketchup', 'Кетчуп', 13990, 'bottle', (.07, .22, .07), (210, 36, 30), (120, 16, 16), 'BOG\'BON', 'tomato', 'KETCHUP', 'canned', 0, W, None),
 'tuzlama':  ('Tuzlama', 'Соленья', 15990, 'jar', (.10, .17, .10), (110, 160, 60), (60, 110, 40), 'BUVIM', 'carrot', 'BODRING', 'canned', 5, W, None),
 'suv':      ('Suv', 'Вода', 3990, 'bottle', (.075, .25, .075), (60, 150, 220), (20, 80, 170), 'ZILOL', 'drop', 'SUV 0,5 L', 'drink', 5, W, None),
 'suv5':     ('Suv 5 l', 'Вода 5 л', 9990, 'big', (.17, .32, .17), (60, 150, 220), (20, 80, 170), 'ZILOL', 'drop', 'SUV 5 L', 'drink', 0, W, None),
 'sharbat':  ('Sharbat', 'Сок', 15990, 'carton', (.09, .24, .07), (250, 160, 40), (230, 90, 30), 'BAHOR', 'orange', 'APELSIN 1 L', 'drink', 10, W, None),
 'sharbat2': ('Sharbat', 'Сок', 15990, 'carton', (.09, .24, .07), (130, 190, 70), (50, 120, 50), 'BAHOR', 'apple', 'OLMA 1 L', 'drink', 10, W, None),
 'limonad':  ('Limonad', 'Лимонад', 8990, 'bottle', (.08, .29, .08), (250, 220, 60), (60, 150, 60), 'SAYYOH', 'orange', 'LIMONAD', 'drink', 8, (50, 110, 50), None),
 'kola':     ('Kola', 'Кола', 9990, 'bottle', (.08, .29, .08), (120, 24, 30), (50, 10, 14), 'SAYYOH', 'bubbles', 'KOLA 1 L', 'drink', 8, W, None),
 'sut':      ('Sut', 'Молоко', 11990, 'carton', (.09, .22, .07), (240, 246, 255), (50, 120, 200), 'KUMUSH', 'cow', 'SUT 3,2%', 'dairy', 10, (40, 90, 170), None),
 'qatiq':    ('Qatiq', 'Катык', 10990, 'bottle', (.08, .20, .08), (250, 250, 250), (80, 170, 120), 'KUMUSH', 'cow', 'QATIQ', 'dairy', 10, (40, 130, 80), None),
 'yogurt':   ('Yogurt', 'Йогурт', 5990, 'cup', (.075, .08, .075), (250, 210, 224), (226, 70, 110), 'KUMUSH', 'heart', 'YOGURT', 'dairy', 8, (200, 40, 90), None),
 'qaymoq':   ('Qaymoq', 'Каймак', 12990, 'cup', (.09, .07, .09), (255, 250, 236), (230, 180, 70), 'KUMUSH', 'cow', 'QAYMOQ', 'dairy', 8, (150, 100, 30), None),
 'pishloq':  ('Pishloq', 'Сыр', 39990, 'box', (.15, .07, .08), (250, 204, 60), (220, 130, 30), 'YAYLOV', 'cow', 'PISHLOQ', 'dairy', 15, (150, 70, 20), None),
 'saryog':   ('Saryogʻ', 'Масло', 24990, 'box', (.12, .05, .07), (250, 236, 160), (60, 130, 200), 'YAYLOV', 'cow', 'SARYOG\'', 'dairy', 0, (30, 90, 160), None),
 'tuxum':    ('Tuxum', 'Яйца', 17990, 'eggs', (.25, .07, .11), (190, 184, 172), (190, 184, 172), '', '', '', 'dairy', 0, W, None),
 'chuchvara':('Chuchvara', 'Чучвара', 29990, 'bag', (.20, .25, .08), (40, 90, 170), (210, 50, 50), 'OSHPAZ', 'star', 'CHUCHVARA', 'frozen', 0, W, None),
 'muzqaymoq':('Muzqaymoq', 'Мороженое', 6990, 'cup', (.08, .10, .08), (250, 240, 220), (120, 70, 40), 'QOR', 'star', 'PLOMBIR', 'frozen', 12, (120, 60, 30), None),
 'sabzavot': ('Muzlatilgan sabzavot', 'Овощи', 19990, 'bag', (.19, .23, .07), (60, 160, 90), (240, 150, 50), 'BOG\'BON', 'carrot', 'ARALASH', 'frozen', 0, W, None),
 'poroshok': ('Kir kukuni', 'Порошок', 39990, 'box', (.20, .28, .08), (40, 110, 210), (240, 80, 60), 'OPPOQ', 'bubbles', 'KIR KUKUNI', 'home', 0, W, None),
 'shampun':  ('Shampun', 'Шампунь', 28990, 'bottle', (.07, .21, .05), (120, 70, 180), (70, 40, 130), 'GULSHAN', 'leaf', 'SHAMPUN', 'home', 0, W, None),
 'sovun':    ('Sovun', 'Мыло', 5990, 'box', (.10, .035, .06), (250, 180, 200), (220, 100, 150), 'GULSHAN', 'heart', 'SOVUN', 'home', 0, (170, 40, 90), None),
 'idish':    ('Idish yuvish', 'Для посуды', 14990, 'bottle', (.08, .24, .05), (130, 210, 70), (40, 140, 60), 'OPPOQ', 'drop', 'IDISH UCHUN', 'home', 0, W, None),
 'qogoz':    ('Qogʻoz', 'Бумага', 12990, 'roll', (.22, .20, .11), (240, 246, 250), (120, 190, 220), 'PAXTA', 'leaf', '4 DONA', 'home', 0, (40, 110, 160), None),
 'non':      ('Tandir non', 'Лепёшка', 4200, 'lepyoshka', (.24, .05, .24), (214, 150, 74), W, '', '', '', 'bread', 20, W, None),
 'patir':    ('Patir', 'Патыр', 7900, 'patir', (.26, .045, .26), (226, 170, 92), W, '', '', '', 'bread', 25, W, None),
 'buxanka':  ('Buxanka non', 'Хлеб', 3600, 'loaf', (.22, .11, .11), (178, 112, 54), W, '', '', '', 'bread', 15, W, None),
 'somsa':    ('Somsa', 'Самса', 8000, 'somsa', (.11, .06, .10), (212, 148, 70), W, '', '', '', 'bread', 30, W, None),
 'olma':     ('Olma', 'Яблоки', 14990, 'fruit', (.075, .075, .075), (196, 40, 44), W, '', '', '', 'fruit', 8, W, None),
 'olma_y':   ('Yashil olma', 'Зелёные яблоки', 16990, 'fruit', (.075, .075, .075), (140, 190, 60), W, '', '', '', 'fruit', 8, W, None),
 'mandarin': ('Mandarin', 'Мандарины', 22990, 'fruit', (.065, .058, .065), (246, 132, 24), W, '', '', '', 'fruit', 8, W, None),
 'kivi':     ('Kivi', 'Киви', 46990, 'fruit', (.055, .07, .055), (124, 92, 54), W, '', '', '', 'fruit', 8, W, None),
 'limon':    ('Limon', 'Лимоны', 24990, 'fruit', (.06, .075, .06), (248, 214, 50), W, '', '', '', 'fruit', 3, W, None),
 'banan':    ('Banan', 'Бананы', 19990, 'banana', (.20, .08, .14), (248, 212, 62), W, '', '', '', 'fruit', 12, W, None),
 'uzum':     ('Uzum', 'Виноград', 28990, 'grape', (.13, .09, .17), (96, 40, 84), W, '', '', '', 'fruit', 10, W, None),
 'uzum_o':   ('Oq uzum', 'Белый виноград', 26990, 'grape', (.13, .09, .17), (160, 196, 84), W, '', '', '', 'fruit', 10, W, None),
 'anor':     ('Anor', 'Гранаты', 25990, 'fruit', (.09, .09, .09), (176, 34, 50), W, '', '', '', 'fruit', 10, W, None),
 'qovun':    ('Qovun', 'Дыня', 25990, 'melon', (.34, .19, .19), (234, 204, 110), W, '', '', '', 'fruit', 20, W, None),
 'tarvuz':   ('Tarvuz', 'Арбуз', 20990, 'watermelon', (.27, .25, .27), (50, 110, 50), W, '', '', '', 'fruit', 20, W, None),
 'pomidor':  ('Pomidor', 'Помидоры', 15990, 'fruit', (.075, .06, .075), (220, 50, 36), W, '', '', '', 'veg', 5, W, None),
 'bodring':  ('Bodring', 'Огурцы', 13990, 'cucumber', (.05, .05, .17), (62, 124, 50), W, '', '', '', 'veg', 5, W, None),
 'sabzi':    ('Sabzi', 'Морковь', 5990, 'carrot', (.045, .045, .19), (240, 124, 36), W, '', '', '', 'veg', 5, W, None),
 'kartoshka':('Kartoshka', 'Картошка', 6990, 'fruit', (.09, .065, .075), (184, 146, 92), W, '', '', '', 'veg', 0, W, None),
 'piyoz':    ('Piyoz', 'Лук', 4990, 'fruit', (.075, .075, .075), (206, 138, 66), W, '', '', '', 'veg', 0, W, None),
 'baqlajon': ('Baqlajon', 'Баклажаны', 12990, 'cucumber', (.075, .075, .20), (70, 34, 84), W, '', '', '', 'veg', 0, W, None),
 'qalampir': ('Bolgar qalampiri', 'Перец', 18990, 'pepper', (.08, .10, .08), (236, 180, 40), W, '', '', '', 'veg', 5, W, None),
 'karam':    ('Karam', 'Капуста', 4990, 'fruit', (.18, .16, .18), (150, 196, 110), W, '', '', '', 'veg', 0, W, None),
 'kokat':    ('Koʻkat', 'Зелень', 2990, 'greens', (.10, .06, .24), (52, 136, 52), W, '', '', '', 'veg', 3, W, None),
 'gosht':    ('Mol goʻshti', 'Говядина', 93990, 'meat', (.22, .05, .16), (176, 40, 44), W, '', '', '', 'meat', 0, W, None),
 'qiyma':    ('Qiyma', 'Фарш', 89990, 'meat', (.20, .06, .15), (206, 84, 78), W, '', '', '', 'meat', 0, W, None),
 'tovuq':    ('Tovuq', 'Курица', 34990, 'chicken', (.24, .10, .17), (240, 200, 160), W, '', '', '', 'meat', 0, W, None),
 'kolbasa':  ('Kolbasa', 'Колбаса', 49990, 'sausage', (.28, .07, .07), (164, 62, 54), W, '', '', '', 'meat', 15, W, None),
}
def art():
    random.seed(4)
    for k, g in G.items():
        if not g[7]: continue
        w, h, _ = g[4]; hh = 176; ww = int(np.clip(hh * w / h, 90, 250)); hh = int(ww * h / w) if ww in (90, 250) else hh
        if g[3] in ('can', 'cup', 'bottle', 'jar', 'big'): ww, hh = 150, 110 if g[3] != 'bottle' else 130
        A.add('p_' + k, label(ww, hh, g[5], g[6], g[7], g[8], g[9], g[12], g[13]))
def dim(c, k): return tuple(min(255, v * k) for v in c)
def shape(k):
    """сетка товара: стоит на y = 0, лицо в +z"""
    g = G[k]; m = Mesh(); w, h, d = g[4]; c, c2 = g[5], g[6]; a = 'p_' + k; f = g[3]; s = 'store'
    if f in ('box',): m.box(s, (0, h / 2, 0), (w, h, d), c, art={'f': a, 'b': a}, shade=dict(l=.86, r=.86, d=.5, t=1.0))
    elif f == 'carton':
        m.box(s, (0, h * .44, 0), (w, h * .88, d), c, art={'f': a, 'b': a}, shade=dict(l=.88, r=.88, d=.5))
        t, y0, y1 = d / 2, h * .88, h
        for z in (1, -1): m.quad(s, (-w / 2 * z, y0, t * z), (w / 2 * z, y0, t * z), (w / 2 * z, y1, 0), (-w / 2 * z, y1, 0), c2)
        m.lathe(s, (0, h * .94, d * .22), [(.014, 0), (.014, .02), (.001, .02)], (250, 250, 250), 7)
    elif f == 'bag': # подушка: середина толще краёв
        n = 4; P = []; T = []; N = []; u = A.uv(a)
        for z in (1, -1):
            for j in range(n + 1):
                for i in range(n + 1):
                    x, y = i / n * 2 - 1, j / n; t = (1 - abs(x) ** 2.6) * (1 - abs(y * 2 - 1.0) ** 4 * (.97 if y > .5 else .35)); P.append((x * w / 2 * (1 - .05 * t), y * h, z * max(t, .04) * d / 2)); N.append((x * .6 * 1, (y - .4) * .5, z)); q = i / n if z > 0 else 1 - i / n; T.append((u[0] + (u[2] - u[0]) * q, u[3] + (u[1] - u[3]) * y))
        I = []
        for b, fl in ((0, 0), ((n + 1) ** 2, 1)):
            for j in range(n):
                for i in range(n):
                    p = b + j * (n + 1) + i; q = [[p, p + 1, p + n + 2], [p, p + n + 2, p + n + 1]]; I += [r[::-1] for r in q] if fl else q
        N = np.array(N); N /= np.linalg.norm(N, axis=1)[:, None]; m.tri(s, P, N, T, W, I); m.box(s, (0, h * .985, 0), (w, h * .03, .006), c2)
    elif f == 'bottle':
        r = w / 2; e = d / w; oil = k in ('yog',); body = dict(yog=(240, 200, 70), ketchup=(190, 28, 24), suv=(170, 214, 238), limonad=(236, 214, 110), kola=(56, 24, 20), qatiq=(248, 248, 246), shampun=c, idish=c).get(k, c)
        m.lathe(s, (0, 0, 0), [(.001, 0), (r * .92, 0), (r, h * .04), (r, h * .16), (r * 1.01, h * .16), (r * 1.01, h * .58), (r, h * .58), (r * .95, h * .68), (r * .38, h * .86), (r * .36, h * .92), (r * .42, h * .92), (r * .42, h), (.001, h)], body, 10, a, (4, 5), [body] * 9 + [c2] * 3)
        if e < 1: [g_[0].__setitem__(i, p * (1, 1, e)) for g_ in m.p.values() for i, p in enumerate(g_[0])]
    elif f == 'big': m.lathe(s, (0, 0, 0), [(.001, 0), (.08, 0), (.085, .02), (.085, .09), (.086, .09), (.086, .2), (.085, .2), (.07, .26), (.028, .285), (.028, .32), (.001, .32)], (150, 200, 232), 10, a, (4, 5), [(150, 200, 232)] * 8 + [(40, 110, 200)] * 2); m.box(s, (0, .3, 0), (.13, .012, .016), (40, 110, 200))
    elif f == 'can': r = w / 2; m.lathe(s, (0, 0, 0), [(.001, 0), (r, 0), (r, h * .06), (r * .985, h * .06), (r * .985, h * .94), (r, h * .94), (r, h), (r * .9, h), (r * .9, h * .96), (.001, h * .96)], (190, 194, 198), 12, a, (3, 4))
    elif f == 'jar': r = w / 2; m.lathe(s, (0, 0, 0), [(.001, 0), (r * .95, 0), (r, h * .05), (r, h * .15), (r * 1.01, h * .15), (r * 1.01, h * .62), (r, h * .62), (r * .8, h * .8), (r * .86, h * .8), (r * .86, h), (.001, h)], c, 12, a, (4, 5), [dim(c, 1.1)] * 8 + [c2] * 2)
    elif f == 'cup': r = w / 2; m.lathe(s, (0, 0, 0), [(.001, 0), (r * .76, 0), (r * .96, h * .93), (r, h * .93), (r, h), (.001, h)], W, 12, a, (1, 2), [W, W, c2, c2, c2])
    elif f == 'roll':
        for x in (-1, 1):
            for y in (0, 1): m.lathe(s, (x * w / 4, y * h / 2, 0), [(.001, 0), (w / 4, 0), (w / 4, h / 2), (.02, h / 2), (.02, h / 2 - .01), (.001, h / 2 - .01)], (246, 248, 250), 10)
        m.quad(s, (-w / 2 * .9, h * .12, d / 2 + .004), (w / 2 * .9, h * .12, d / 2 + .004), (w / 2 * .9, h * .88, d / 2 + .004), (-w / 2 * .9, h * .88, d / 2 + .004), W, a)
    elif f == 'eggs':
        m.box(s, (0, .02, 0), (w, .04, d), (176, 172, 162)); [m.ball(s, ((i - 2) * .046, .045, (j - .5) * .05), .021, (236, 206, 170) if (i + j) % 3 else (246, 232, 214), 6, 4, 1.25) for i in range(5) for j in range(2)]
    elif f == 'lepyoshka':
        r = w / 2; m.lathe(s, (0, 0, 0), [(.001, 0), (r * .9, 0), (r, h * .5), (r * .93, h * .95), (r * .72, h), (r * .55, h * .55), (.001, h * .45)], c, 16, colors=[dim(c, .7), dim(c, .9), c, dim(c, 1.12), (236, 186, 112), (240, 196, 130)])
        [m.box(s, (r * .3 * q * math.cos(t), h * .5, r * .3 * q * math.sin(t)), (.007, .006, .007), (70, 46, 30)) for q in (.5, 1, 1.4) for t in [i * math.pi / 3 + q for i in range(6)]]
    elif f == 'patir':
        r = w / 2; m.lathe(s, (0, 0, 0), [(.001, 0), (r * .94, 0), (r, h * .5), (r * .9, h), (.001, h * .92)], c, 16, colors=[dim(c, .7), dim(c, .9), dim(c, 1.05), dim(c, 1.12)]); [m.box(s, (0, h * .97, 0), (r * 1.5, .004, .012), (186, 126, 60), y) for y in (0, 45, 90, 135)]
    elif f == 'loaf': m.box(s, (0, h * .4, 0), (w, h * .8, d), c, shade=dict(t=.9, d=.6)); m.box(s, (0, h * .85, 0), (w * .96, h * .3, d * .9), dim(c, 1.15)); [m.box(s, (x * w * .27, h * 1.0, 0), (.012, .006, d * .7), dim(c, .7), 20) for x in (-1, 0, 1)]
    elif f == 'somsa':
        p = [(-w / 2, d / 2), (w / 2, d / 2), (0, -d / 2)]; m.poly(s, p, 0, h * .6, c); m.poly(s, [(x * .75, z * .7) for x, z in p], h * .6, h, dim(c, 1.14)); [m.box(s, (x, h + .002, .012), (.006, .004, .006), (60, 40, 30)) for x in (-.015, 0, .015)]
    elif f == 'fruit':
        r = w / 2; q = h / w; m.ball(s, (0, h / 2, 0), r, c, 8, 6, q); 
        if k in ('olma', 'olma_y', 'mandarin', 'pomidor', 'anor'): m.box(s, (0, h * .98, 0), (.02, .012, .02) if k != 'anor' else (.028, .02, .028), (70, 110, 50) if k != 'anor' else (150, 40, 40))
        if k == 'karam': [m.ball(s, (.05 * math.cos(t), h * .5, .05 * math.sin(t)), r * .85, dim(c, .8 + .1 * i), 7, 5, q) for i, t in enumerate((0, 2.1, 4.2))]
    elif f == 'melon':
        m.ball(s, (0, 0, 0), h / 2, c, 10, 8, 1.8); 
        for g_ in m.p.values():
            for i in range(len(g_[0])): P = g_[0][i]; g_[0][i] = np.column_stack([P[:, 1], -P[:, 0] + h / 2, P[:, 2]]); N = g_[1][i]; g_[1][i] = np.column_stack([N[:, 1], -N[:, 0], N[:, 2]])
    elif f == 'watermelon':
        m.ball(s, (0, h / 2, 0), h / 2, c, 16, 6, 1.0); C = m.p[s][3][0]
        # полосы: через одну долю
        n = 17; tot = len(C)
        pi = 0
        for part in m.p[s][3]:
            for v in range(len(part)): part[v] = (34, 82, 36) if (v // 2) % 4 < 2 else (112, 158, 74)
    elif f in ('cucumber', 'carrot'):
        L = d; prof = [(.001, 0), (w * .3, L * .04), (w * .5, L * .2), (w * .5, L * .75), (w * .3, L * .95), (.001, L)] if f == 'cucumber' else [(.001, 0), (w * .15, L * .05), (w * .5, L * .8), (w * .42, L * .95), (.001, L)]
        m.lathe(s, (0, 0, 0), prof, c, 7)
        for g_ in m.p.values():
            for i in range(len(g_[0])): P = g_[0][i]; g_[0][i] = np.column_stack([P[:, 0], w / 2 - P[:, 2] * 1, P[:, 1] - L / 2]); N = g_[1][i]; g_[1][i] = np.column_stack([N[:, 0], -N[:, 2], N[:, 1]])
        m.box(s, (0, w / 2, L / 2), (.016, .016, .03), (70, 130, 50))
    elif f == 'pepper': m.lathe(s, (0, 0, 0), [(.001, .004), (w * .3, 0), (w * .42, h * .3), (w * .5, h * .7), (w * .35, h * .88), (.001, h * .8)], c, 8); m.box(s, (0, h * .92, 0), (.014, .035, .014), (70, 130, 50))
    elif f == 'greens':
        for i in range(9): m.box(s, ((i % 3 - 1) * .03, .03 + (i // 3) * .012, .03 + (i % 2) * .02), (.035, .022, .13), dim(c, .8 + .06 * i), (i - 4) * 6)
        m.box(s, (0, .03, -.07), (.045, .04, .12), (120, 176, 90)); m.box(s, (0, .03, -.05), (.052, .046, .012), (220, 60, 60))
    elif f == 'banana':
        for i in range(4):
            x = (i - 1.5) * .034; pts = [(x, .03 + .045 * math.sin(t * math.pi), -.07 + .14 * t) for t in (0, .25, .5, .75, 1)]
            for p, q in zip(pts, pts[1:]): m.rod(s, p, q, .017, dim(c, .92 + .04 * i), 6)
        m.box(s, (0, .035, -.075), (.11, .02, .025), (120, 96, 40))
    elif f == 'grape':
        r = random.Random(3)
        for z in range(6):
            for i in range(5 - z // 2): m.ball(s, ((i - (4 - z // 2) / 2) * .026, .02 + r.random() * .035, -.06 + z * .024), .015, dim(c, r.uniform(.8, 1.35)), 6, 4)
        m.rod(s, (0, .05, -.08), (0, .055, -.02), .004, (110, 90, 50), 4)
    elif f == 'meat':
        m.box(s, (0, .012, 0), (w, .024, d), (28, 28, 32)); m.box(s, (0, h * .55, 0), (w * .86, h * .7, d * .8), c, shade=dict(l=.85, r=.85, f=.92))
        if k == 'gosht': [m.box(s, (x, h * .905, z), (.05, .004, .012), (240, 214, 206), y) for x, z, y in ((-.04, .02, 20), (.04, -.02, -15), (0, .045, 5))]
        else: [m.box(s, (x * .025, h * .91, 0), (.008, .006, d * .75), (232, 140, 132)) for x in range(-3, 4)]
    elif f == 'chicken': m.box(s, (0, .01, 0), (w, .02, d), (250, 250, 250)); m.ball(s, (0, .055, 0), .062, c, 8, 6, .75); [m.ball(s, (x * .07, .05, .035), .03, dim(c, .95), 7, 5) for x in (-1, 1)]; [m.rod(s, (x * .07, .05, .05), (x * .045, .06, .085), .01, (250, 230, 210), 5) for x in (-1, 1)]
    elif f == 'sausage':
        for a_, b_, col in ((-w / 2, -w * .42, (230, 200, 120)), (-w * .42, w * .42, c), (w * .42, w / 2, (230, 200, 120))): m.rod(s, (a_, h / 2, 0), (b_, h / 2, 0), h / 2 * (1 if col == c else .5), col, 9)
        for x in (-1, 1): m.lathe(s, (0, 0, 0), [(.001, 0), (.001, .001)], c, 3)
        m.box(s, (0, h / 2, d / 2 + .001), (w * .3, h * .5, .004), (250, 240, 220))
    return m
