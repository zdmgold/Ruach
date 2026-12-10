"""Renders the app icon in 3D and writes every size.

Layers: background (the moulded scene) and foreground (horse and SUV on
transparent), from tile.html, each rendered once at 1024 with three.js in headless Chromium,
then composited and resized with Pillow.  Needs: npm install in tools/models,
Python playwright, Pillow.

  python3 tools/icon/build.py            # writes Android, iOS and store icons
"""
import http.server, json, os, socketserver, threading
from PIL import Image, ImageDraw
from playwright.sync_api import sync_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
APP = os.path.join(ROOT, 'app')
EXT = 1.6  # how far the adaptive layers pull back from the full-bleed scene
LAUNCH = ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist']


class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def translate_path(self, p):
        p = p.split('?')[0]
        if p.startswith('/assets/'): return os.path.join(APP, 'assets', p[8:])
        if p.startswith('/models/'): return os.path.join(ROOT, 'tools', 'models', p[8:])
        return os.path.join(HERE, p.lstrip('/'))


def render(layer, ext=1.0):
    socketserver.TCPServer.allow_reuse_address = True
    s = socketserver.TCPServer(('127.0.0.1', 0), H)
    threading.Thread(target=s.serve_forever, daemon=True).start()
    out = os.path.join(HERE, f'_{layer}{ext}.png')
    with sync_playwright() as p:
        b = p.chromium.launch(args=LAUNCH)
        pg = b.new_page(viewport={'width': 1024, 'height': 1024})
        pg.goto(f'http://127.0.0.1:{s.server_address[1]}/tile.html?mode=flat&layer={layer}&ext={ext}')
        pg.wait_for_function('window.done===true', timeout=90000)
        pg.locator('canvas').screenshot(path=out, omit_background=True)
        b.close()
    s.shutdown()
    return Image.open(out).convert('RGBA')


def save(im, path, size, flat=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    r = im.resize((size, size), Image.LANCZOS)
    (r.convert('RGB') if flat else r).save(path, optimize=True)


def main():
    bg, fg = render('bg'), render('fg')
    full = bg.copy(); full.alpha_composite(fg)
    # adaptive layers: the same scene pulled back, so the subjects sit inside the launcher's safe circle
    abg, afg = render('bg', EXT), render('fg', EXT)
    # Android adaptive layers (108 dp), plus a themed single-colour layer
    mono = Image.new('RGBA', afg.size, (255, 255, 255, 0)); mono.putalpha(afg.getchannel('A'))
    res = os.path.join(APP, 'android', 'app', 'src', 'main', 'res')
    for d, px in (('mdpi', 108), ('hdpi', 162), ('xhdpi', 216), ('xxhdpi', 324), ('xxxhdpi', 432)):
        save(abg, f'{res}/mipmap-{d}/ic_launcher_background.png', px, flat=True)
        save(afg, f'{res}/mipmap-{d}/ic_launcher_foreground.png', px)
        save(mono, f'{res}/mipmap-{d}/ic_launcher_monochrome.png', px)
    os.makedirs(f'{res}/mipmap-anydpi-v26', exist_ok=True)
    open(f'{res}/mipmap-anydpi-v26/ic_launcher.xml', 'w').write(
        '<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n</adaptive-icon>\n')
    # Legacy square-with-rounded-corners icons (Android 7 and older): the artwork is
    # drawn larger, since the adaptive foreground keeps to the centre 60 per cent.
    legacy = full.copy()
    mask = Image.new('L', (1024, 1024), 0); ImageDraw.Draw(mask).rounded_rectangle((0, 0, 1023, 1023), 190, fill=255)
    legacy.putalpha(mask)
    for d, px in (('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)):
        save(legacy, f'{res}/mipmap-{d}/ic_launcher.png', px)
    # iOS: square, no transparency; iOS rounds it
    ios = os.path.join(APP, 'ios', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')
    flat = full.convert('RGB')
    for item in json.load(open(f'{ios}/Contents.json'))['images']:
        w = float(item['size'].split('x')[0]) * int(item['scale'].rstrip('x'))
        save(flat, f'{ios}/{item["filename"]}', round(w), flat=True)
    # Stores
    for px in (1024, 512):
        save(flat, os.path.join(ROOT, 'store_submission', 'assets', f'icon_{px}.png'), px, flat=True)
    full.convert('RGB').save(os.path.join(HERE, 'icon_preview.png'))
    for t in ('bg', 'fg'):
        for e in (1.0, EXT): os.path.exists(os.path.join(HERE, f'_{t}{e}.png')) and os.remove(os.path.join(HERE, f'_{t}{e}.png'))


if __name__ == '__main__':
    main()
