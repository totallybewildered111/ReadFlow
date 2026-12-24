"""Serve the built Flutter app and, optionally, a loopback-only model relay."""
import getpass
import json
import os
import sys
import webbrowser
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import build_opener, Request, HTTPRedirectHandler
from urllib.error import HTTPError

HOST = '127.0.0.1'
LIMIT = 1024 * 1024


def upstream(base):
    target = urlsplit(base.strip())
    if (not target.hostname or target.username is not None or target.query or target.fragment
            or not (target.scheme == 'https' or (target.scheme == 'http' and
                    target.hostname in ('127.0.0.1', 'localhost', '::1')))):
        raise ValueError('Use HTTPS or loopback HTTP without credentials, query or fragment.')
    url = base.strip().rstrip('/')
    return url if url.endswith('/chat/completions') else url + '/chat/completions'


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


class ReaderServer(SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        if self.path != '/v1/models':
            return super().do_GET()
        host = f'{HOST}:{self.server.server_port}'
        if (self.headers.get('Host') != host
                or self.headers.get('Origin', 'http://' + host) != 'http://' + host
                or self.headers.get('Sec-Fetch-Site', 'same-origin') != 'same-origin'):
            return self.send_error(403)
        if not self.server.upstream:
            return self.send_error(404)
        self.forward(self.server.upstream.removesuffix('/chat/completions') + '/models', None)

    def do_POST(self):
        addr = f'{HOST}:{self.server.server_port}'
        if (self.headers.get('Host') != addr or self.headers.get('Origin') != 'http://' + addr
                or self.headers.get_content_type() != 'application/json'):
            return self.send_error(403)
        if self.path != '/v1/chat/completions' or not self.server.upstream:
            return self.send_error(404)
        try:
            size = int(self.headers.get('Content-Length', '-1'))
            if not 0 < size <= LIMIT:
                return self.send_error(413)
            body = json.loads(self.rfile.read(size))
            model = body['model']
            if not isinstance(model, str) or not model.strip() or not isinstance(body['messages'], list):
                return self.send_error(400)
            payload = json.dumps(dict(model=model.strip(), stream=False,
                                      messages=body['messages']), ensure_ascii=False).encode()
        except (TypeError, ValueError, KeyError):
            return self.send_error(400)
        self.forward(self.server.upstream, payload)

    def forward(self, target, payload):
        headers = {'Content-Type': 'application/json'}
        if self.server.api_key:
            headers['Authorization'] = 'Bearer ' + self.server.api_key
        try:
            req = Request(target, data=payload, headers=headers)
            with build_opener(NoRedirect()).open(req, timeout=110) as r:
                response = r.read(LIMIT+1)
            if len(response) > LIMIT:
                return self.send_error(502)
        except HTTPError as exc:
            return self.send_error(exc.code if 400 <= exc.code < 600 else 502)
        except (OSError, ValueError):
            return self.send_error(502)
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(response)))
        self.end_headers()
        self.wfile.write(response)


def serve(port=8765, base='', key=''):
    from restore_fonts import restore
    restore()
    handler = partial(ReaderServer, directory=str(Path(__file__).resolve().parent/'web'))
    server = ThreadingHTTPServer((HOST, port), handler)
    server.upstream = upstream(base) if base else None
    server.api_key = key
    return server


if __name__ == '__main__':
    base, key = '', ''
    if '--ai' in sys.argv:
        base = os.getenv('READFLOW_BASE_URL') or input('API base URL (including /v1): ').strip()
        print('Provider:', upstream(base))
        key = os.getenv('READFLOW_API_KEY') or getpass.getpass('API key (Enter if none): ').strip()
    with serve(base=base, key=key) as server:
        url = 'http://127.0.0.1:8765/'
        print(url, 'Ctrl+C to stop')
        webbrowser.open(url)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
