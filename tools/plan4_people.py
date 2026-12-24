"""Люди сюжета как в ролике: записи 133-137 в assets/people/people.json. Старые не трогает. python tools/plan4_people.py"""
import json, math
F = 'assets/people/people.json'
UT, LT, HD, LUA, LLA, LH, RUA, RLA, RH, LUL, LLL, LF, RUL, RLL, RF = range(1, 16)
BOX, CYL, BALL = 1, 2, 3
BLACK, WHITE = [16, 16, 18], [246, 246, 244]


def eyes(big=1.0, y=0.1, brow=None, angry=0):
    out = []
    for s in (-1, 1):
        out += [[HD, BALL, .34 * big, .44 * big, .14, s * .24, y, -.55, WHITE],
                [HD, BALL, .19 * big, .27 * big, .08, s * .22, y - .01, -.61, [14, 12, 12]],
                [HD, BALL, .06, .08, .04, s * .22 + .04, y + .07, -.65, WHITE]]
        if brow:
            out.append([HD, BOX, .32, .07, .08, s * .25, y + .3 * big, -.55, brow, 0, 0, -s * angry])
    return out


def mouth(c=(120, 44, 40)):
    return [[HD, BOX, .22, .045, .05, 0, -.27, -.585, list(c)]]


def curls(c, front=-.5):
    """пышные кудри: шары по куполу головы и чуб"""
    out = [[HD, BALL, 1.36, .75, 1.3, 0, .42, .06, c], [HD, BALL, 1.34, .95, .8, 0, .1, .32, c]]
    for ring, (r, y, n, size) in enumerate(((.52, .42, 11, .46), (.38, .68, 8, .46), (.12, .82, 3, .5))):
        for i in range(n):
            a = 2 * math.pi * (i + ring * .5) / n
            x, z = r * math.sin(a), r * math.cos(a) + .02
            out.append([HD, BALL, size, size * .86, size, round(x, 3), round(y + .03 * ((i * 7) % 3), 3), round(z, 3), c])
    out += [[HD, BALL, .3, .24, .2, x, .4, front, c] for x in (-.3, -.08, .14, .34)]
    return out


def shoes(c, sole):
    out = []
    for s in (LF, RF):
        out += [[s, BOX, 1.06, .3, 1.24, 0, .02, -.1, c], [s, BOX, 1.1, .1, 1.3, 0, -.12, -.1, sole]]
    return out


def cuffs(c, seg=(LH, RH)):
    return [[s, BOX, 1.02, .33, 1.02, 0, -.01, 0, c] for s in seg]


def hero():
    red, dark, yellow, skin = [204, 26, 30], [150, 16, 22], [250, 200, 40], [176, 110, 66]
    d = curls([22, 19, 22]) + eyes(1.22, .1, [22, 19, 22]) + mouth() + shoes(WHITE, [214, 214, 210]) + cuffs(skin)
    d += [[UT, BOX, .62, 1.0, .06, 0, .3, -.51, WHITE], [LT, BOX, 2.02, .42, 1.03, 0, 0, 0, dark],
          [UT, BOX, 2.02, .13, .1, 0, .12, -.48, yellow], [UT, BOX, 2.02, .13, .1, 0, -.16, -.48, yellow],
          [UT, BOX, .06, 1.6, .08, 0, -.62, -.52, dark],
          [UT, BOX, .3, .5, .12, -.36, .62, -.52, dark, 0, 0, 22], [UT, BOX, .3, .5, .12, .36, .62, -.52, dark, 0, 0, -22]]
    d += [[s, BOX, 1.04, .16, 1.04, 0, -.34, 0, dark] for s in (LLA, RLA)]
    return dict(name='Таксист', key='Hero', role='story', stat='taxi', height=6.0, skin=skin, torso=red, larm=red, rarm=red,
                lleg=[34, 42, 76], rleg=[34, 42, 76], details=d)


def scarf():
    c, skin = [30, 30, 34], [150, 96, 62]
    d = eyes(1.0, .13, BLACK, 14) + [[HD, CYL, .62, 1.3, 1.3, 0, -.29, 0, BLACK, 0, 0, 90], [HD, BOX, .5, .5, .3, .3, -.5, .6, BLACK, 20, 0, 0],
        [HD, BALL, 1.36, .8, 1.36, 0, .42, .02, [20, 20, 23]], [HD, CYL, .24, 1.38, 1.38, 0, .35, .02, [38, 38, 43], 0, 0, 90]]
    d += [[UT, BOX, .05, 1.6, .06, 0, 0, -.52, [62, 62, 68]], [LT, BOX, 2.04, .2, 1.05, 0, -.08, 0, [58, 50, 44]]]
    d += shoes([24, 24, 27], BLACK) + cuffs([22, 22, 25])
    return dict(name='Чёрный Шарф', key='Black Scarf', role='story', stat='criminal', height=6.1, skin=skin, torso=c, larm=c, rarm=c,
                lleg=[24, 24, 28], rleg=[24, 24, 28], details=d)


def shadow():
    top, red, skin = [104, 20, 38], [196, 24, 32], [196, 140, 98]
    d = eyes(1.0, .14, BLACK, 16) + curls([12, 12, 15], -.46)
    d += [[HD, CYL, .62, 1.32, 1.32, 0, -.29, 0, red, 0, 0, 90], [UT, CYL, .3, 1.5, 1.5, 0, .82, 0, red, 0, 0, 90],
          [UT, BOX, .42, 1.3, .14, .45, .1, .58, red, 8, 0, 6], [UT, BOX, .05, 1.6, .06, 0, 0, -.52, [60, 10, 22]],
          [LT, BOX, 2.04, .2, 1.05, 0, -.08, 0, [30, 28, 30]]]
    d += shoes([26, 26, 29], BLACK) + cuffs([22, 22, 25])
    return dict(name='Тень', key='Shadow', role='story', stat='criminal', height=6.25, skin=skin, torso=top, larm=top, rarm=top,
                lleg=[22, 22, 26], rleg=[22, 22, 26], details=d)


