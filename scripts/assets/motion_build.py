"""공격 동작 시트를 한 번에 다시 만든다: 고른 Wan 영상 프레임 → 몸 키(assets.json h) 비율 시트 → 16장 골라 love/assets/atk/<id>.png + meta.lua.
칸 크기는 몸 키에 비례(사람 40 = 80×60, 최소 80×60). meta.lua = { id = { hit = 8, w = 칸 W, h = 칸 H } }
python3 motion_build.py [유닛,유닛]
"""
import json, os, subprocess, sys
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))  # 저장소 뿌리

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.expanduser('~/broken-build-media/motion-pilot')  # Wan 프레임 폴더(wan2·wan3)
ASSETS = json.load(open(os.path.join(REPO, 'scripts/assets/assets.json')))
BODY = {a['name']: a['h'] for a in ASSETS if a['kind'] == 'unit' and 'h' in a}
OUT = os.path.join(REPO, 'love/assets/atk')
# 유닛: (Wan 프레임 폴더, 고른 프레임 16장) — 9번째(0부터 8)가 맞히는 순간
PICKS = {
    'apprentice': ('wan3/apprentice_s5', [0, 6, 10, 14, 17, 19, 21, 22, 23, 24, 26, 29, 34, 40, 44, 48]),
    'ranger': ('wan3/ranger_s5', [0, 4, 8, 11, 14, 16, 17, 18, 19, 20, 21, 23, 28, 36, 42, 48]),
    'frostwitch': ('wan3/frostwitch_s9', [0, 3, 5, 6, 7, 8, 9, 9, 11, 12, 14, 16, 20, 25, 33, 44]),
    'sniper': ('wan3/sniper_s9', [0, 3, 6, 8, 10, 12, 14, 16, 17, 18, 19, 21, 30, 40, 44, 48]),
    'necromancer': ('wan3/necromancer_s5', [0, 5, 9, 12, 15, 18, 20, 21, 23, 24, 25, 27, 30, 36, 42, 48]),
    'stormcaller': ('wan3/stormcaller_s5', [0, 2, 4, 6, 7, 8, 9, 11, 13, 14, 16, 20, 30, 38, 43, 48]),
    'taoist': ('wan3/taoist_s5', [0, 3, 5, 7, 8, 9, 10, 12, 14, 15, 16, 18, 22, 32, 38, 46]),
    'jiangshimaster': ('wan3/jiangshimaster_s5', [0, 4, 7, 10, 13, 16, 18, 20, 22, 23, 25, 28, 34, 39, 43, 48]),
    'phoenix': ('wan3/phoenix_s5', [0, 4, 7, 9, 11, 14, 16, 18, 20, 21, 22, 24, 28, 34, 40, 46]),
    'swordsman': ('wan2/sw_c', [0, 4, 8, 9, 9, 10, 11, 12, 15, 15, 16, 16, 22, 28, 34, 42]),
    'bear': ('wan2/bear_c', [0, 6, 10, 13, 14, 14, 16, 18, 19, 20, 20, 21, 24, 28, 33, 40]),
    'archer': ('wan2/archer_d5', [0, 4, 8, 12, 16, 20, 24, 28, 30, 31, 32, 33, 36, 40, 44, 48]),
    'shieldbearer': ('wan3/shieldbearer_s9', [0, 5, 9, 12, 15, 18, 21, 23, 25, 27, 28, 30, 33, 37, 42, 48]),
    'skeleton_w': ('wan3/skeleton_w_s5', [0, 3, 6, 8, 9, 10, 11, 12, 14, 15, 17, 20, 27, 33, 38, 48]),
    'bladedancer': ('wan3/bladedancer_s5', [0, 2, 4, 5, 6, 7, 9, 12, 16, 17, 19, 24, 33, 36, 39, 48]),
    'dragonknight': ('wan3/dragonknight_s5', [0, 3, 5, 7, 8, 9, 10, 12, 16, 18, 22, 30, 38, 42, 45, 48]),
    'wolf': ('wan3/wolf_s9', [0, 5, 9, 12, 15, 18, 20, 22, 26, 27, 29, 31, 34, 38, 43, 48]),
    'monk': ('wan3/monk_s9', [0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 16, 26, 35, 38, 48]),
    'monkeyking': ('wan3/monkeyking_s9', [0, 3, 5, 8, 11, 14, 17, 19, 22, 24, 26, 30, 34, 38, 43, 48]),
    'shadowlord': ('wan3/shadowlord_s9', [0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 18, 28, 31, 36, 48]),
    'golem': ('wan3/golem_s9', [0, 3, 5, 7, 8, 9, 10, 11, 13, 14, 15, 16, 20, 30, 42, 48]),
    'general': ('wan3/general_s9', [0, 6, 10, 12, 14, 16, 19, 23, 31, 32, 33, 35, 37, 40, 44, 48]),
    'cutthroat': ('wan3/cutthroat_s3', [0, 3, 5, 7, 8, 9, 13, 16, 25, 26, 27, 28, 30, 34, 40, 48]),
    # 3b 테마 유닛 (wan4: motion_jobs/jobs7.json)
    'drunkard': ('wan4/drunkard_s5', [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 14, 22, 32, 40, 48]),
    'knifethrower': ('wan4/knifethrower_s5', [0, 4, 8, 11, 14, 16, 18, 20, 22, 24, 26, 28, 32, 38, 43, 48]),
    'fanscholar': ('wan4/fanscholar_s5', [0, 3, 4, 5, 6, 7, 8, 9, 11, 12, 14, 18, 25, 33, 38, 44]),
    'poisoner': ('wan4/poisoner_s5', [0, 3, 5, 7, 9, 10, 11, 12, 13, 14, 16, 20, 28, 34, 38, 44]),
    'swordsaint': ('wan4/swordsaint_s5', [0, 2, 4, 5, 6, 7, 8, 9, 10, 12, 14, 18, 28, 36, 41, 46]),
    'spearman': ('wan4/spearman_s5', [0, 3, 5, 7, 8, 9, 10, 20, 24, 26, 28, 30, 33, 36, 40, 45]),
    'crossbowman': ('wan4/crossbowman_s5', [0, 6, 12, 16, 19, 21, 22, 23, 24, 25, 26, 28, 32, 38, 43, 48]),
    'strategist': ('wan4/strategist_s5', [0, 6, 10, 12, 13, 14, 15, 16, 17, 18, 20, 23, 27, 32, 38, 44]),
    'dualswords': ('wan4/dualswords_s5', [0, 2, 4, 5, 6, 7, 8, 8, 9, 11, 15, 20, 28, 34, 39, 45]),
    'cavalry': ('wan4/cavalry_s9', [0, 4, 7, 9, 10, 11, 12, 13, 14, 15, 17, 22, 30, 36, 40, 46]),  # s5는 창을 뒤로 내질러 jobs7b로 다시 뽑음
}

