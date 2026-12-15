"""골라 둔 프레임 번호로 공격 시트(16장, 가로 한 줄)를 만들어 love/assets/atk/<id>.png에 넣고 meta.lua의 hit를 적는다.
python3 wan_pick.py 유닛id 시트.png 0,4,8,... [hit 위치(0부터), 기본 8]"""
import sys, os, re
from PIL import Image
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))  # 저장소 뿌리
uid, src, idx = sys.argv[1], sys.argv[2], [int(x) for x in sys.argv[3].split(',')]
hit = int(sys.argv[4]) if len(sys.argv) > 4 else 8
s = Image.open(src).convert('RGBA')
H = s.height
W = round(H * 4 / 3)  # 칸은 4:3 (wan_frames.py: 몸 키 비례, 사람 80×60)
assert s.width % W == 0, f'{src}: 시트 폭 {s.width}이 칸 폭 {W}으로 나뉘지 않는다 (wan_frames.py 칸 폭과 다르면 프레임이 밀려 잘린다)'


def clean(f, small=0.08, gap=2):
    """몸과 떨어진 작은 점(Wan이 그린 적·파편 조각)을 지운다: 가장 큰 덩어리의 픽셀에서 gap px 넘게 떨어진, 본체의 small 비율 미만 덩어리."""
    a = f.getchannel('A').load(); w, h = f.size
    seen, comps = set(), []
    for y in range(h):
        for x in range(w):
            if a[x, y] and (x, y) not in seen:
                st, c = [(x, y)], []
                seen.add((x, y))
                while st:
                    px, py = st.pop(); c.append((px, py))
                    for dx in (-1, 0, 1):
                        for dy in (-1, 0, 1):
                            q = (px + dx, py + dy)
                            if 0 <= q[0] < w and 0 <= q[1] < h and q not in seen and a[q]:
                                seen.add(q); st.append(q)
                comps.append(c)
    if not comps:
        return f
    main = max(comps, key=len)
    near = {(x + dx, y + dy) for x, y in main for dx in range(-gap, gap + 1) for dy in range(-gap, gap + 1)}
    px = f.load()
    for c in comps:
        if len(c) < max(40, small * len(main)) and not any(p in near for p in c):
            for x, y in c:
                px[x, y] = (0, 0, 0, 0)
    return f


o = Image.new('RGBA', (W * len(idx), H))
for k, i in enumerate(idx): o.paste(clean(s.crop((i * W, 0, i * W + W, H))), (k * W, 0))
D = os.path.join(REPO, 'love/assets/atk')
o.save(f'{D}/{uid}.png')
mp = f'{D}/meta.lua'
m = {k: v for k, v in re.findall(r'(\w+) = (\{[^}]*\})', open(mp).read())} if os.path.exists(mp) else {}
m[uid] = f'{{ hit = {hit}, w = {W}, h = {H} }}'
open(mp, 'w').write('return { ' + ', '.join(f'{k} = {v}' for k, v in sorted(m.items())) + ' }\n')
print(uid, len(idx), 'frames, hit', hit)