def professor():
    white, hair, skin, purple = [238, 236, 228], [236, 236, 234], [222, 172, 134], [112, 52, 150]
    d = eyes(1.0, .1, hair) + mouth()
    d += [[HD, BALL, 1.34, .8, .9, 0, .2, .3, hair], [HD, BALL, .4, .55, .8, -.58, .12, .1, hair], [HD, BALL, .4, .55, .8, .58, .12, .1, hair],
          [HD, BALL, 1.2, .4, 1.1, 0, .58, .12, hair], [HD, BALL, .4, .17, .16, -.17, -.17, -.6, hair, 0, 0, 14], [HD, BALL, .4, .17, .16, .17, -.17, -.6, hair, 0, 0, -14]]
    frame = [40, 34, 34]
    for s in (-1, 1):
        d += [[HD, BOX, .44, .05, .05, s * .25, .33, -.68, frame], [HD, BOX, .44, .05, .05, s * .25, -.11, -.68, frame],
              [HD, BOX, .05, .44, .05, s * .47, .11, -.68, frame], [HD, BOX, .05, .44, .05, s * .04, .11, -.68, frame], [HD, BOX, .04, .05, .6, s * .6, .2, -.38, frame]]
    d += [[UT, BOX, .7, 1.3, .06, 0, .2, -.51, [250, 250, 250]], [UT, BOX, .2, 1.2, .07, 0, .1, -.54, purple], [UT, BOX, .26, .2, .09, 0, .7, -.55, purple],
          [UT, BOX, .24, 1.3, .1, -.46, .15, -.53, [214, 210, 200], 0, 0, 12], [UT, BOX, .24, 1.3, .1, .46, .15, -.53, [214, 210, 200], 0, 0, -12],
          [LT, BOX, 2.04, .42, 1.04, 0, 0, 0, white]]
    brown = [112, 66, 36] # портфель в левой руке
    d += [[LH, BOX, .42, 1.0, 1.6, 0, -.85, 0, brown], [LH, BOX, .46, .14, 1.64, 0, -.55, 0, [84, 48, 26]], [LH, BOX, .12, .3, .6, 0, -.28, 0, [60, 34, 20]], [LH, BOX, .47, .16, .2, 0, -.62, -.4, [220, 180, 80]]]
    d += shoes([70, 46, 32], [40, 28, 20]) + cuffs(skin)
    return dict(name='Профессор Азиз', key='Professor Aziz', role='story', stat='official', height=5.9, skin=skin, torso=white, larm=white, rarm=white,
                lleg=[92, 84, 78], rleg=[92, 84, 78], details=d)


def karim():
    robe, trim, hair, skin = [30, 52, 104], [226, 186, 76], [240, 240, 238], [206, 152, 112]
    d = eyes(.95, .12, hair) + [[HD, CYL, .46, 1.14, 1.14, 0, .62, 0, BLACK, 0, 0, 90], [HD, BALL, 1.24, .5, .8, 0, .22, .3, hair]]
    for i in range(8): # белый узор дўппи
        a = 2 * math.pi * (i + .5) / 8
        d.append([HD, BALL, .13, .2, .13, round(.55 * math.sin(a), 3), .62, round(.55 * math.cos(a), 3), hair])
    d += [[HD, BALL, .42, .2, .2, -.17, -.15, -.58, hair, 0, 0, 14], [HD, BALL, .42, .2, .2, .17, -.15, -.58, hair, 0, 0, -14],
          [HD, BALL, .84, .62, .5, 0, -.52, -.38, hair], [HD, BALL, .5, .6, .36, 0, -.8, -.42, hair]]
    d += [[UT, BOX, .5, 1.6, .06, 0, 0, -.51, [240, 236, 226]], [UT, BOX, .14, 1.62, .1, -.3, 0, -.52, trim], [UT, BOX, .14, 1.62, .1, .3, 0, -.52, trim],
          [LT, BOX, 2.1, .3, 1.1, 0, .1, 0, [180, 40, 44]], [LUL, BOX, 1.06, 1.0, 1.14, 0, 0, 0, robe], [RUL, BOX, 1.06, 1.0, 1.14, 0, 0, 0, robe],
          [LUL, BOX, 1.08, .1, 1.16, 0, -.46, 0, trim], [RUL, BOX, 1.08, .1, 1.16, 0, -.46, 0, trim]]
    d += [[s, BOX, 1.05, .14, 1.05, 0, -.34, 0, trim] for s in (LLA, RLA)]
    d += shoes([60, 40, 30], [36, 24, 18]) + cuffs(skin)
    return dict(name='Карим-бобо', key='Karim bobo', role='story', stat='pensioner', height=5.7, skin=skin, torso=robe, larm=robe, rarm=robe,
                lleg=[60, 58, 62], rleg=[60, 58, 62], details=d)


p = json.load(open(F, encoding='utf-8'))
for i, who in enumerate((hero, scarf, shadow, professor, karim)):
    p[str(133 + i)] = who()
json.dump(p, open(F, 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, separators=(',', ':'))
print(len(p))
