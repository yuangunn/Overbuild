# 고르기용 비교 표: 종류마다 주문별로 시드 두 장을 나란히 (배경색 위, 확대). 칸 아래 작은 글씨 = 이름_시드
# python3 sheet.py assets.json 생성폴더 종류 출력.png [배율] [한 줄 장수]
import json, sys, os
from PIL import Image, ImageDraw

jobs = [j for j in json.load(open(sys.argv[1])) if j['kind'] == sys.argv[3]]
root, kind, out = sys.argv[2], sys.argv[3], sys.argv[4]
k = int(sys.argv[5]) if len(sys.argv) > 5 else 3
d = os.path.join(root, kind)
items = []
for j in jobs:
    for seed in j['seeds']:
        p = os.path.join(d, f"{j['name']}_{seed}" + ('_0.png' if kind == 'unit' else '.png'))
        if os.path.exists(p):
            items.append((f"{j['name']}_{seed}", Image.open(p).convert('RGBA')))
if not items:
    sys.exit('없음')
cw = max(im.width for _, im in items) * k + 12
ch = max(im.height for _, im in items) * k + 24
cols = int(sys.argv[6]) if len(sys.argv) > 6 else max(1, min(len(items), 2400 // cw))
cols -= cols % 2 if cols > 2 else 0  # 두 장씩 짝이 한 줄에 오게
rows = (len(items) + cols - 1) // cols
sheet = Image.new('RGBA', (cols * cw, rows * ch), (52, 60, 48, 255))
dr = ImageDraw.Draw(sheet)
for i, (name, im) in enumerate(items):
    x, y = (i % cols) * cw, (i // cols) * ch
    big = im.resize((im.width * k, im.height * k), Image.NEAREST)
    sheet.alpha_composite(big, (x + (cw - big.width) // 2, y + ch - 14 - big.height))
    dr.text((x + 4, y + ch - 13), name, fill=(220, 220, 200, 255))
sheet.save(out)
print(out, sheet.size, len(items))
