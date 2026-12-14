"""상점 카드 일러스트 본 생성: 아군 23종 × C(새로 그리기, 시드 11~14) + D(원본 다듬기 80%, 시드 11~12).
결과: out/<unit>_<C|D>_<seed>.png, pick/<unit>.png (유닛마다 후보 대조표: 48px 도트 + 설명창 120×100 + 카드 60×50)
쓰는 법: python3 card_batch.py [유닛,유닛]
"""
import os, sys
from PIL import Image, ImageDraw
import card_pilot as cp
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))  # 저장소 뿌리

BG = {
    'drunkard': 'a rustic wine tavern with clay jars and paper lanterns', 'knifethrower': 'a bamboo forest at night under the moon',
    'fanscholar': 'a misty lake pavilion with willow trees', 'poisoner': 'a dark herbal medicine shop with hanging dried herbs and jars',
    'swordsaint': 'a mountain peak above the clouds at dawn', 'spearman': 'a fortified wooden army camp with war banners',
    'crossbowman': 'a stone city wall rampart with war flags', 'cavalry': 'a wide grassy battlefield plain with dust clouds',
    'strategist': 'a war tent with a map table and candles at night', 'dualswords': 'a burning battlefield with red banners at sunset',
    'shieldbearer': 'a fortress gate with burning torches', 'apprentice': 'a burning wizard tower library',
    'ranger': 'a sunlit elven forest', 'cutthroat': 'rainy city rooftops at night', 'wolf': 'a moonlit dark forest',
    'skeleton_w': 'a foggy graveyard', 'golem': 'ancient ruins with glowing rune stones',
    'frostwitch': 'a frozen glacier cave with ice crystals', 'sniper': 'a windy cliff over a canyon at dusk',
    'bladedancer': 'a red-lit desert arena', 'monk': 'a mountain temple courtyard with stone lanterns',
    'swordsman': 'a misty mountain pass with pine trees', 'archer': 'a castle wall at sunset',
    'bear': 'a snowy northern forest', 'necromancer': 'a crypt with green ghost flames',
    'stormcaller': 'a stormy sky with lightning over the sea', 'taoist': 'a misty bamboo forest with paper talismans',
    'jiangshimaster': 'a moonlit eastern graveyard with paper lanterns', 'phoenix': 'a sky of flames and embers at dawn',
    'monkeyking': 'a mountain peak above swirling clouds', 'general': 'an ancient eastern battlefield with war banners',
    'dragonknight': 'a volcanic mountain lair', 'shadowlord': 'a dark throne hall with purple flames',
}
PLAN = [('C', s) for s in (11, 12, 13, 14)] + [('D', s) for s in (11, 12)]
UNITS_DIR = os.path.join(REPO, 'love/assets/units')
PICK = os.path.join(cp.HERE, 'pick'); os.makedirs(PICK, exist_ok=True)


def gen(u):
    src = None
    for m, s in PLAN:
        p = os.path.join(cp.OUT, f'{u}_{m}_{s}.png')
        if os.path.exists(p):
            continue
        kind, tpl, dn = cp.VARIANTS[m]
        prompt = tpl.format(desc=cp.DESC[u], bg=BG[u])
        if kind == 't2i':
            data = cp.zimage.run(prompt, cp.W, cp.H, s, 'cardbatch')
        else:
            src = src or cp.upload(cp.bust(u))
            data = cp.img2img(prompt, src, s, dn, 'cardbatch')
        open(p, 'wb').write(data)
    print(u, 'done', flush=True)


def sheet(u):
    Z = 2; cw = 120 * Z + 10
    o = Image.new('RGB', (60 + cw * len(PLAN), 100 * Z + 50 * Z + 34), (16, 10, 24)); d = ImageDraw.Draw(o)
    sp = Image.open(os.path.join(UNITS_DIR, u + '_0.png')).convert('RGBA')
    o.paste(sp.resize((sp.width, sp.height)), (6, 20), sp); d.text((4, 4), u, fill=(255, 255, 255))
    for i, (m, s) in enumerate(PLAN):
        img = Image.open(os.path.join(cp.OUT, f'{u}_{m}_{s}.png')).convert('RGB')
        x = 60 + i * cw
        o.paste(cp.semi(img, 120, 100, 48).resize((120 * Z, 100 * Z), Image.NEAREST), (x, 16))
        o.paste(cp.semi(img, 60, 50, 32).resize((60 * Z, 50 * Z), Image.NEAREST), (x, 20 + 100 * Z))
        d.text((x, 2), f'{m}{s}', fill=(255, 255, 255))
    o.save(os.path.join(PICK, u + '.png'))


if __name__ == '__main__':
    units = sys.argv[1].split(',') if len(sys.argv) > 1 else list(BG)
    for u in units:
        gen(u); sheet(u)