# 확장 유닛 67 (wan5: motion_jobs/jobs8.json): 맞히는 프레임 하나만 눈으로 고르고(XHIT) 나머지는 spread가 고르게 나눈다.
# 첫 프레임과의 차이·오른쪽 끝으로 자동으로 찾아 보면 손으로 고른 것과 ±4 안에서 33편 중 10편만 맞아 쓰지 않는다
XHIT = {
    'acolyte': 14, 'amazon': 6, 'ancientdragon': 14, 'archangel': 10, 'archmage': 18, 'artillery': 12, 'beastking': 16, 'beastmaster': 16,
    'berserker': 12, 'boar': 14, 'bonearcher': 18, 'bonedragon': 16, 'bonepriest': 12, 'cannoneer': 12, 'chaosblade': 12, 'chronomancer': 14,
    'deathknight': 10, 'deckhand': 10, 'dragonking': 12, 'dragonrider': 12, 'dragonslayer': 26, 'dragonwarrior': 14, 'drake': 8, 'druid': 12,
    'dwarfguard': 12, 'elfblade': 12, 'elfcaptain': 6, 'elfscout': 14, 'frostgiant': 22, 'gladiator': 12, 'graveknight': 12, 'ironguard': 12,
    'jackal': 12, 'judge': 20, 'krakenlord': 10, 'legendarcher': 16, 'lichpriest': 20, 'lightavatar': 12, 'medusa': 14, 'mermaid': 14,
    'minotaur': 14, 'mountainking': 18, 'mummy': 18, 'nightassassin': 12, 'paladin': 18, 'pharaoh': 12, 'piratecaptain': 10, 'powderman': 18,
    'redhare': 18, 'runepriest': 14, 'sandshaman': 16, 'scalemage': 20, 'scorpionarcher': 18, 'shieldmaiden': 12, 'skyarcher': 6, 'spiderqueen': 14,
    'sprout': 12, 'squire': 12, 'steamgolem': 16, 'thunderpriest': 14, 'tinker': 16, 'valkyrie': 20, 'whelp': 6, 'wolfking': 12,
    'wolfshaman': 12, 'worldqueen': 14, 'wulinlord': 14,
}
for _j in json.load(open(os.path.join(HERE, 'motion_jobs/jobs8.json'))):
    _u = _j['name'].rsplit('_s', 1)[0]
    if _u in XHIT: PICKS.setdefault(_u, (f'wan5/{_j["name"]}', XHIT[_u]))


def spread(hit, n=49):
    """맞히는 프레임 hit를 9번째에: 0→hit 9장, hit 뒤 끝까지 7장"""
    return [round(hit * k / 8) for k in range(9)] + [round(hit + (n - 1 - hit) * k / 7) for k in range(1, 8)]


def build(uid):
    src, idx = PICKS[uid]
    sheet = os.path.join(WORK, src + '_h_sheet.png')
    subprocess.run([sys.executable, os.path.join(HERE, 'wan_frames.py'), os.path.join(WORK, src), sheet, f'h{BODY[uid]}'],
                   check=True, stdout=subprocess.DEVNULL)
    if isinstance(idx, int): idx = spread(idx)
    subprocess.run([sys.executable, os.path.join(HERE, 'wan_pick.py'), uid, sheet, ','.join(map(str, idx))], check=True)


if __name__ == '__main__':
    units = sys.argv[1].split(',') if len(sys.argv) > 1 else list(PICKS)
    for u in units:
        build(u)
