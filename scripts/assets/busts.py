# 장면용 큰 초상: 고른 초상 원본(1024px)의 단색 바탕을 지우고 64칸으로 줄여 어두운 테두리를 두른 뒤 128px(두 배)로 love/assets/busts/<이름>.png에 둔다.
# 작은 초상(64px, gen_all.py portrait)과 같은 원본이라 장면 속 인물이 원정 화면의 초상과 같은 사람이다.
# 바탕: 가장자리 색의 중앙값에서 거리 TH 안인 칸을 가장자리부터 채워 지운다 (초상은 '단색 어두운 보라 바탕'으로 그렸다)
# 쓰는 법: python3 busts.py 생성폴더 picks.json love/assets [이름,이름]
import json, os, sys
from collections import deque
import numpy as np
from PIL import Image
from gen_all import square_crop
from sprites import quant, outline

TH = 38
TH_OF = {}  # 머리색이 바탕과 비슷하면 이름별로 낮춘다 (예: 'cmd_seer': 24)


def cut(img, th=None):
    th = th or TH
    a = np.asarray(img.convert('RGB')).astype(int)
    h, w, _ = a.shape
    bg = np.median(np.concatenate([a[0], a[-1], a[:, 0], a[:, -1]]), axis=0)
    near = np.sqrt(((a - bg) ** 2).sum(-1)) <= th
    mask = np.zeros((h, w), bool)
    q = deque([(y, x) for x in range(w) for y in (0, h - 1)] + [(y, x) for y in range(h) for x in (0, w - 1)])
    while q:
        y, x = q.popleft()
        if mask[y, x] or not near[y, x]:
            continue
        mask[y, x] = True
        if y > 0: q.append((y - 1, x))
        if y < h - 1: q.append((y + 1, x))
        if x > 0: q.append((y, x - 1))
        if x < w - 1: q.append((y, x + 1))
    rgba = np.dstack([a.astype(np.uint8), np.where(mask, 0, 255).astype(np.uint8)])
    return Image.fromarray(rgba)


def clean(img):
    """외톨이 칸(이웃 불투명 2개 이하)을 지운다: 원본의 가는 선이 줄이면서 끊겨 남은 조각"""
    a = np.array(img)
    op = a[..., 3] > 0
    pad = np.pad(op, 1)
    nb = sum(np.roll(np.roll(pad, dy, 0), dx, 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if (dy, dx) != (0, 0))[1:-1, 1:-1]
    a[..., 3] = np.where(op & (nb <= 2), 0, a[..., 3])
    return Image.fromarray(a)


def bust(raw, size=128, colors=40, th=None, cell=64):
    # cell칸으로 줄인 뒤 size로 키운다: 원본마다 도트 굵기가 달라(새로 그린 그림은 잘고 예전 그림은 굵다) 같은 칸 크기로 맞춘다
    small = cut(square_crop(Image.open(raw)), th).resize((cell, cell), Image.BOX)
    a = np.array(small)
    a[..., 3] = np.where(a[..., 3] > 127, 255, 0)  # 반투명 가장자리는 둘 중 하나로 (도트)
    return outline(clean(quant(Image.fromarray(a), colors))).resize((size, size), Image.NEAREST)


if __name__ == '__main__':
    root, picks, dest = sys.argv[1], json.load(open(sys.argv[2])), sys.argv[3]
    only = set(sys.argv[4].split(',')) if len(sys.argv) > 4 else None
    os.makedirs(os.path.join(dest, 'busts'), exist_ok=True)
    for name, seed in picks.items():
        if not (name.startswith('cmd_') or name == 'bardo') or (only and name not in only):
            continue
        raw = os.path.join(root, 'portrait', 'raw', f'{name}_{seed}.png')
        if not os.path.exists(raw):
            print('원본 없음', raw)
            continue
        bust(raw, th=TH_OF.get(name)).save(os.path.join(dest, 'busts', name + '.png'))
        print('bust', name, seed)
