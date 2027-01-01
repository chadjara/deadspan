"""Renders the menu pictures and the app icon from the game's own models and shading.

    node Tools/models/build.js
    pip install playwright pillow && playwright install chromium
    python3 Tools/pictures/render.py
"""
import functools, http.server, json, math, pathlib, tempfile, threading, urllib.parse
from PIL import Image, ImageDraw, ImageFilter
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parents[2]
TEMP = tempfile.mkdtemp()


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args): pass


def shots(jobs):
    """Each job is (file, models to show, camera, width, height, extra options for the page)."""
    server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Quiet, directory=str(ROOT)))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    with sync_playwright() as p:
        browser = p.chromium.launch(args=['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'])
        for out, show, cam, w, h, extra in jobs:
            page = browser.new_page(viewport={'width': w, 'height': h})
            query = urllib.parse.urlencode({'show': json.dumps(show), 'cam': json.dumps(cam), 'w': w, 'h': h, **extra})
            page.goto(f'http://127.0.0.1:{server.server_address[1]}/Tools/pictures/preview.html?{query}')
            page.wait_for_function("document.title.startsWith('READY')||document.title.startsWith('ERR')", timeout=120000)
            if page.title() != 'READY 0': raise SystemExit(page.title())
            import base64
            picture = page.evaluate("document.getElementById('c').toDataURL('image/png')").split(',')[1]
            open(out, 'wb').write(base64.b64decode(picture))
            page.close()
        browser.close()
    server.shutdown()


# MARK: Guns, droids and bosses for the menus

H=(0.14,1.075,-0.245); MK=0xFF8A3C
T=[0xC3CACD,0xF0B62E,0x77835F,0xFFFFFF,0x434A5C,0xFFF6DE]
j=[]
for i in range(15):
    y=1.17; c,s=math.cos(y),math.sin(y); hz=H[2]-0.25
    x=H[0]*c+hz*s; z=hz*c-H[0]*s
    j.append((TEMP + f'/pg{i}.png',[{'n':f'gun-{i}','x':-x,'y':-H[1],'z':-z,'yaw':y,'tint':MK,'swing':0,'phase':1.5708}],{'e':[0,.35,3.4],'t':[0,0.02,0],'f':22},1000,520,{'clear':1}))
for g in range(6): j.append((TEMP + f'/pn{g}.png',[{'n':f'walker-{g}','yaw':.42,'tint':T[g],'phase':.9,'swing':.42}],{'e':[0,1.35,5.2],'t':[0,.98,0],'f':26},760,1000,{'clear':1}))
for t in range(10): j.append((TEMP + f'/pb{t}.png',[{'n':f'boss-{t}','yaw':.38,'phase':1,'swing':.28,'raise':.15}],{'e':[0,6.6,26],'t':[0,5.6,0],'f':32},900,1000,{'clear':1}))
shots(j)
R = str(ROOT / 'App/Resources') + '/'
def fit(src,dst,w,h):
    im=Image.open(src).convert('RGBA'); im=im.crop(im.getbbox()); im.thumbnail((w,h),Image.LANCZOS); im.save(R+dst,optimize=True)
for i in range(15):
    # Same scale for every gun, so a pistol looks smaller than a rocket launcher.
    im=Image.open(TEMP + f'/pg{i}.png').convert('RGBA'); im=im.crop(im.getbbox()); k=min(1.0,404/im.width,194/im.height); im=im.resize((round(im.width*k),round(im.height*k)),Image.LANCZOS)
    c=Image.new('RGBA',(410,200)); c.paste(im,((410-im.width)//2,(200-im.height)//2)); c.save(R+f'gun-{i}.png',optimize=True)
for g in range(6): fit(TEMP + f'/pn{g}.png',f'generation-{g}.png',420,620)
for t in range(10): fit(TEMP + f'/pb{t}.png',f'boss-{t}.png',520,620)

# MARK: The app icon

S=1024
# The eye behind, the Gunner in front.
shots([(TEMP+'/i1.png',[{'n':'boss-5','yaw':0.0,'phase':1,'swing':0}],{'e':[0,9.0,9.2],'t':[0,9.1,0],'f':36},S,S,{'clear':1,'night':1}),
       (TEMP+'/i2.png',[{'n':'gunner','yaw':-0.42,'tint':0xF07A1E,'phase':1.57,'swing':0},{'n':'gun-3','yaw':-0.42,'tint':0xFFD23C,'phase':1.57,'swing':0}],{'e':[0,1.95,3.1],'t':[0.02,1.52,0],'f':25},S,S,{'clear':1})])
bg=Image.new('RGB',(S,S)); px=bg.load()
for y in range(S):
    for x in range(S):
        d=math.hypot(x-512,y-400)/760; a=max(0,1-d); px[x,y]=(int(10+70*a*a),int(38+52*a),int(44+50*a))
eye=Image.open(TEMP+'/i1.png').convert('RGBA'); man=Image.open(TEMP+'/i2.png').convert('RGBA')
eye=eye.resize((1260,1260),Image.LANCZOS); bg=bg.convert('RGBA'); bg.paste(eye,(-118,-230),eye)
cx,cy=512,394
for r,c,bl in ((330,(255,70,30,110),120),(150,(255,60,24,255),34),(78,(255,150,90,255),16),(40,(255,240,220,255),8)):
    g=Image.new('RGBA',(S,S),(0,0,0,0)); ImageDraw.Draw(g).ellipse((cx-r,cy-r,cx+r,cy+r),fill=c); bg=Image.alpha_composite(bg,g.filter(ImageFilter.GaussianBlur(bl)))
sh=Image.new('RGBA',(S,S),(4,16,20,0)); sh.putalpha(man.split()[3].filter(ImageFilter.GaussianBlur(26)).point(lambda v:int(v*.75))); 
m2=man.resize((940,940),Image.LANCZOS); s2=sh.resize((940,940))
bg.paste(s2,(42,210),s2); bg.paste(m2,(42,230),m2)
bg.convert('RGB').save(ROOT / 'App/Assets.xcassets/AppIcon.appiconset/icon.png')
