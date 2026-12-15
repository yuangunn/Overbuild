"""Wan 영상 프레임 → 게임 프레임: 자홍 지우기, 첫 프레임의 크기·위치를 모든 프레임에 그대로 써서(무기가 칸 밖으로 나가도 몸 크기가 같게)
48px 몸 기준으로 줄이고 넓은 칸(W×H, 발은 가운데 아래)에 놓는다. 색은 첫 프레임 팔레트를 모든 프레임에 써서 깜빡이지 않게.
python3 wan_frames.py 프레임폴더 출력.png [몸 크기 48 | h몸키] [칸 W 80] [칸 H 60]
- h40처럼 주면 압축 비례: 첫 프레임에서 무기를 뺀 몸 키를 재서 그 키로 줄인다(게임 유닛 그림과 같은 비율, sprites.body_span).
  칸은 사람(40) 80×60을 기준으로 몸 키에 비례해 키운다(최소 80×60)."""
import os, sys, glob
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sprites import key_out, outline, body_span

src, out = sys.argv[1], sys.argv[2]
arg = sys.argv[3] if len(sys.argv) > 3 else '48'
bodyh = int(arg[1:]) if arg.startswith('h') else None
body = 48 if bodyh else int(arg)
H = int(sys.argv[5]) if len(sys.argv) > 5 else (max(60, round(60 * bodyh / 40)) if bodyh else 60)
# 폭은 높이에서 4:3으로 구한다: wan_pick.py·sprites.lua가 같은 식으로 칸을 나눈다.
# 몸 키로 따로 구하면(round(80*h/40)) 홀수 몸 키에서 1px 어긋나 k번째 프레임이 k px 밀려 잘린다
W = int(sys.argv[4]) if len(sys.argv) > 4 else round(H * 4 / 3)
files = sorted(glob.glob(src + '/*.png'))


def despill(img):
    """자홍과 섞여 남은 분홍(색상 290~345°)을 지운다. 영상의 움직임 번짐이 활·칼 같은 가는 선에 자홍을 섞는다.
    그림 자체가 분홍·자홍인 유닛은 NODESPILL=1로 끈다"""
    a = np.array(img)
    hsv = np.array(img.convert('RGB').convert('HSV')).astype(int)
    hue, sat, val = hsv[..., 0] * 360 / 255, hsv[..., 1] / 255, hsv[..., 2] / 255
    a[(hue > 290) & (hue < 345) & (sat > 0.25) & (val > 0.3), 3] = 0
    return Image.fromarray(a)


import os
keyed = [key_out(Image.open(f), 'unit') for f in files]
if not os.environ.get('NODESPILL'):
    keyed = [despill(k) for k in keyed]
x0, y0, x1, y1 = keyed[0].getchannel('A').getbbox()
if bodyh:
    top, bot, cx = body_span(keyed[0])
    k, feet = bodyh / (bot - top + 1), bot
else:
    k = (body - 2) / max(x1 - x0, y1 - y0)
    cx, feet = (x0 + x1) / 2, y1


def place(img):
    # 첫 프레임 기준 변환: 몸 가운데·발 → 칸 가운데·바닥 1px 위
    a = np.array(img).astype(float) / 255
    pre = a.copy(); pre[..., :3] *= pre[..., 3:4]
    sw, sh = round(img.width * k), round(img.height * k)
    small = np.array(Image.fromarray((pre * 255).astype(np.uint8), 'RGBA').resize((sw, sh), Image.BOX)).astype(float) / 255
    al = small[..., 3:4]
    rgb = np.where(al > 0, small[..., :3] / np.maximum(al, 1e-6), 0)
    canvas = np.zeros((H, W, 4))
    ox, oy = round(W / 2 - cx * k), round(H - 1 - feet * k)
    xs, ys = max(0, -ox), max(0, -oy)
    xe, ye = min(sw, W - ox), min(sh, H - oy)
    canvas[oy + ys:oy + ye, ox + xs:ox + xe, :3] = rgb[ys:ye, xs:xe]
    canvas[oy + ys:oy + ye, ox + xs:ox + xe, 3] = (al[ys:ye, xs:xe, 0] > 0.5)
    return Image.fromarray((np.clip(canvas, 0, 1) * 255).astype(np.uint8), 'RGBA')


frames = [place(i) for i in keyed]
pal = frames[0].convert('RGB').quantize(colors=24, method=Image.Quantize.FASTOCTREE, kmeans=4, dither=Image.Dither.NONE)
res = []
for f in frames:
    q = f.convert('RGB').quantize(palette=pal, dither=Image.Dither.NONE).convert('RGBA')
    q.putalpha(f.getchannel('A'))
    res.append(outline(q))
sheet = Image.new('RGBA', (W * len(res), H))
for i, f in enumerate(res): sheet.paste(f, (i * W, 0))
sheet.save(out)
print(out, len(res), 'frames', f'{W}x{H}')
