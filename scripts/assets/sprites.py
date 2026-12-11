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
