# 자홍 배경 생성 그림 → 투명 배경 세미도트: 배경 지우기·크기 맞추기·색 줄이기·테두리·2프레임. gen_all.py·install.py가 쓴다.
import numpy as np
from PIL import Image, ImageDraw

OUTLINE = (20, 12, 28)


def key_out(img, mode=None):
    """가장자리에서 배경색(자홍)을 따라 채워 투명하게.
    mode='ui' 면 갇힌 자홍·어두운 자홍 번짐도, 'unit' 이면 거기에 발밑 그림자까지 지운다.
    아이콘은 기본(밝은 자홍만): 분홍 하트·주사위처럼 그림 자체가 분홍인 것이 있다"""
    rgb = img.convert('RGB')
    w, h = rgb.size
    mark = (0, 255, 0)
    work = rgb.copy()
    for xy in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (w // 2, 0), (0, h // 2), (w - 1, h // 2)]:
        if work.getpixel(xy) != mark:
            ImageDraw.floodfill(work, xy, mark, thresh=90)
    a = np.array(work)
    bg = (a[..., 0] == 0) & (a[..., 1] == 255) & (a[..., 2] == 0)
    # 발밑에 그린 어두운 자홍 그림자·가장자리 번짐도 지운다 (빨강·파랑이 비슷하고 초록이 훨씬 낮은 색)
    c = np.array(rgb).astype(int)
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    if mode != 'flood':  # flood: 가장자리에서 채운 바탕만 지운다 (보라 보석처럼 밝은 자홍이 그림 안에 있는 것)
        bg |= (g < 0.45 * r) & (g < 0.45 * b) & (np.abs(r - b) < 70) & (r > 140) & (b > 140)  # 밝은 자홍만 (짙은 보라는 남긴다)
    if mode in ('ui', 'unit'):
        # 갇힌 자홍: 색상 285~335°·채도 0.35·명도 0.45 이상 (짙은 보라 갑옷·로브는 명도·색상으로 남는다)
        hsv = np.array(rgb.convert('HSV')).astype(int)
        hue, sat, val = hsv[..., 0] * 360 / 255, hsv[..., 1] / 255, hsv[..., 2] / 255
        bg |= (hue > 285) & (hue < 335) & (sat > 0.35) & (val > 0.45)
        # 발밑 그림자: 몸의 아래 15%에서는 채도 0.2 이상 자홍 계열을 모두 지운다
        rows = np.where((~bg).any(axis=1))[0]
        if mode == 'unit' and len(rows):
            pink = (hue > 280) & (hue < 335) & (sat > 0.2)
            pink[:rows[-1] - int((rows[-1] - rows[0]) * 0.15)] = False
            bg |= pink
    rgba = np.dstack([np.array(rgb), np.where(bg, 0, 255).astype(np.uint8)])
    return Image.fromarray(rgba, 'RGBA')


def fit(img, size, margin=1):
    """알파 범위로 자르고 발이 칸 바닥에 닿게, 가로 가운데로 size칸에 넣는다 (투명도 고려한 BOX 축소)"""
    bbox = img.getchannel('A').getbbox()
    img = img.crop(bbox)
    inner = size - margin * 2
    k = inner / max(img.width, img.height)
    w, h = max(1, round(img.width * k)), max(1, round(img.height * k))
    a = np.array(img).astype(float) / 255
    pre = a.copy(); pre[..., :3] *= pre[..., 3:4]  # 미리 곱한 알파로 줄여 가장자리 자홍 번짐을 막는다
    small = np.array(Image.fromarray((pre * 255).astype(np.uint8), 'RGBA').resize((w, h), Image.BOX)).astype(float) / 255
    al = small[..., 3:4]
    rgb = np.where(al > 0, small[..., :3] / np.maximum(al, 1e-6), 0)
    out = np.zeros((size, size, 4))
    x0, y0 = (size - w) // 2, size - margin - h
    out[y0:y0 + h, x0:x0 + w, :3] = rgb
    out[y0:y0 + h, x0:x0 + w, 3] = (al[..., 0] > 0.5).astype(float)
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), 'RGBA')


