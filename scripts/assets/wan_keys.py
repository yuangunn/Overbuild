"""처리한 시트(80×60 칸)에서 프레임마다 움직인 양을 재고, 공격 타이밍으로 다시 고른 시트를 만든다.
모으기(가장 크게 젖힌 자세)에서 잠깐 멈추고, 휘두르기는 빠르게 지나가고, 맞힌 자세에서 멈춘 뒤 빠르게 돌아온다.
python3 wan_keys.py 시트.png 출력.png [보기.png] [모으기,휘두르기시작,휘두르기끝,맞힘]  (넷을 주면 자동 판단 대신 그 프레임을 쓴다)
- 움직인 양 = 앞 프레임과 다른 칸 수 (투명도·색 둘 다)
- 휘두르기 = 움직인 양이 가장 큰 구간, 그 앞 정점 = 모으기 끝, 뒤 첫 골짜기 = 맞힌 자세"""
import sys
import numpy as np
from PIL import Image, ImageDraw

W, H = 80, 60
src, out = sys.argv[1], sys.argv[2]
s = Image.open(src)
n = s.width // W
fr = [np.array(s.crop((i * W, 0, i * W + W, H))) for i in range(n)]
diff = [0] + [int((np.abs(fr[i].astype(int) - fr[i - 1].astype(int)).sum(axis=2) > 40).sum()) for i in range(1, n)]
peak = int(np.argmax(diff))                      # 가장 빠르게 움직이는 프레임
a = peak
while a > 1 and diff[a - 1] > diff[peak] * 0.35:  # 휘두르기 시작
    a -= 1
b = peak
while b < n - 1 and diff[b + 1] > diff[peak] * 0.35:  # 휘두르기 끝
    b += 1
wind = max(0, a - 1)                               # 모으기 끝 자세
hit = min(n - 1, b + 1)                            # 맞힌 자세
if len(sys.argv) > 4:                              # 눈으로 고른 프레임
    wind, a, b, hit = (int(x) for x in sys.argv[4].split(','))
# 타이밍: 처음→모으기(3장) · 모으기 멈춤(2) · 휘두르기(모두, 최대 3장) · 맞힘 멈춤(3) · 돌아오기(3장)
seq = list(np.linspace(0, wind, 4).round().astype(int)[1:])
seq += [wind] * 2
swing = list(range(a, b + 1))
if len(swing) > 3:
    swing = [swing[0], swing[len(swing) // 2], swing[-1]]
seq += swing + [hit] * 3
seq += list(np.linspace(hit, n - 1, 4).round().astype(int)[1:])
sheet = Image.new('RGBA', (W * len(seq), H))
for k, i in enumerate(seq):
    sheet.paste(Image.fromarray(fr[i]), (k * W, 0))
sheet.save(out)
print(out, 'frames', len(seq), 'wind', wind, 'swing', a, '-', b, 'hit', hit, 'seq', [int(x) for x in seq])
if len(sys.argv) > 3:
    # 보기: 위 = 움직인 양 막대, 아래 = 고른 프레임 3배
    v = Image.new('RGBA', (max(n * 12, W * 3 * len(seq) // 2), 80 + H * 3 // 2 * 1), (20, 12, 28, 255))
    d = ImageDraw.Draw(v)
    top = max(diff) or 1
    for i, x in enumerate(diff):
        c = (218, 212, 94) if a <= i <= b else (109, 194, 202) if i in (wind, hit) else (133, 149, 161)
        d.rectangle((i * 12, 70 - x * 60 // top, i * 12 + 9, 70), fill=c)
    for k, i in enumerate(seq):
        f = Image.fromarray(fr[i]).resize((W * 3 // 2, H * 3 // 2), Image.NEAREST)
        v.alpha_composite(f, (k * W * 3 // 2, 78))
    v.save(sys.argv[3])
