# 장면용 큰 초상: 고른 초상 원본(1024px)의 단색 바탕을 지우고 128칸으로 줄여 어두운 테두리를 둘러 love/assets/busts/<이름>.png에 둔다.
# 작은 초상(64px, gen_all.py portrait)과 같은 원본이라 장면 속 인물이 원정 화면의 초상과 같은 사람이다.
# 바탕: 위쪽 가장자리(와 옆 가장자리 위 60%)에서 시작해, 바로 옆 칸과 색 차이가 STEP 이하이고 바탕색과 FAR 이하인 칸으로만 번진 영역.
#   바탕은 색이 천천히 바뀌고 인물은 진한 외곽선으로 둘러싸여 있어 외곽선에서 멈춘다. 바탕색 거리만 보면 바탕과 비슷한 어두운 옷·후드가 같이 지워진다.
#   아래 가장자리는 어깨·옷이 걸쳐 있어 시작점으로 쓰지 않는다.
# 쓰는 법: python3 busts.py 생성폴더 picks.json love/assets [이름,이름]
import json, os, sys
from collections import deque
import numpy as np
from PIL import Image
from gen_all import square_crop
from sprites import quant, outline

STEP, FAR, RES = 12, 70, 256  # 256칸으로 줄여서 번진다 (원본 1024px의 잔 얼룩에 막히지 않게)


def cut(img):
    src = img.convert('RGB')
    a = np.asarray(src.resize((RES, RES), Image.BOX)).astype(float)
    h, w, _ = a.shape
    seeds = [(0, x) for x in range(w)] + [(y, x) for y in range(int(h * 0.6)) for x in (0, w - 1)]
    bg = np.median(np.array([a[y, x] for y, x in seeds]), axis=0)
    farok = np.sqrt(((a - bg) ** 2).sum(-1)) <= FAR
    mask = np.zeros((h, w), bool)
    q = deque()
    for y, x in seeds:
        if np.sqrt(((a[y, x] - bg) ** 2).sum()) <= FAR / 2:
            mask[y, x] = True
            q.append((y, x))
    while q:
        y, x = q.popleft()
        for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
            if 0 <= ny < h and 0 <= nx < w and not mask[ny, nx] and farok[ny, nx] and np.sqrt(((a[ny, nx] - a[y, x]) ** 2).sum()) <= STEP:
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


def bust(raw, size=128, colors=64, cell=128):
    # cell칸으로 줄인 뒤 size로 맞춘다. 장면은 256칸으로 그리므로 128칸이면 한 칸이 화면 2칸이다.
    # 64칸으로 줄이면 원본마다 다른 도트 굵기는 맞지만 얼굴(눈·입)이 뭉개진다. 지금 초상은 모두 같은 지시문(portrait_b)이라 128칸으로 둔다
    small = cut(square_crop(Image.open(raw))).resize((cell, cell), Image.BOX)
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
        bust(raw).save(os.path.join(dest, 'busts', name + '.png'))
        print('bust', name, seed)
