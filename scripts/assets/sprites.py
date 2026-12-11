# 유닛 스프라이트 시험: Z-Image Turbo로 자홍 배경 캐릭터를 그려 맥에서 투명 배경 도트 스프라이트(32·16px, 2프레임)로 바꾼다.
# python3 sprites.py sprite_jobs.json 출력폴더 [--skip-gen]
import json, sys, os
import numpy as np
from PIL import Image, ImageDraw
import zimage

PROMPT = ('pixel art game character sprite, a single full body character standing, side view facing right, {desc}. '
          'Retro 16-bit RPG unit sprite, chunky pixels, thick dark outline, limited palette, centered in frame, whole body visible, '
          'plain flat solid magenta background (#FF00FF), no shadow, no ground, no text')
OUTLINE = (20, 12, 28)


def key_out(img):
    """가장자리에서 배경색(자홍)을 따라 채워 투명하게. 몸 안의 비슷한 색은 남는다"""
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
    bg |= (g < 0.55 * r) & (g < 0.55 * b) & (np.abs(r - b) < 70) & (r + b > 140)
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


if __name__ == '__main__':
    jobs = json.load(open(sys.argv[1]))
    out = sys.argv[2]
    os.makedirs(out, exist_ok=True)
    gen = '--skip-gen' not in sys.argv
    for j in jobs:
        for seed in j['seeds']:
            name = f"{j['name']}_{seed}"
            raw = os.path.join(out, name + '_raw.png')
            if gen:
                open(raw, 'wb').write(zimage.run(PROMPT.format(desc=j['desc']), 1024, 1024, seed, 'overbuild_spr_' + name))
            keyed = key_out(Image.open(raw))
            keyed.save(os.path.join(out, name + '_keyed.png'))
            for size in (32, 16):
                s = outline(quant(fit(keyed, size, margin=1), 15))
                s.save(os.path.join(out, f'{name}_{size}_0.png'))
                bob(s).save(os.path.join(out, f'{name}_{size}_1.png'))
            print(name, flush=True)
