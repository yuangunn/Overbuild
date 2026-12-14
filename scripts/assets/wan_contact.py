"""처리한 시트(4:3 칸)의 모든 프레임을 번호와 함께 2배로 펼친 대조표. python3 wan_contact.py 시트.png 출력.png"""
import os, sys
from PIL import Image, ImageDraw, ImageFont
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))  # 저장소 뿌리
s = Image.open(sys.argv[1])
H = s.height; W = H * 4 // 3  # 칸은 4:3 (몸 키에 비례)
Z, C = (2 if H <= 60 else 1), 10
n = s.width // W
f = ImageFont.truetype(os.path.join(REPO, 'love/fonts/Galmuri11-Bold.ttf'), 14)
o = Image.new('RGB', (C * W * Z, ((n + C - 1) // C) * (H * Z + 16)), (52, 60, 72))
d = ImageDraw.Draw(o)
for i in range(n):
    x, y = (i % C) * W * Z, (i // C) * (H * Z + 16)
    fr = s.crop((i * W, 0, i * W + W, H)).resize((W * Z, H * Z), Image.NEAREST)
    o.paste(fr, (x, y + 16), fr)
    d.text((x + 4, y), str(i), font=f, fill=(255, 230, 120))
o.save(sys.argv[2])
