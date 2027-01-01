"""Tests the portable page in Chromium. Run tools/package.py first.
pip install playwright && playwright install chromium"""
from pathlib import Path
from playwright.sync_api import sync_playwright
ROOT=Path(__file__).resolve().parent.parent; FIX=ROOT/'tests/fixtures'
WANT={'two-plates-two-colors.3mf':'20 × 30 × 30 mm','binary.stl':'20 × 30 × 10 mm','ascii.stl':'20 × 30 × 10 mm','damaged.3mf':'not a readable 3MF'}
with sync_playwright() as p:
    b=p.chromium.launch(args=['--use-gl=swiftshader','--enable-unsafe-swiftshader']); g=b.new_page(viewport={'width':900,'height':800})
    errors=[]; g.on('pageerror',lambda e:errors.append(str(e)))
    g.goto((ROOT/'dist/3D Print Viewer.html').as_uri())
    for f,want in WANT.items():
        g.set_input_files('#file',str(FIX/f)); g.wait_for_timeout(800); got=g.inner_text('#facts'); assert want in got,(f,got); print('pass',f)
    g.set_viewport_size({'width':380,'height':800}); assert g.evaluate('document.documentElement.scrollWidth')<=380; print('pass phone width')
    assert not errors,errors; b.close(); print('ALL PASS')
