"""Live Tracking Step 22 (step plan §3.1, MSA §11): the globe's 1024 × 512 land mask, baked once from the design's
Natural Earth coastlines (public domain, via world-atlas 2.0.2) — the same canvas the design draws (`gmKlodeInit`):
red = land (even-odd fill), green = the land blurred 5 px (the coast's glow in the sea).

    python tool/bake_globe_land.py <the design's 657671af-….js> assets/images/sporing/klode_land.png

Needs Pillow.
"""
import json
import re
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H = 1024, 512


def main(src, dst):
    txt = open(src, encoding='utf-8').read()
    geo = json.loads(re.search(r'window\.__AE_GEO=(\{.*\});?\s*$', txt, re.S).group(1))
    lag = geo['lag'][0]
    q = lag['q']
    land = Image.new('L', (W, H), 0)
    for ring in lag['land']:
        x = y = 0
        pts = []
        for i in range(0, len(ring), 2):
            x += ring[i]
            y += ring[i + 1]
            pts.append(((x / q + 180) * W / 360, (90 - y / q) * H / 180))
        if len(pts) < 3:
            continue
        m = Image.new('L', (W, H), 0)
        ImageDraw.Draw(m).polygon(pts, fill=255)
        land = ImageChops.logical_xor(land.convert('1'), m.convert('1')).convert('L')  # even-odd: lakes are holes
    glow = land.filter(ImageFilter.GaussianBlur(5 / 2))  # CSS blur(5px) ≈ σ 2.5
    out = Image.merge('RGB', (land, glow, Image.new('L', (W, H), 0)))
    out.save(dst, optimize=True)
    print(dst, out.size)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
