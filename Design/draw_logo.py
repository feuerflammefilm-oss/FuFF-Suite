import sys, math
from PIL import Image, ImageDraw, ImageFilter
OUT=sys.argv[1]
S=4; N=1024*S
BLACK=(20,20,20,255); CREAM=(250,243,234,255); YEL=(245,184,0,255)
def s(v): return int(v*S)

def logo(size=1024, bg=None):
    im=Image.new("RGBA",(N,N),(0,0,0,0)); d=ImageDraw.Draw(im)
    cx,cy,r=600,640,290
    # Flamme: drei weich geschwungene Zungen nach links oben (Bézier-Kurven)
    def bez(p0,c1,c2,p1,n=40):
        return [((1-t)**3*p0[0]+3*(1-t)**2*t*c1[0]+3*(1-t)*t**2*c2[0]+t**3*p1[0],
                 (1-t)**3*p0[1]+3*(1-t)**2*t*c1[1]+3*(1-t)*t**2*c2[1]+t**3*p1[1]) for t in [i/n for i in range(n+1)]]
    pts=[]
    pts+=bez((cx+120,cy-r+10),(cx+40,cy-r-170),(cx-200,cy-r-260),(cx-330,cy-r-170))     # große Zunge, Spitze oben links
    pts+=bez((cx-330,cy-r-170),(cx-250,cy-r-170),(cx-170,cy-r-90),(cx-170,cy-r+20))     # Innenseite zurück
    pts+=bez((cx-170,cy-r+20),(cx-250,cy-r-20),(cx-350,cy-r+10),(cx-390,cy-r+80))      # zweite Zunge nach links
    pts+=bez((cx-390,cy-r+80),(cx-320,cy-r+70),(cx-260,cy-r+110),(cx-245,cy-r+175))
    pts+=bez((cx-245,cy-r+175),(cx-300,cy-r+170),(cx-360,cy-r+210),(cx-370,cy-r+280))  # dritte, kleine Zunge
    pts+=bez((cx-370,cy-r+280),(cx-330,cy-r+270),(cx-290,cy-r+300),(cx-r+10,cy))
    d.polygon([(s(x),s(y)) for x,y in pts]+[(s(cx),s(cy))], fill=BLACK)
    d.ellipse([s(cx-r),s(cy-r),s(cx+r),s(cy+r)], fill=BLACK)
    # Löcher der Filmrolle
    for k in range(5):
        a=math.radians(-90+k*72+20); hr=62; rr=r*0.58
        x,y=cx+rr*math.cos(a), cy+rr*math.sin(a)
        d.ellipse([s(x-hr),s(y-hr),s(x+hr),s(y+hr)], fill=(0,0,0,0))
    d.ellipse([s(cx-26),s(cy-26),s(cx+26),s(cy+26)], fill=(0,0,0,0))
    return im

lg=logo()
# freistehendes Logo (für die Seitenleiste)
lg.resize((512,512),Image.LANCZOS).save(f"{OUT}/Logo.png")
# App-Icon: helles Feld wie der Hintergrund der Vorlage, Logo, gelber Strich
icon=Image.new("RGBA",(N,N),(0,0,0,0))
sh=Image.new("RGBA",(N,N),(0,0,0,0)); ImageDraw.Draw(sh).rounded_rectangle([s(100),s(114),s(924),s(938)],s(185),fill=(0,0,0,90))
icon.alpha_composite(sh.filter(ImageFilter.GaussianBlur(s(16))))
ImageDraw.Draw(icon).rounded_rectangle([s(100),s(100),s(924),s(924)],s(185),fill=CREAM)
small=lg.resize((int(N*0.70),int(N*0.70)),Image.LANCZOS)
icon.alpha_composite(small,(int(N*0.13),int(N*0.07)))
ImageDraw.Draw(icon).rounded_rectangle([s(250),s(800),s(774),s(834)],s(17),fill=YEL)
icon.resize((1024,1024),Image.LANCZOS).save(f"{OUT}/AppIcon.png")
print("ok")
