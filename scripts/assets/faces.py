# 장면용 표정: 고른 초상 원본에서 얼굴 둘레(타원)만 Z-Image Turbo로 다시 그려(마스크 img2img) 표정을 바꾸고,
# 결과에서도 그 타원만 원본에 다시 붙인다 — 머리 모양·옷·바탕은 원본 그대로라 같은 사람으로 남는다.
# 쓰는 법: python3 faces.py 생성폴더 picks.json faces.json [이름,이름…] [시드 수]
#   faces.json = { "이름": { "face": [가운데 x, 가운데 y, 가로 반지름, 세로 반지름](원본 1024 칸, 얼굴이 여럿이면 그 목록), "desc": 묘사, "expr": { "표정": 지시문 } } }
#   결과: 생성폴더/face/<이름>_<표정>_<시드>.png (1024, 바탕 그대로). 고른 것은 picks.json "<이름>@<표정>": 시드
import io, json, os, sys, uuid, urllib.request
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import zimage
from gen_all import PROMPT, square_crop

DENOISE = float(os.environ.get('FACE_DENOISE', 0.85))


def mask(size, face, feather=24):
    m = Image.new('L', size, 0)
    for cx, cy, rx, ry in (face if isinstance(face[0], list) else [face]):
        ImageDraw.Draw(m).ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=255)
    return m.filter(ImageFilter.GaussianBlur(feather))


def upload(img):
    buf = io.BytesIO(); img.save(buf, 'PNG')
    b = uuid.uuid4().hex
    body = (f'--{b}\r\nContent-Disposition: form-data; name="image"; filename="face_{b[:8]}.png"\r\nContent-Type: image/png\r\n\r\n').encode() \
        + buf.getvalue() + f'\r\n--{b}--\r\n'.encode()
    req = urllib.request.Request(zimage.API + '/upload/image', body, {'Content-Type': f'multipart/form-data; boundary={b}'})
    return json.load(urllib.request.urlopen(req))['name']


def redraw(src, face, prompt, seed):
    m = mask(src.size, face, 8)
    rgba = src.convert('RGBA')
    rgba.putalpha(Image.eval(m, lambda v: 255 - v))  # LoadImage의 MASK = 1 - 알파 → 얼굴 타원만 다시 그린다
    name = upload(rgba)
    g = zimage.graph(prompt, src.width, src.height, seed, 'face')
    g['11'] = {'class_type': 'LoadImage', 'inputs': {'image': name}}
    g['12'] = {'class_type': 'VAEEncode', 'inputs': {'pixels': ['11', 0], 'vae': ['3', 0]}}
    g['13'] = {'class_type': 'SetLatentNoiseMask', 'inputs': {'samples': ['12', 0], 'mask': ['11', 1]}}
    g['8']['inputs']['latent_image'] = ['13', 0]
    g['8']['inputs']['denoise'] = DENOISE
    out = Image.open(io.BytesIO(zimage.wait(zimage.post('/prompt', {'prompt': g, 'client_id': str(uuid.uuid4())})['prompt_id']))).convert('RGB')
    return Image.composite(match(out, src, face), src.convert('RGB'), mask(src.size, face))  # 타원 밖은 원본 칸 그대로


def match(out, src, face):
    """다시 그린 얼굴의 색 평균·퍼짐을 원본 얼굴(같은 타원)에 맞춘다: 표정만 바꾸고 피부색이 타지 않게"""
    m = np.asarray(mask(src.size, face, 0)) > 128
    a, b = np.asarray(out).astype(float), np.asarray(src.convert('RGB')).astype(float)
    for c in range(3):
        ma, sa, mb, sb = a[..., c][m].mean(), a[..., c][m].std() + 1e-6, b[..., c][m].mean(), b[..., c][m].std()
        a[..., c] = (a[..., c] - ma) / sa * sb + mb
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


if __name__ == '__main__':
    root, picks, spec = sys.argv[1], json.load(open(sys.argv[2])), json.load(open(sys.argv[3]))
    only = sys.argv[4].split(',') if len(sys.argv) > 4 else None
    n = int(sys.argv[5]) if len(sys.argv) > 5 else 2
    os.makedirs(os.path.join(root, 'face'), exist_ok=True)
    for name, f in spec.items():
        if only and name not in only:
            continue
        src = square_crop(Image.open(os.path.join(root, 'portrait', 'raw', f'{name}_{picks[name]}.png'))).convert('RGB')
        for ex, words in f['expr'].items():
            for k in range(n):
                seed = 7000 + k
                p = PROMPT['portrait_b'].format(desc=f['desc'] + ', ' + words)
                redraw(src, f['face'], p, seed).save(os.path.join(root, 'face', f'{name}_{ex}_{seed}.png'))
                print(name, ex, seed)
