import unittest, remote as r, json
from io import BytesIO
from types import SimpleNamespace
class Tests(unittest.TestCase):
    def setUp(self):
        r.DESK=r.Desk()
        r.SESSIONS.clear()
        r.FAILURES.clear()
        self.d=r.DESK
    def test_return(self):
        d=self.d
        d.execute('Tracking',0)
        d.tick(.81)
        self.assertEqual(d.preview,'Kamera A')
        self.assertFalse(d.visible)
        d.execute('Verlassen',1)
        d.tick(3.99)
        self.assertFalse(d.home)
        d.tick(4)
        self.assertTrue(d.home)
    def test_pause(self):
        d=self.d
        d.execute('Tracking',0)
        d.execute('Verlassen',1)
        d.execute('Pause',2)
        d.tick(9)
        self.assertFalse(d.home)
        self.assertFalse(d.live)
    def test_recover(self):
        d=self.d
        d.execute('Tracking',0)
        d.execute('Nah',.5)
        d.execute('Verlassen',1)
        d.execute('Eintritt',3)
        d.tick(5)
        self.assertFalse(d.home)
        self.assertEqual(d.profile,3)
    def test_interlock(self):
        d=self.d
        d.execute('Tracking',0)
        d.execute('Im Programm',.2)
        d.execute('Verlassen',1)
        d.tick(4)
        self.assertFalse(d.home)
        self.assertEqual(d.mode,'Tracking')
        d.execute('Außer Bild',5)
        self.assertTrue(d.home)
    def test_live(self):
        d=self.d
        d.execute('Tracking',0)
        d.execute('Live',1)
        d.tick(2)
        self.assertTrue(d.visible)
        d.execute('Außer Bild',3)
        d.tick(7)
        self.assertFalse(d.visible)
        self.assertTrue(d.live)
        d.execute('Im Programm',8)
        d.execute('Verlassen',9)
        d.tick(12)
        self.assertFalse(d.visible)
        self.assertTrue(d.home)
    def test_sessions(self):
        self.assertEqual(r.api('/pair',{'code':'x'},'',0)[0],403)
        self.assertEqual(r.api('/command',{},'',0)[0],401)
        a,b=[r.api('/pair',{'code':r.CODE},'',0)[1]['key'] for _ in range(2)]
        r.api('/command',{'cmd':'Nah','rev':0},a,1)
        self.assertEqual(r.api('/state',{},b,2)[1]['profile'],3)
        self.assertEqual(r.api('/command',{'cmd':'Tracking','rev':0},b,3)[0],409)
        self.assertEqual(r.api('/command',{'cmd':'Stopp','rev':0},b,4)[1]['mode'],'Stopp')
        self.assertEqual(r.api('/state',{},a,30000)[0],401)
    def test_http(self):
        fake=SimpleNamespace(authority='localhost:8787',origin='http://localhost:8787')
        class InMemory:
            def __init__(self,body):self.body=body;self.out=BytesIO()
            def makefile(self,*a):return BytesIO(self.body)
            def sendall(self,b):self.out.write(b)
        def run(method,path,body={},token='',origin=fake.origin):
            data=json.dumps(body).encode()
            s=InMemory((f'{method} {path} HTTP/1.0\r\nHost: {fake.authority}\r\nOrigin: {origin}\r\nX-Session: {token}\r\nContent-Type: application/json\r\nContent-Length: {len(data)}\r\n\r\n').encode()+data)
            r.Handler(s,('127.0.0.1',1234),fake)
            return s.out.getvalue().split(b'\r\n\r\n',1)
        for path in ['/','/ui.js','/manifest.webmanifest']:
            self.assertIn(b'200 OK',run('GET',path)[0])
        self.assertIn(b'403',run('POST','/pair',{'code':r.CODE},origin='https://invalid.example')[0])
        key=json.loads(run('POST','/pair',{'code':r.CODE})[1])['key']
        self.assertEqual(json.loads(run('POST','/command',{'cmd':'Tracking','rev':0},key)[1])['mode'],'Tracking')
    def test_preset(self):
        d=self.d
        for cmd in ['Sport','Nah','Speichern','Normal','Totale','Abrufen']:
            d.execute(cmd,0)
        self.assertEqual(d.profile,3)
        self.assertEqual(d.speeds[0],2)
        d.execute('Kamera B',1)
        self.assertIsNone(d.saved[1])
        d.execute('Kamera A',2)
        d.execute('Schnitt Kamera A',3)
        with self.assertRaises(ValueError):d.execute('Abrufen',4)
    def test_auto(self):
        d=self.d
        for cmd in ['Tracking','Regie an','Größe an']:d.execute(cmd,0)
        d.tick(1)
        d.tick(8)
        d.tick(12)
        self.assertEqual(d.preview,'Kamera B')
        self.assertEqual(d.program,'Reserve')
        d.execute('Live',13)
        d.tick(14)
        self.assertEqual(d.program,'Kamera A')
        d.execute('Schnitt Kamera B',15)
        d.tick(25)
        self.assertEqual(d.program,'Kamera B')
        d.tick(27)
        self.assertEqual(d.program,'Kamera A')
    def test_double_return(self):
        d=self.d
        for cmd in ['Tracking','Schnitt Kamera B','Verlassen']:d.execute(cmd,0)
        d.tick(3)
        self.assertEqual(d.homes,[True,False])
        d.execute('Schnitt Reserve',4)
        self.assertEqual(d.homes,[True,True])
    def test_deck(self):
        self.assertEqual(r.companion({'cmd':'Sport'},'x',0)[0],403)
        self.assertEqual(r.companion({'cmd':'Live'},r.DECK_KEY,0)[0],400)
        self.assertEqual(r.companion({'cmd':'Sport'},r.DECK_KEY,0)[1]['speed'],'Sport')
        self.assertEqual(r.companion({'cmd':'Status'},r.DECK_KEY,1)[1]['speed'],'Sport')
    def test_qr(self):
        try:svg=r.qr_image('https://192.168.100.100:8787')
        except ImportError:self.skipTest('ReportLab fehlt')
        self.assertIn(b'<svg',svg)
        self.assertIn(b'<path',svg)
        self.assertNotEqual(svg,r.qr_image('http://10.1.1.1:8787'))
if __name__=='__main__':unittest.main()
