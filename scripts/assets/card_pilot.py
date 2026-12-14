"""상점 카드 일러스트 시안: A(새로 그리기 txt2img) vs B(원본 상반신 img2img), 유닛 4종 × 시드 2.
결과: out/<unit>_<A|B>_<seed>.png (원본 1152×960), sheet.png (카드 60×50·설명창 120×100으로 줄인 비교표)
쓰는 법: python3 card_pilot.py   (ComfyUI 터널 127.0.0.1:8188)
"""
import io, json, os, sys, uuid, urllib.request
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import zimage  # noqa: E402
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))  # 저장소 뿌리

HERE = os.path.expanduser('~/broken-build-media/card-pilot')  # 후보 그림·대조표는 저장소 밖
OUT = os.path.join(HERE, 'out'); os.makedirs(OUT, exist_ok=True)
RAW = os.path.expanduser('~/broken-build-media/assets-gen/unit/raw')
ASSETS = json.load(open(os.path.join(REPO, 'scripts/assets/assets.json')))
PICKS = json.load(open(os.path.join(REPO, 'scripts/assets/picks.json')))
DESC = {a['name']: a['desc'] for a in ASSETS if a['kind'] == 'unit'}
W, H = 1152, 960
UNITS = {'swordsman': 'a misty mountain pass with pine trees', 'frostwitch': 'a frozen glacier cave with ice crystals',
         'golem': 'ancient ruins with glowing rune stones', 'monkeyking': 'a mountain peak above swirling clouds'}
SEEDS = [11, 12]
CARD = ('detailed HD pixel art character card illustration, upper body of {desc}, dynamic three-quarter view facing right, '
        'weapon ready, background of {bg} with depth. Semi-pixel art style, rich colors, cinematic rim light, '
        'no text, no frame, no border')
CARD2 = ('detailed HD pixel art character card illustration, waist-up close-up of {desc}, the character fills most of the frame, '
         'head near the top, three-quarter view facing right, confident heroic expression, background of {bg} softly blurred behind. '
         'Semi-pixel art style, rich colors, cinematic rim light, no extra weapons, no text, no frame, no border')
VARIANTS = {'A': ('t2i', CARD, None), 'B': ('i2i', CARD, 0.6), 'C': ('t2i', CARD2, None), 'D': ('i2i', CARD2, 0.8)}


def bust(name):
    """원본에서 머리 기준 상반신을 잘라 W×H 캔버스(배경색 칠함)에 놓는다."""
    im = Image.open(os.path.join(RAW, f'{name}_{PICKS[name]}.png')).convert('RGB')
    px = im.load(); w, h = im.size
    a = Image.new('L', (w, h))
    ap = a.load()
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            ap[x, y] = 0 if (r > 170 and b > 150 and g < 140) else 255
    x0, y0, x1, y1 = a.getbbox()
    top = [x for y in range(y0, y0 + max(1, (y1 - y0) // 7)) for x in range(x0, x1) if ap[x, y]]
    cx = sum(top) / len(top) if top else (x0 + x1) / 2
    ch = int((y1 - y0) * 0.6); cw = int(ch * W / H)
    box = (int(cx - cw / 2), y0 - ch // 12, int(cx + cw / 2), y0 - ch // 12 + ch)
    rgba = im.convert('RGBA'); rgba.putalpha(a)
    crop = rgba.crop(box).resize((W, H), Image.LANCZOS)
    canvas = Image.new('RGB', (W, H))
    d = ImageDraw.Draw(canvas)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=(int(40 + 30 * t), int(36 + 20 * t), int(70 + 30 * t)))
    canvas.paste(crop, (0, 0), crop)
    return canvas


def upload(img):
    buf = io.BytesIO(); img.save(buf, 'PNG')
    b = uuid.uuid4().hex; fn = f'cardpilot_{uuid.uuid4().hex[:8]}.png'
    body = (f'--{b}\r\nContent-Disposition: form-data; name="image"; filename="{fn}"\r\nContent-Type: image/png\r\n\r\n').encode() \
        + buf.getvalue() + f'\r\n--{b}--\r\n'.encode()
    req = urllib.request.Request(zimage.API + '/upload/image', body, {'Content-Type': f'multipart/form-data; boundary={b}'})
    return json.load(urllib.request.urlopen(req))['name']


def img2img(prompt, src_name, seed, denoise, prefix):
    g = zimage.graph(prompt, W, H, seed, prefix)
    g['11'] = {'class_type': 'LoadImage', 'inputs': {'image': src_name}}
    g['12'] = {'class_type': 'VAEEncode', 'inputs': {'pixels': ['11', 0], 'vae': ['3', 0]}}
    g['8']['inputs']['latent_image'] = ['12', 0]
    g['8']['inputs']['denoise'] = denoise
    pid = zimage.post('/prompt', {'prompt': g, 'client_id': str(uuid.uuid4())})['prompt_id']
    return zimage.wait(pid)


def semi(img, w, h, colors):
    return img.resize((w, h), Image.BOX).quantize(colors, method=Image.Quantize.MEDIANCUT).convert('RGB')


def main():
    rows = []
    for u, bg in UNITS.items():
        src = upload(bust(u))
        row = []
        for m in MODES:
            kind, tpl, dn = VARIANTS[m]
            prompt = tpl.format(desc=DESC[u], bg=bg)
            for s in SEEDS:
                p = os.path.join(OUT, f'{u}_{m}_{s}.png')
                if not os.path.exists(p):
                    data = zimage.run(prompt, W, H, s, 'cardpilot') if kind == 't2i' else img2img(prompt, src, s, dn, 'cardpilot')
                    open(p, 'wb').write(data)
                    print(u, m, s, flush=True)
                row.append((m, s, Image.open(p).convert('RGB')))
        rows.append((u, row))
    # 비교표: 칸마다 [설명창 120×100 (×2)] 위 + [카드 60×50 (×2)] 아래
    Z = 2; cw = 120 * Z + 12; chh = 100 * Z + 50 * Z + 30
    sheet = Image.new('RGB', (cw * 4 + 10, chh * len(rows) + 10), (16, 10, 24))
    d = ImageDraw.Draw(sheet)
    for r, (u, row) in enumerate(rows):
        for c, (m, s, img) in enumerate(row):
            x, y = 6 + c * cw, 6 + r * chh
            sheet.paste(semi(img, 120, 100, 48).resize((120 * Z, 100 * Z), Image.NEAREST), (x, y + 14))
            sheet.paste(semi(img, 60, 50, 32).resize((60 * Z, 50 * Z), Image.NEAREST), (x, y + 18 + 100 * Z))
            d.text((x, y), f'{u} {m} seed{s}', fill=(255, 255, 255))
    sheet.save(os.path.join(HERE, SHEET))
    print('sheet', sheet.size)


MODES = sys.argv[1] if len(sys.argv) > 1 else 'AB'
SHEET = sys.argv[2] if len(sys.argv) > 2 else 'sheet.png'
if __name__ == '__main__':
    main()
