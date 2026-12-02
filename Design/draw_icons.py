import sys, math
from PIL import Image, ImageDraw
OUT = sys.argv[1]
S = 4                      # Supersampling
W, H = 340*S, 260*S        # Ordner-Format wie in der Vorlage
BLACK=(20,20,20,255); WHITE=(255,255,255,255); YEL=(245,184,0,255)
TEAL=(14,154,167,255); ORANGE=(232,80,30,255); MAG=(168,65,140,255); BLUE=(28,111,209,255); GREEN=(106,170,58,255)

def s(v): return int(v*S)

def folder(tab):
    im = Image.new("RGBA", (W, H), (0,0,0,0)); d = ImageDraw.Draw(im)
    # Reiter rechts oben (Trapez + Rundung)
    d.polygon([(s(150),s(52)),(s(190),s(10)),(s(310),s(10)),(s(326),s(30)),(s(326),s(60)),(s(150),s(60))], fill=tab)
    d.rounded_rectangle([s(205),s(8),s(326),s(60)], s(18), fill=tab)
    d.rounded_rectangle([s(4),s(48),s(330),s(250)], s(30), fill=BLACK)
    return im, d

def doc(d, x, y, w, h, fill=WHITE, fold=0.28):
    f = w*fold
    d.rounded_rectangle([s(x),s(y),s(x+w),s(y+h)], s(10), fill=fill)
    d.polygon([(s(x+w-f),s(y-1)),(s(x+w+1),s(y-1)),(s(x+w+1),s(y+f))], fill=BLACK)
    d.polygon([(s(x+w-f),s(y)),(s(x+w-f),s(y+f)),(s(x+w),s(y+f))], fill=(200,200,200,255))

def bar(d, x0, x1, y, t=7, fill=BLACK):
    d.rounded_rectangle([s(x0),s(y-t/2),s(x1),s(y+t/2)], s(t/2), fill=fill)

def frame(d, x, y, w, h, inner=None):
    d.rounded_rectangle([s(x),s(y),s(x+w),s(y+h)], s(7), fill=WHITE)
    d.rectangle([s(x+14),s(y+5),s(x+w-14),s(y+h-5)], fill=BLACK)
    for k in range(3):
        yy = y+6+k*(h-12)/3+2
        for xx in (x+4, x+w-11):
            d.rectangle([s(xx),s(yy),s(xx+7),s(yy+(h-12)/3-5)], fill=BLACK)
    d.rectangle([s(x+17),s(y+8),s(x+w-17),s(y+h-8)], fill=WHITE)

def note(d, x, y, sc=1.0, fill=WHITE):
    # Doppel-Achtelnote
    r=13*sc
    d.ellipse([s(x),s(y+52*sc),s(x+2*r+4),s(y+52*sc+2*r-4)], fill=fill)
    d.ellipse([s(x+44*sc),s(y+44*sc),s(x+44*sc+2*r+4),s(y+44*sc+2*r-4)], fill=fill)
    d.rectangle([s(x+2*r-4),s(y+4*sc),s(x+2*r+5),s(y+64*sc)], fill=fill)
    d.rectangle([s(x+44*sc+2*r-4),s(y-4*sc),s(x+44*sc+2*r+5),s(y+56*sc)], fill=fill)
    d.polygon([(s(x+2*r-4),s(y+4*sc)),(s(x+44*sc+2*r+5),s(y-8*sc)),(s(x+44*sc+2*r+5),s(y+10*sc)),(s(x+2*r-4),s(y+22*sc))], fill=fill)

def arrow_arc(d, cx, cy, r, a0, a1, fill=WHITE, t=8, head_at_end=True):
    d.arc([s(cx-r),s(cy-r),s(cx+r),s(cy+r)], a0, a1, fill=fill, width=s(t))
    a = math.radians(a1 if head_at_end else a0)
    px, py = cx + r*math.cos(a), cy + r*math.sin(a)
    tang = a + (math.pi/2 if head_at_end else -math.pi/2)
    hx, hy = math.cos(tang), math.sin(tang); nx, ny = math.cos(a), math.sin(a)
    L=16
    d.polygon([(s(px+hx*L),s(py+hy*L)),(s(px-nx*L*0.7),s(py-ny*L*0.7)),(s(px+nx*L*0.7),s(py+ny*L*0.7))], fill=fill)

