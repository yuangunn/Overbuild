"""상점 카드 일러스트 넣기: 고른 원본(1152×960)을 카드 그림과 설명창 배너로 줄인다.
python3 cards.py card_picks.json 원본폴더 love/assets/cards
- card_picks.json: { 유닛id: "C11" | "D12" ... } (원본 파일 = <유닛>_<고른것 앞글자>_<시드>.png)
- <id>.png        86×80, 40색: 상점 카드(100×128) 안쪽 윗부분. 가로 가운데, 위쪽(머리)부터 자른다.
- <id>@wide.png  192×96, 48색: 설명창(폭 212, 안쪽 192) 맨 위 배너. 2:1로 머리·상체를 자른다.
"""
import json, os, sys
from PIL import Image
from sprites import quant

CARD, WIDE = (86, 80), (192, 96)


def crop(img, aspect, top):
    w, h = img.size
    if w / h > aspect:
        cw, ch = int(h * aspect), h
    else:
        cw, ch = w, int(w / aspect)
    x0 = (w - cw) // 2
    y0 = min(int(h * top), h - ch)
    return img.crop((x0, y0, x0 + cw, y0 + ch))


def make(src, out_dir, uid):
    img = Image.open(src).convert('RGBA')
    c = crop(img, CARD[0] / CARD[1], 0.0).resize(CARD, Image.BOX)
    quant(c, 40).save(os.path.join(out_dir, uid + '.png'))
    w = crop(img, WIDE[0] / WIDE[1], 0.04).resize(WIDE, Image.BOX)
    quant(w, 48).save(os.path.join(out_dir, uid + '@wide.png'))


if __name__ == '__main__':
    picks, src_dir, out_dir = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]
    os.makedirs(out_dir, exist_ok=True)
    for uid, pick in sorted(picks.items()):
        make(os.path.join(src_dir, f'{uid}_{pick[0]}_{pick[1:]}.png'), out_dir, uid)
        print(uid, pick)