def body_span(img, head=0.18, run=5):
    """무기를 뺀 몸의 위·아래 줄과 가로 중심: 행마다 불투명 폭을 세어, 몸 폭(행 폭 90백분위)의 head 비율 이상이
    run줄 이어지는 가장 위 줄 = 머리 꼭대기 (창 자루·칼날 끝처럼 가는 줄은 건너뛴다), 맨 아래 줄 = 발.
    가로 중심 = 몸 아래쪽 30~90% 줄의 무게중심 중앙값 (비스듬한 무기에 덜 끌린다)"""
    a = np.array(img)[..., 3] > 0
    w = a.sum(axis=1)
    rows = np.where(w > 0)[0]
    bw = np.percentile(w[rows], 90)
    ok = w >= head * bw
    top = next((int(r) for r in rows if ok[r:r + run].all()), int(rows[0]))
    bot = int(rows[-1])
    xs = np.arange(a.shape[1])
    lo, hi = top + int((bot - top) * 0.3), top + int((bot - top) * 0.9)
    cs = [(a[r] * xs).sum() / a[r].sum() for r in range(lo, hi + 1) if a[r].any()]
    return top, bot, float(np.median(cs)) if cs else a.shape[1] / 2


def fit_body(img, body_h, min_size=48, margin=1):
    """몸 키(무기 제외)를 body_h px로 맞춘 정사각 칸: 발은 칸 바닥, 몸 가로 중심은 칸 가운데.
    무기가 나오는 만큼 칸을 키운다(최소 min_size). 압축 비례(72px 칸: 사람 60·작은 종족 56, README 몸 키 규칙)를 그림에 담는다"""
    bbox = img.getchannel('A').getbbox()
    img = img.crop(bbox)
    top, bot, cx = body_span(img)
    k = body_h / (bot - top + 1)
    w, h = max(1, round(img.width * k)), max(1, round(img.height * k))
    cxs = cx * k
    side = max(cxs, w - cxs)
    size = int(max(min_size, 2 * side + margin * 2 + 1, h + margin))
    size += size % 2
    a = np.array(img).astype(float) / 255
    pre = a.copy(); pre[..., :3] *= pre[..., 3:4]
    small = np.array(Image.fromarray((pre * 255).astype(np.uint8), 'RGBA').resize((w, h), Image.BOX)).astype(float) / 255
    al = small[..., 3:4]
    rgb = np.where(al > 0, small[..., :3] / np.maximum(al, 1e-6), 0)
    out = np.zeros((size, size, 4))
    x0, y0 = int(round(size / 2 - cxs)), size - margin - h
    out[y0:y0 + h, x0:x0 + w, :3] = rgb
    out[y0:y0 + h, x0:x0 + w, 3] = (al[..., 0] > 0.5).astype(float)
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), 'RGBA')


def quant(img, colors=16, palette=None):
    rgb = img.convert('RGB')
    q = rgb.quantize(colors=colors, method=Image.Quantize.FASTOCTREE, kmeans=4, dither=Image.Dither.NONE) if palette is None \
        else rgb.quantize(palette=palette, dither=Image.Dither.NONE)
    out = q.convert('RGBA')
    out.putalpha(img.getchannel('A'))
    return out


def outline(img):
    """투명한 칸 중 몸에 맞닿은 칸을 어두운 테두리로"""
    a = np.array(img)
    solid = a[..., 3] > 0
    n = np.zeros_like(solid)
    n[1:] |= solid[:-1]; n[:-1] |= solid[1:]; n[:, 1:] |= solid[:, :-1]; n[:, :-1] |= solid[:, 1:]
    edge = n & ~solid
    a[edge] = (*OUTLINE, 255)
    return Image.fromarray(a)


def bob(img, feet=2):
    """두 번째 프레임: 발(아래 feet줄)은 두고 몸통을 1px 내린다"""
    a = np.array(img)
    b = a.copy()
    h = a.shape[0]
    top = a[:h - feet - 1]
    b[1:h - feet] = top
    b[0] = 0
    return Image.fromarray(b)