def save(im, name):
    im.resize((W//S, H//S), Image.LANCZOS).save(f"{OUT}/{name}.png")

# 1 Transkription
im,d = folder(TEAL)
for i,h in enumerate([18,40,70,52,90,58,34,20]):
    x = 22+i*13; bar(d, x, x, 150, t=0) ; d.rounded_rectangle([s(x-3.5),s(150-h/2),s(x+3.5),s(150+h/2)], s(3.5), fill=WHITE)
d.polygon([(s(128),s(140)),(s(142),s(140)),(s(142),s(130)),(s(160),s(150)),(s(142),s(170)),(s(142),s(160)),(s(128),s(160))], fill=YEL)
doc(d, 175, 92, 118, 126)
for y,x1 in [(122,268),(144,268),(166,268),(188,250)]: bar(d, 192, x1, y, t=9)
save(im, "Transcribe")

# 2 Umwandlung
im,d = folder(ORANGE)
frame(d, 24, 110, 104, 84)
d.polygon([(s(66),s(134)),(s(66),s(170)),(s(94),s(152))], fill=BLACK)
doc(d, 186, 104, 100, 106)
note(d, 205, 128, sc=0.62, fill=BLACK)
arrow_arc(d, 156, 150, 82, 210, 300, t=9)
arrow_arc(d, 156, 150, 82, 50, 130, t=9, head_at_end=False)
save(im, "Convert")

# 3 Schnittliste
im,d = folder(YEL)
d.rounded_rectangle([s(22),s(112),s(312),s(178)], s(8), fill=WHITE)
for k in range(3):
    for xx in (28, 300):
        d.rectangle([s(xx),s(118+k*20),s(xx+7),s(130+k*20)], fill=BLACK)
for xx in (44, 132, 222):
    d.rectangle([s(xx),s(118),s(xx+76),s(172)], fill=WHITE)
for xx in (124, 212):
    d.rectangle([s(xx),s(112),s(xx+6),s(178)], fill=BLACK)
for i in range(22):
    x = 26+i*13.2; h = 18 if i % 4 == 0 else 11
    d.rectangle([s(x),s(214-h),s(x+4),s(214)], fill=WHITE)
d.rectangle([s(176),s(88),s(182),s(218)], fill=YEL)
d.polygon([(s(176),s(76)),(s(206),s(90)),(s(176),s(104))], fill=YEL)
save(im, "Schnittliste")

# 4 Insertliste
im,d = folder(MAG)
for i in range(3):
    y = 82+i*56
    frame(d, 22, y, 92, 46)
    cx, cy = 68, y+23
    if i == 0: d.polygon([(s(cx-9),s(cy-12)),(s(cx-9),s(cy+12)),(s(cx+12),s(cy))], fill=BLACK)
    if i == 1:
        d.polygon([(s(cx-22),s(cy+12)),(s(cx-6),s(cy-10)),(s(cx+4),s(cy+2)),(s(cx+10),s(cy-6)),(s(cx+22),s(cy+12))], fill=BLACK)
    if i == 2:
        d.rectangle([s(cx-14),s(cy-13),s(cx+14),s(cy-8)], fill=BLACK); d.rectangle([s(cx-3),s(cy-13),s(cx+3),s(cy+13)], fill=BLACK)
        d.rectangle([s(cx-9),s(cy+9),s(cx+9),s(cy+13)], fill=BLACK)
    bar(d, 134, 296, y+12, t=10, fill=WHITE); bar(d, 134, 240, y+32, t=10, fill=WHITE)
save(im, "Insertliste")

# 5 AKM-Liste
im,d = folder(BLUE)
note(d, 22, 102, sc=1.15)
for i,c in enumerate([YEL, MAG, TEAL]):
    y = 86+i*56
    d.rounded_rectangle([s(150),s(y),s(186),s(y+36)], s(6), fill=c)
    d.line([(s(158),s(y+18)),(s(166),s(y+27)),(s(180),s(y+9))], fill=BLACK, width=s(6), joint="curve")
    bar(d, 204, 306, y+10, t=9, fill=WHITE); bar(d, 204, 280, y+27, t=9, fill=WHITE)
save(im, "AKMListe")

# 6 Dialogliste
im,d = folder(GREEN)
d.rounded_rectangle([s(168),s(150),s(306),s(226)], s(30), fill=YEL)
d.polygon([(s(268),s(220)),(s(300),s(244)),(s(286),s(212))], fill=YEL)
d.rounded_rectangle([s(34),s(76),s(236),s(190)], s(30), fill=WHITE)
d.polygon([(s(70),s(184)),(s(60),s(236)),(s(110),s(186))], fill=WHITE)
for y,x1 in [(108,212),(132,212),(156,170)]: bar(d, 64, x1, y, t=12)
d.rounded_rectangle([s(40),s(82),s(230),s(184)], s(26), outline=BLACK, width=s(0))
save(im, "Dialogliste")
print("ok")
