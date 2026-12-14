"""상점 카드 일러스트 본 생성: 아군 23종 × C(새로 그리기, 시드 11~14) + D(원본 다듬기 80%, 시드 11~12).
결과: out/<unit>_<C|D>_<seed>.png, pick/<unit>.png (유닛마다 후보 대조표: 48px 도트 + 설명창 120×100 + 카드 60×50)
쓰는 법: python3 card_batch.py [유닛,유닛] [후보: C11,C12,C13 — 없으면 C11~14·D11~12]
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
# 확장 유닛 67 (LÖVE판, docs/EXPANSION.md)
BG.update({
    'elfscout': 'a misty elven forest path at dawn', 'tinker': 'a cluttered dwarven workshop with gears and sparks',
    'squire': 'a sunny castle training yard', 'whelp': 'a volcanic nest with dragon eggs', 'bonearcher': 'a foggy graveyard with crooked tombstones',
    'boar': 'a muddy wild forest clearing', 'acolyte': 'a bright temple hall with stained glass', 'sprout': 'a glowing mushroom grove',
    'dwarfguard': 'a mountain fortress gate carved in stone', 'elfblade': 'a moonlit elven garden with silver trees', 'dragonwarrior': 'a rocky volcanic cliff',
    'bonepriest': 'a crypt altar with green candles', 'wolfshaman': 'a snowy hill under a full moon', 'skyarcher': 'a sky of golden clouds',
    'powderman': 'a dwarven mine tunnel with lanterns', 'druid': 'an ancient overgrown stone circle', 'scalemage': 'a frozen crystal cavern',
    'steamgolem': 'a smoky dwarven forge with pipes', 'elfcaptain': 'a tall elven treetop watchtower', 'paladin': 'a white cathedral courtyard',
    'dragonrider': 'a dark stormy sky over mountains', 'spiderqueen': 'a dark cave full of webs', 'graveknight': 'a ruined haunted castle',
    'artillery': 'a stone battlement with cannons', 'archmage': 'a starry night sky observatory', 'archangel': 'heavenly clouds with rays of light',
    'drake': 'a lava field with smoke', 'lichpriest': 'a dark necropolis with green fog', 'wolfking': 'a snowy northern pine forest at night',
    'nightassassin': 'a moonlit rooftop of an elven city', 'ironguard': 'a dwarven throne hall with stone pillars', 'dragonslayer': 'a mountain pass with a giant dragon skull',
    'judge': 'a golden celestial courthouse with columns', 'bonedragon': 'a graveyard of giant bones under a green sky', 'beastmaster': 'a savanna at sunset',
    'ancientdragon': 'a mountain peak above golden clouds', 'worldqueen': 'a giant glowing world tree', 'mountainking': 'a dwarven treasure hall full of gold',
    'lightavatar': 'a pillar of holy light in the sky', 'deathknight': 'a dark battlefield with blue ghost fire', 'beastking': 'a rocky savanna cliff at dawn',
    'chronomancer': 'a clock tower interior with giant gears', 'legendarcher': 'a moonlit cliff over a silver lake', 'chaosblade': 'a shattered red and purple void',
    'shieldmaiden': 'a viking longship on a cold fjord', 'runepriest': 'a stone circle with glowing runes in the snow', 'berserker': 'a snowy viking battlefield',
    'valkyrie': 'a sky above snowy mountains with northern lights', 'frostgiant': 'a frozen glacier wasteland', 'mummy': 'a dark egyptian tomb corridor',
    'scorpionarcher': 'golden desert dunes at noon', 'jackal': 'a torch-lit egyptian temple', 'sandshaman': 'a desert sandstorm',
    'pharaoh': 'a golden pyramid throne room', 'deckhand': 'a pirate ship deck at sea', 'mermaid': 'a rocky shore with crashing waves at sunset',
    'piratecaptain': 'a pirate ship deck with sails and the sea', 'cannoneer': 'a pirate ship gun deck with smoke', 'krakenlord': 'a dark stormy ocean with a sinking ship',
    'gladiator': 'a sandy roman arena with crowds', 'amazon': 'a sunny greek island coast', 'medusa': 'a dark greek cave with stone statues',
    'minotaur': 'a stone labyrinth', 'thunderpriest': 'a greek temple on a mountain top with lightning', 'dragonking': 'an underwater crystal palace',
    'wulinlord': 'a martial arts hall with red pillars', 'redhare': 'an ancient eastern battlefield with dust and banners',
})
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
    if len(sys.argv) > 2: PLAN[:] = [(x[0], int(x[1:])) for x in sys.argv[2].split(',')]  # 예전 고른 것은 거의 C라 확장은 C만
    for u in units:
        gen(u); sheet(u)
