"""Builds the vehicle models and the picker previews with three.js in headless
Chromium.  Needs: npm install (three 0.160.0), Python playwright.

  python3 build.py models     -> app/assets/models/chariots/*.glb (nine colours each)
  python3 build.py previews   -> app/assets/previews/*.png (one per vehicle)

Models come out of three.js's GLTFExporter, as the first chariots did.
"""
import base64, http.server, json, os, socketserver, sys, threading
from playwright.sync_api import sync_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.abspath(os.path.join(HERE, '..', '..', 'app', 'assets'))
COLOURS = ['00c2b8', '1e7bff', '2ed158', '8e3dff', 'f2f2f7', 'ff3b30', 'ff4fa3', 'ff7a00', 'ffc400']
LAUNCH = ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist']


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def translate_path(self, p):
        p = p.split('?')[0]
        if p.startswith('/assets/'):
            return os.path.join(ASSETS, p[len('/assets/'):])
        return os.path.join(HERE, p.lstrip('/'))


def serve():
    socketserver.TCPServer.allow_reuse_address = True
    s = socketserver.TCPServer(('127.0.0.1', 0), Quiet)
    threading.Thread(target=s.serve_forever, daemon=True).start()
    return s, s.server_address[1]


def models():
    s, port = serve()
    with sync_playwright() as p:
        b = p.chromium.launch(args=LAUNCH); pg = b.new_page()
        pg.goto(f'http://127.0.0.1:{port}/models.html'); pg.wait_for_function('window.ready===true', timeout=60000)
        for kind, file in (('light', 'chariot_light'), ('heavy', 'chariot_heavy'), ('cart', 'cart')):
            for c in COLOURS:
                data = pg.evaluate('([k,c]) => window.exportGlb(k,c)', [kind, c])
                open(os.path.join(ASSETS, 'models', 'chariots', f'{file}_{c}.glb'), 'wb').write(base64.b64decode(data))
        b.close()
    s.shutdown()


def previews():
    s, port = serve()
    os.makedirs(os.path.join(ASSETS, 'previews'), exist_ok=True)
    with sync_playwright() as p:
        b = p.chromium.launch(args=LAUNCH)
        for v in ('lightChariot', 'heavyChariot', 'roadCart', 'hatch', 'roadster', 'utility4x4'):
            pg = b.new_page(viewport={'width': 640, 'height': 400}, device_scale_factor=1)
            pg.goto(f'http://127.0.0.1:{port}/preview.html?v={v}'); pg.wait_for_function('window.done===true', timeout=60000)
            pg.locator('canvas').screenshot(path=os.path.join(ASSETS, 'previews', f'{v}.png'), omit_background=True)
        b.close()
    s.shutdown()


if __name__ == '__main__':
    {'models': models, 'previews': previews}[sys.argv[1]]()
