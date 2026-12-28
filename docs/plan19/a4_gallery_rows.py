"""Галерейные корпуса в ряд = один дом (план 19, задача 5). Вставить в tools/port/blocks.py (A3)."""
import math
LONG,LONG_MID,JOIN=60.,80.,8.      # м: башни на обоих торцах; ещё вход посередине; зазор между корпусами одного дома

def joined(new,types=('G7','K4','D8')):
    """соседние корпуса на одной линии (двор в одну сторону, ширина и этажи те же, зазор до JOIN) -> одна строка на весь ряд.
    id первого корпуса по местной +X, h['ids']: все корпуса ряда"""
    ax=lambda h:((math.cos(h['yaw'])*h['yard'],-math.sin(h['yaw'])*h['yard']),(math.sin(h['yaw'])*h['yard'],math.cos(h['yaw'])*h['yard']))
    out=[h for h in new if h['type'] not in types];left=[h for h in new if h['type'] in types]
    while left:
        row=[left.pop(0)];u,v=ax(row[0]);a=row[0];pos=lambda h:(h['x']-a['x'])*u[0]+(h['z']-a['z'])*u[1]
        more=True
        while more:
            more=False
            for h in list(left):
                if h['type']!=a['type'] or h['floors']!=a['floors'] or abs(h['width']-a['width'])>.3:continue
                w=ax(h)[1]
                if w[0]*v[0]+w[1]*v[1]<.999 or abs((h['x']-a['x'])*v[0]+(h['z']-a['z'])*v[1])>.3:continue
                if any(-.5<abs(pos(h)-pos(o))-(h['length']+o['length'])/2<JOIN for o in row):row.append(h);left.remove(h);more=True
        row.sort(key=pos)
        if len(row)==1:out.append({**a,'ids':[a['id']]});continue
        x0=pos(row[0])-row[0]['length']/2;x1=pos(row[-1])+row[-1]['length']/2;m=(x0+x1)/2
        out.append({**row[0],'ids':[h['id'] for h in row],'x':round(a['x']+u[0]*m,2),'z':round(a['z']+u[1]*m,2),'length':round(x1-x0,2)})
    return out

def gallery_ways(h):
    """[(местная X, вид)] всех входов: 'door' дверь башни с земли, 'steps' ступени во двор 1,8 м (GalleryKit.doors и steps_x)"""
    t=h['tower'];L=h['length']/2
    l,r,mid=(t//10%10,t%10,t//100) if t>2 else ((abs(t),0,0) if t<0 else (0,max(t,1),0))
    a,b=-L+(5.2 if l==2 else 0),L-(5.2 if r==2 else 0);d=1.25 if h['type']=='K4' else 3.17;out=[]
    if l:out.append((a-d,'door'))
    if r:out.append((b+d,'door'))
    if mid:out.append(((a+b)/2,'steps'))
    if t>2 and h['type']=='G7':out+=[(a+.9,'steps')]*bool(l)+[(b-.9,'steps')]*bool(r)
    return out

def tower_field(h,free):
    """поле tower длинного дома; free(1 или -1): снаружи этого торца (+X, -X) можно поставить башню"""
    l,r=(1 if free(-1) else 2),(1 if free(1) else 2)
    return 100*(h['length']>=LONG_MID)+10*l+r
