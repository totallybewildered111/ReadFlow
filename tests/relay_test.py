import json
import threading
import unittest
from pathlib import Path
import sys
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from urllib.request import Request,urlopen
from urllib.error import HTTPError
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'preview'))
from start import serve

class Fake(BaseHTTPRequestHandler):
    calls=0
    def do_GET(self):
        if self.path != '/v1/models' or self.headers.get('Authorization') != 'Bearer test':
            return self.send_error(401)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b'{"data":[{"id":"test"}]}')

    def do_POST(self):
        if self.path!='/v1/chat/completions' or self.headers.get('Authorization')!='Bearer test':
            return self.send_error(401)
        Fake.calls+=1
        payload=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        data=json.loads(payload['messages'][-1]['content'])
        answer={'summary':'本地模拟测试 · 全书提要'}
        if 'pages' in data:
            answer['items']=[dict(id=p['id'],level=['精读','略读','可跳读'][n%3],
              before='模拟前因',after='模拟后续',note='本地测试导读',quote=p['text'][:6])
              for n,p in enumerate(data['pages'])]
        response=json.dumps(dict(choices=[dict(message=dict(content=json.dumps(answer,ensure_ascii=False)))])).encode()
        self.send_response(200)
        self.end_headers()
        self.wfile.write(response)

def setup():
    fake=ThreadingHTTPServer(('127.0.0.1',0),Fake)
    base='http://127.0.0.1:'+str(fake.server_port)+'/v1'
    server=serve(0,base,'test')
    for srv in [server,fake]:
        threading.Thread(target=srv.serve_forever,daemon=True).start()
    return server,fake,'http://127.0.0.1:'+str(server.server_port)

class TestRelay(unittest.TestCase):
    def test_forward(self):
        server,fake,url=setup()
        for srv in (server,fake):
            self.addCleanup(srv.server_close)
            self.addCleanup(srv.shutdown)
        with urlopen(url+'/v1/models',timeout=3) as result:
            self.assertEqual(json.load(result)['data'][0]['id'],'test')
        with self.assertRaises(HTTPError) as e:
            urlopen(Request(url+'/v1/models',headers={'Origin':'https://example.org'}),timeout=3)
        self.assertEqual(e.exception.code,403)
        def request(origin,model):
            body=dict(model=model,messages=[{},dict(content='{}')])
            return urlopen(Request(url+'/v1/chat/completions',data=json.dumps(body).encode(),
             headers={'Content-Type':'application/json','Origin':origin}),timeout=3)
        with self.assertRaises(HTTPError) as e:request('https://example.org','test')
        self.assertEqual(e.exception.code,403)
        with self.assertRaises(HTTPError) as e:request(url,' ')
        self.assertEqual(e.exception.code,400)
        with request(url,'test') as result:
            self.assertTrue(json.load(result)['choices'])

if __name__=='__main__':
    unittest.main()
