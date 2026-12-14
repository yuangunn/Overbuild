# 구역 전투 배경: Z-Image Turbo로 그린 뒤 1152×642(960×540 화면 1:1, 흔들림·줌 여유 포함)로 줄이고 64색으로 정리한다.
# python3 backgrounds.py bg_jobs.json 출력폴더
import json, sys, os
from PIL import Image
import zimage

PROMPT = ('detailed HD pixel art game background, top-down three-quarter view of {desc}. '
          'The middle area is wide open flat ground, completely empty and quiet. '
          'Decorations only along the top edge and the corners. Semi-pixel art style, rich colors, soft lighting')
# 사람·싸움을 떠올리는 말(군대·전투·캐릭터 없음 등)을 넣으면 오히려 작은 병사를 그려 넣는다

if __name__ == '__main__':
    jobs = json.load(open(sys.argv[1]))
    out = sys.argv[2]
    os.makedirs(out, exist_ok=True)
    for j in jobs:
        for seed in j['seeds']:
            name = f"{j['name']}_{seed}"
            raw = os.path.join(out, name + '_raw.png')
            if '--skip-gen' not in sys.argv:
                open(raw, 'wb').write(zimage.run(PROMPT.format(desc=j['desc']), 1664, 928, seed, 'overbuild_bg_' + name))
            small = Image.open(raw).convert('RGB').resize((1152, 642), Image.BOX)
            q = small.quantize(colors=64, method=Image.Quantize.FASTOCTREE, kmeans=4, dither=Image.Dither.NONE).convert('RGB')
            q.save(os.path.join(out, name + '.png'))
            print(name, flush=True)
