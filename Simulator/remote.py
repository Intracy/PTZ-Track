"""SRG-Remote – lokaler Bedienversuch, ohne Gerätezugriff. Python >= 3.9."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import argparse, ipaddress, json, secrets, ssl, threading, time
from pathlib import Path
from collections import deque

ROOT = Path(__file__).resolve().parent / 'dist'
LOCK = threading.Lock()
CODE = f'{secrets.randbelow(10**8):08d}'
SESSIONS = {}
FAILURES = deque()
PROFILES = ['Totale', 'Standard', 'Halbnah', 'Nah']

SPEEDS = ['Ruhig','Normal','Sport']
CAMERAS = ['Kamera A','Kamera B']
SCENES = CAMERAS + ['Reserve']
DECK_KEY = secrets.token_urlsafe(24)

def qr_image(url):
    from reportlab.graphics.barcode import qrencoder as qr
    code=qr.QRCode(3,qr.QRErrorCorrectLevel.M)
    code.addData(url)
    code.make()
    cells=''.join(f'M{x+4} {y+4}h1v1h-1z' for y,row in enumerate(code.modules) for x,v in enumerate(row) if v)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="222" height="222" viewBox="0 0 37 37" shape-rendering="crispEdges"><rect width="37" height="37" fill="white"/><path d="{cells}"/></svg>').encode()

class Desk:
    def __init__(self):
        self.rev=0
        self.mode='Pause'
        self.live=False
        self.person=True
        self.lost=self.stable=None
        self.preview=self.program='Reserve'
        self.cam=0
        self.sizes=[1,2]
        self.speeds=[1,0]
        self.homes=[False,False]
        self.saved=[None,None]
        self.auto_cut=self.auto_size=False
        self.next_cut=self.next_size=0
        self.move='Steht'
        self.msg='Simulation bereit'
    @property
    def profile(self):return self.sizes[self.cam]
    @property
    def visible(self):return self.program==CAMERAS[self.cam]
    @property
    def home(self):return self.homes[self.cam]
    def change(self, message):
        self.msg=message
        self.rev+=1
    def tick(self,now):
        if self.mode!='Tracking':return
        if not self.person:
            if self.lost is None or now-self.lost<3:return
            if self.live:self.program='Reserve'
            homes=[self.program!=cam for cam in CAMERAS]
            if homes!=self.homes or self.preview!='Reserve':
                self.homes=homes
                self.preview='Reserve'
                self.change('Übersicht erreicht' if all(homes) else 'Rückfahrt im Programm gesperrt')
            if all(homes):self.lost=None
            return
        if self.stable is not None:
            if now<self.stable:return
            self.stable=None
            self.preview=CAMERAS[self.cam]
            if self.live:self.program=self.preview
            self.change(self.preview+(' im Programm' if self.live else ' in der Vorschau'))
        if self.auto_size and now>=self.next_size:
            self.next_size=now+8
            for i,name in enumerate(CAMERAS):
                if self.program!=name:
                    self.sizes[i]=1 if self.move!='Steht' or self.sizes[i]>=2 else 2
            self.change('Bildausschnitt außerhalb des Programms angepasst')
            self.next_cut=max(self.next_cut,now+1)
        if self.auto_cut and now>=self.next_cut:
            self.next_cut=now+12
            prev=self.program if self.live else self.preview
            self.preview=CAMERAS[1 if prev==CAMERAS[0] else 0]
            if self.live:self.program=self.preview
            self.change('Automatische Regie · '+self.preview)
    def execute(self,cmd,now):
        i=self.cam
        if cmd in ('Pause','Stopp','Tracking'):
            self.mode=cmd
            self.lost=self.stable=None
            self.next_cut=now+12
            self.next_size=now+8
            if cmd=='Tracking':
                if self.person:
                    self.homes=[False,False]
                    self.stable=now+.8
                else:self.lost=now
            else:self.live=False
        elif cmd in PROFILES:
            self.sizes[i]=PROFILES.index(cmd)
            self.next_size=now+8
        elif cmd in SPEEDS:self.speeds[i]=SPEEDS.index(cmd)
        elif cmd in CAMERAS:self.cam=CAMERAS.index(cmd)
        elif cmd=='Speichern':
            self.saved[i]=[self.sizes[i],self.speeds[i]]
        elif cmd=='Abrufen' and self.saved[i] and not self.visible:
            self.sizes[i],self.speeds[i]=self.saved[i]
            self.next_size=now+8
            self.next_cut=max(self.next_cut,now+1)
        elif cmd in ('Regie an','Regie aus'):
            self.auto_cut=cmd=='Regie an'
            self.next_cut=now+12
        elif cmd in ('Größe an','Größe aus'):
            self.auto_size=cmd=='Größe an'
            self.next_size=now+8
        elif cmd in ('Steht','Nach links','Nach rechts'):
            self.move=cmd
        elif cmd=='Live' and self.mode=='Tracking':
            self.live=True
            if self.person:self.stable=now+.8
            self.next_cut=now+12
        elif cmd=='Vorschau':
            self.live=False
        elif cmd in ('Im Programm','Außer Bild') or cmd in ['Schnitt '+scene for scene in SCENES]:
            self.program={'Im Programm':CAMERAS[i],'Außer Bild':'Reserve'}.get(cmd,cmd[8:])
            self.next_cut=now+12
            self.stable=None
        elif cmd in ('Eintritt','Verlassen'):
            if self.person==(cmd=='Eintritt'):return
            self.person=cmd=='Eintritt'
            if self.mode=='Tracking':
                self.stable=now+.8 if self.person else None
                self.lost=None if self.person else now
                self.next_cut=now+12
                self.next_size=now+8
                if self.person:self.homes=[False,False]
        else:raise ValueError()
        self.change({'Pause':'Tracking pausiert','Stopp':'Simulation angehalten',
                     'Speichern':'Testpreset gespeichert','Abrufen':'Testpreset abgerufen',
                     'Live':'Live-Automatik im Test aktiviert','Vorschau':'Nur Vorschau aktiv',
                     'Verlassen':'Person aus dem Bild','Eintritt':'Person erkannt'}.get(cmd,cmd))
        self.tick(now)
    def state(self,now):
        return dict(rev=self.rev,mode=self.mode,profile=self.profile,live=self.live,
                    visible=self.visible,person=self.person,home=self.home,preview=self.preview,
                    program=self.program,cam=CAMERAS[self.cam],speed=SPEEDS[self.speeds[self.cam]],
                    saved=bool(self.saved[self.cam]),autoCut=self.auto_cut,autoSize=self.auto_size,move=self.move,
                    cameras=[dict(name=name,profile=PROFILES[self.sizes[i]],home=self.homes[i],
                                   speed=SPEEDS[self.speeds[i]]) for i,name in enumerate(CAMERAS)],
                    left=round(max(0,3-now+self.lost),1) if self.lost is not None else 0,msg=self.msg)
DESK=Desk()

def companion(body,token,now):
    if not secrets.compare_digest(token.encode(),DECK_KEY.encode()):return 403,{}
    with LOCK:
        DESK.tick(now)
        cmd=body.get('cmd')
        if cmd not in PROFILES+SPEEDS+CAMERAS+['Tracking','Stopp','Vorschau','Status','Pause']:
            return 400,{}
        if cmd!='Status':DESK.execute(cmd,now)
        return 200,DESK.state(now)

def api(path, body, token, now):
    with LOCK:
        if path == '/pair':
            while FAILURES and now-FAILURES[0]>60:
                FAILURES.popleft()
            if len(FAILURES)>=10:
                return 429, {}
            if not secrets.compare_digest(str(body.get('code','')).encode(), CODE.encode()):
                FAILURES.append(now)
                return 403, {}
            key = secrets.token_urlsafe(32)
            SESSIONS[key] = now+8*3600
            return 200, {'key':key}
        if SESSIONS.get(token,0) <= now:
            return 401, {}
        DESK.tick(now)
        if path == '/command':
            cmd = body.get('cmd')
            if cmd != 'Stopp' and body.get('rev') != DESK.rev:
                return 409, DESK.state(now)
            DESK.execute(cmd,now)
        elif path != '/state':
            return 404, {}
        return 200, DESK.state(now)

class Handler(BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def reply(self,status,data,mime='application/json'):
        if not isinstance(data,bytes):
            data=json.dumps(data).encode()
        self.send_response(status)
        self.send_header('Content-Type',mime)
        self.send_header('Cache-Control','no-store')
        self.send_header('Content-Length',str(len(data)))
        self.send_header('X-Content-Type-Options','nosniff')
        self.send_header('Content-Security-Policy',"default-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'")
        self.end_headers()
        self.wfile.write(data)
    def do_GET(self):
        if self.path=='/qr.svg' and self.headers.get('Host')==self.server.authority:
            try: return self.reply(200,qr_image(self.server.origin),'image/svg+xml')
            except ImportError: return self.reply(404,{})
        files={'/':('index.html','text/html; charset=utf-8'),'/ui.js':('ui.js','text/javascript; charset=utf-8'),
               '/manifest.webmanifest':('manifest.webmanifest','application/manifest+json')}
        if self.headers.get('Host')!=self.server.authority or self.path not in files:
            return self.reply(404,{})
        name,mime=files[self.path]
        self.reply(200,(ROOT/name).read_bytes(),mime)
    def do_POST(self):
        deck = self.path=='/companion' and 'Origin' not in self.headers
        if (self.headers.get('Host')!=self.server.authority or (not deck and self.headers.get('Origin')!=self.server.origin)
            or self.headers.get_content_type()!='application/json'):
            return self.reply(403,{})
        try:
            n=int(self.headers.get('Content-Length',0))
            if not 0<n<=1024: raise ValueError()
            data=json.loads(self.rfile.read(n))
            if not isinstance(data,dict): raise ValueError()
            if deck:
                return self.reply(*companion(data,self.headers.get('X-Deck-Key',''),time.monotonic()))
            self.reply(*api(self.path,data,self.headers.get('X-Session',''),time.monotonic()))
        except (ValueError,TypeError):
            self.reply(400,{})
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ip',default='127.0.0.1',help='Lokale IPv4-Adresse des Rechners')
    parser.add_argument('--cert')
    parser.add_argument('--key')
    args=parser.parse_args()
    ip=ipaddress.IPv4Address(args.ip)
    if not any(ip in ipaddress.ip_network(n) for n in ('127.0.0.1/32','10.0.0.0/8','192.168.0.0/16','172.16.0.0/12')):
        parser.error('Bitte eine private IPv4-Adresse angeben.')
    if bool(args.cert)!=bool(args.key):
        parser.error('Zertifikat und Schlüssel gemeinsam angeben.')
    server=ThreadingHTTPServer((str(ip),8787),Handler)
    if args.cert:
        context=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(args.cert,args.key)
        server.socket=context.wrap_socket(server.socket,server_side=True)
    elif not ip.is_loopback:
        print('HTTP ohne Verschlüsselung. Nur für diese Simulation im eigenen Testnetz.')
    server.authority=f'{ip}:8787'
    server.origin=('https://' if args.cert else 'http://')+server.authority
    print('SRG-Remote   /   SIMULATION\nAdresse:',server.origin,'\nTestcode:',CODE,'\nBeenden mit Ctrl+C',flush=True)
    print('Companion X-Deck-Key:', DECK_KEY,flush=True)
    server.timeout=.1
    try:
        while True:
            server.handle_request()
            with LOCK: DESK.tick(time.monotonic())
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
if __name__=='__main__': main()
