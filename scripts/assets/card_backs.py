# 카드 뒷면 7장: 전당 칭호마다 하나 (core/hall.lua RANKS의 색·상징). 832×1088(100:128 비율)로 그려 100×128, 48색으로 줄인다.
# python3 card_backs.py 출력폴더 [시드,시드]  → 출력폴더/back_<칭호 순번>_<시드>.png (원본) · back_<순번>_<시드>_s.png (줄인 것)
# 고른 것은 love/assets/ui/back_<순번>.png 로 복사한다
import os, sys, io
from PIL import Image
import zimage

TPL = ('detailed HD pixel art collectible game card back design, perfectly symmetrical ornate pattern filling the whole card, '
       '{motif} as the central emblem, {color} decorative filigree border around the edges, dark navy background with subtle diamond pattern. '
       'Semi-pixel art style, rich colors, flat front view, no text, no letters, no hands, no table')
BACKS = [
    ('a small brass key', 'gold'),
    ('an open book with glowing pages', 'teal'),
    ('a crossed spear and round shield', 'green'),
    ('a quill pen over a rolled scroll', 'bronze orange'),
    ('a winged shield', 'crimson red'),
    ('a single glowing violet eye inside a swirling abyss vortex', 'purple'),
    ('a radiant golden crown above a white marble temple', 'white and gold with prismatic glow'),
]

if __name__ == '__main__':
    out = sys.argv[1]
    seeds = [int(x) for x in sys.argv[2].split(',')] if len(sys.argv) > 2 else [1, 2]
    os.makedirs(out, exist_ok=True)
    for i, (motif, color) in enumerate(BACKS, 1):
        for sd in seeds:
            p = os.path.join(out, f'back_{i}_{sd}.png')
            if not os.path.exists(p):
                open(p, 'wb').write(zimage.run(TPL.format(motif=motif, color=color), 832, 1088, sd, 'cardback'))
            im = Image.open(p).convert('RGB')
            im.resize((100, 128), Image.BOX).quantize(48, method=Image.Quantize.MEDIANCUT).convert('RGB').save(os.path.join(out, f'back_{i}_{sd}_s.png'))
            print('back', i, sd, flush=True)
