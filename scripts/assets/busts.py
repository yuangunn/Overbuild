# 장면용 큰 초상: 고른 초상 원본(1024px)의 단색 바탕을 지우고 128칸으로 줄여 어두운 테두리를 둘러 love/assets/busts/<이름>.png에 둔다.
# 작은 초상(64px, gen_all.py portrait)과 같은 원본이라 장면 속 인물이 원정 화면의 초상과 같은 사람이다.
# 바탕: 위쪽 가장자리(와 옆 가장자리 위 60%)에서 시작해, 바로 옆 칸과 색 차이가 STEP 이하이고 바탕색과 FAR 이하인 칸으로만 번진 영역.
#   바탕은 색이 천천히 바뀌고 인물은 진한 외곽선으로 둘러싸여 있어 외곽선에서 멈춘다. 바탕색 거리만 보면 바탕과 비슷한 어두운 옷·후드가 같이 지워진다.
#   아래 가장자리는 어깨·옷이 걸쳐 있어 시작점으로 쓰지 않는다.
# 표정: picks.json "<이름>@<표정>": 시드 → 생성폴더/face/<이름>_<표정>_<시드>.png(faces.py)를 busts/<이름>_<표정>.png로.
#   바탕 범위는 원본에서 잰 것을 그대로 쓰고, 얼굴 타원(faces.json, 번짐 폭만큼 넓혀) 밖은 기본 큰 초상의 칸을 그대로 둔다.
#   그림마다 64색 색표가 달라 옷·머리 색이 조금씩 바뀌므로, 장면에서 표정이 바뀔 때 얼굴 밖이 깜빡이지 않게 한다.
# 쓰는 법: python3 busts.py 생성폴더 picks.json love/assets [이름,이름]
import json, os, sys
from collections import deque
import numpy as np
from PIL import Image, ImageDraw
from gen_all import square_crop
from sprites import quant, outline

FACES = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'faces.json')))
STEP, FAR, RES = 12, 70, 256  # 256칸으로 줄여서 번진다 (원본 1024px의 잔 얼룩에 막히지 않게)


def cut(img, step=STEP, far=FAR):
    src = img.convert('RGB')
    a = np.asarray(src.resize((RES, RES), Image.BOX)).astype(float)
    h, w, _ = a.shape
    seeds = [(0, x) for x in range(w)] + [(y, x) for y in range(int(h * 0.6)) for x in (0, w - 1)]
    bg = np.median(np.array([a[y, x] for y, x in seeds]), axis=0)
    farok = np.sqrt(((a - bg) ** 2).sum(-1)) <= far
    mask = np.zeros((h, w), bool)
    q = deque()
    for y, x in seeds:
        if np.sqrt(((a[y, x] - bg) ** 2).sum()) <= far / 2:
            mask[y, x] = True
            q.append((y, x))
    while q:
        y, x = q.popleft()
        for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
            if 0 <= ny < h and 0 <= nx < w and not mask[ny, nx] and farok[ny, nx] and np.sqrt(((a[ny, nx] - a[y, x]) ** 2).sum()) <= step:
                mask[ny, nx] = True
                q.append((ny, nx))
    out = src.convert('RGBA')
    out.putalpha(Image.fromarray(np.where(mask, 0, 255).astype(np.uint8)).resize(src.size, Image.NEAREST))
    return out


def clean(img):
    """외톨이 칸(이웃 불투명 2개 이하)을 지운다: 원본의 가는 선이 줄이면서 끊겨 남은 조각"""
    a = np.array(img)
    op = a[..., 3] > 0
    pad = np.pad(op, 1)
    nb = sum(np.roll(np.roll(pad, dy, 0), dx, 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if (dy, dx) != (0, 0))[1:-1, 1:-1]
    a[..., 3] = np.where(op & (nb <= 2), 0, a[..., 3])
    return Image.fromarray(a)


def bust(raw, size=128, colors=64, cell=128, face=None, step=STEP, far=FAR):
    # cell칸으로 줄인 뒤 size로 맞춘다. 장면은 256칸으로 그리므로 128칸이면 한 칸이 화면 2칸이다.
    # 64칸으로 줄이면 원본마다 다른 도트 굵기는 맞지만 얼굴(눈·입)이 뭉개진다. 지금 초상은 모두 같은 지시문(portrait_b)이라 128칸으로 둔다
    img = cut(square_crop(Image.open(raw)), step, far)
    if face:
        f = square_crop(Image.open(face)).convert('RGBA')
        f.putalpha(img.getchannel('A'))
        img = f
    small = img.resize((cell, cell), Image.BOX)
    a = np.array(small)
    a[..., 3] = np.where(a[..., 3] > 127, 255, 0)  # 반투명 가장자리는 둘 중 하나로 (도트)
    return outline(clean(quant(Image.fromarray(a), colors))).resize((size, size), Image.NEAREST)


def with_face(raw, face, area, base=None, **cut):
    """표정 큰 초상: 얼굴 타원(번짐 폭만큼 넓혀) 안만 face 그림에서, 밖은 기본 큰 초상(base) 칸 그대로. cut = bust의 step·far"""
    img = base or bust(raw, **cut)
    m = Image.new('L', img.size, 0)
    k = img.width / 1024
    for cx, cy, rx, ry in (area if isinstance(area[0], list) else [area]):
        ImageDraw.Draw(m).ellipse(((cx - rx) * k - 3, (cy - ry) * k - 3, (cx + rx) * k + 3, (cy + ry) * k + 3), fill=255)
    return Image.composite(bust(raw, face=face, **cut), img, m)


if __name__ == '__main__':
    root, picks, dest = sys.argv[1], json.load(open(sys.argv[2])), sys.argv[3]
    only = set(sys.argv[4].split(',')) if len(sys.argv) > 4 else None
    os.makedirs(os.path.join(dest, 'busts'), exist_ok=True)
    for key, seed in picks.items():
        name, _, ex = key.partition('@')
        if not (name.startswith('cmd_') or name == 'bardo') or (only and name not in only):
            continue
        raw = os.path.join(root, 'portrait', 'raw', f'{name}_{picks[name]}.png')
        face = ex and os.path.join(root, 'face', f'{name}_{ex}_{seed}.png')
        if not os.path.exists(raw) or (face and not os.path.exists(face)):
            print('원본 없음', face or raw)
            continue
        img = with_face(raw, face, FACES[name]['face']) if face else bust(raw)
        img.save(os.path.join(dest, 'busts', name + (ex and '_' + ex) + '.png'))
        print('bust', key, seed)
