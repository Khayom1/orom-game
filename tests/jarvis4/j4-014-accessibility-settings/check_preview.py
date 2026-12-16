"""Private browser replay; no download, external origin, game or user profile."""
import argparse
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import threading
from urllib.request import build_opener, ProxyHandler

ROOT = Path(__file__).resolve().parents[3]
APP = ROOT / 'tools/jarvis4/j4-014-accessibility-settings'
MIME = {'index.html': 'text/html', 'style.css': 'text/css',
        'app.mjs': 'text/javascript', 'settings.mjs': 'text/javascript'}


class Preview(BaseHTTPRequestHandler):
    def do_GET(self):
        name = 'index.html' if self.path == '/' else self.path.removeprefix('/')
        if name not in MIME:
            self.send_error(404)
            return
        data = (APP / name).read_bytes()
        self.send_response(200)
        self.send_header('Content-Type', MIME[name] + '; charset=utf-8')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass


@contextmanager
def serve():
    with ThreadingHTTPServer(('127.0.0.1', 0), Preview) as server:
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            yield 'http://127.0.0.1:' + str(server.server_port) + '/'
        finally:
            server.shutdown()
            worker.join()


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def check_bytes(url):
    client = build_opener(ProxyHandler({}))
    for name, kind in MIME.items():
        with client.open(url + ('' if name == 'index.html' else name), timeout=3) as r:
            require(r.status == 200 and r.headers.get_content_type() == kind, name + ' MIME mismatch')
            require(r.read() == (APP / name).read_bytes(), name + ' byte mismatch')
    print('PASS: loopback entry and 3 same-origin assets, exact bytes and MIME')


def browser_checks(url, executable):
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        raise SystemExit('NOT RUN: optional Python Playwright not installed')
    with sync_playwright() as p:
        browser_path = Path(executable or p.chromium.executable_path)
        if not browser_path.is_file():
            print('NOT RUN: no installed Chromium binary. No download attempted.')
            return False
        browser = p.chromium.launch(executable_path=str(browser_path), headless=True)
        try:
            page = browser.new_page()
            errors = []
            page.on('pageerror', lambda e: errors.append(str(e)))
            page.route('**/*', lambda r: r.continue_() if r.request.url.startswith(url) else r.abort())
            page.goto(url, wait_until='load')
            page.get_by_text('13.62:1', exact=True).wait_for(timeout=4000)
            for w, h in ((320, 640), (360, 800), (800, 360), (1080, 2340), (1600, 900)):
                page.set_viewport_size({'width': w, 'height': h})
                for scale in (100, 125, 150, 200):
                    page.select_option('#scale', str(scale))
                    for width in (0, 320, 360, 800, 1080):
                        page.select_option('#width', str(width))
                        values = page.evaluate("""() => {
                            const q = id => document.getElementById(id);
                            const preview = q('preview'), parent = q('viewport');
                            const children = [...document.querySelectorAll('button, select, #preview, #sample-title, #caption')];
                            return {
                                parent: parent.clientWidth,
                                actual: preview.getBoundingClientRect().width,
                                scale: parseFloat(getComputedStyle(preview).fontSize) / parseFloat(getComputedStyle(document.documentElement).fontSize),
                                over: children.filter(el => el.scrollWidth > el.clientWidth + 1).map(el=>el.id),
                                pageFits: document.documentElement.scrollWidth <= innerWidth+1
                            };
                        }""")
                        expected = min(width or values['parent'], values['parent'])
                        context = f'{w}x{h}, {scale}%, cap {width}: {values}'
                        require(abs(values['actual'] - expected) <= 1, 'width: '+context)
                        require(abs(values['scale'] - scale/100) < .001, 'scale: '+context)
                        require(values['pageFits'] and not values['over'], 'overflow: '+context)
            page.select_option('#palette', 'strong')
            require(page.locator('#textRatio').inner_text() == '21.00:1', 'strong palette contrast')
            page.uncheck('#captions')
            page.check('#largeTargets')
            page.check('#spacious')
            page.locator('#apply').press('Enter')
            page.locator('#defaults').press('Space')
            require(page.locator('#caption').is_visible(), 'defaults failed')
            page.locator('#undo').press('Enter')
            require(not page.locator('#caption').is_visible(), 'undo failed')
            require(page.locator('#tryAction').bounding_box()['height'] >= 64, 'large target failed')
            page.locator('#tryAction').press('Space')
            require('Тугма кор кард' in page.locator('#actionStatus').inner_text(), 'action failed')
            page.reload(wait_until='load')
            require(page.locator('#scale').input_value() == '100', 'state must be disposable')
            require(not errors, str(errors))
            print('PASS: Chromium', browser.version, '100 layout combinations; controls and reload')
        finally:
            browser.close()
        return True


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--http-only', action='store_true')
    parser.add_argument('--chromium', help='Path to a working local Chromium binary')
    args = parser.parse_args()
    with serve() as origin:
        check_bytes(origin)
        if not args.http_only:
            if not browser_checks(origin, args.chromium):
                raise SystemExit(2)
