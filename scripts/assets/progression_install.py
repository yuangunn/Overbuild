# 판 밖 성장 그림(docs/PROGRESSION.md 7절)을 게임에 넣는다. 고른 것은 progression_picks.json.
#  호칭 초상 → portraits/cmd_<id>_t<단계>.png(64) + busts/cmd_<id>_t<단계>.png(128) + 표정 busts/cmd_<id>_t<단계>_<표정>.png
#    표정: 호칭 초상은 얼굴 타원을 원본 초상에서 그대로 가져왔으므로(titles.py), 이미 고른 표정 그림(face/, picks.json "<이름>@<표정>")의
#    얼굴 타원을 호칭 초상 원본에 붙여 만든다. 다시 그리지 않아 단계마다 같은 얼굴·같은 표정이다.
#  사건 인물 → busts/npc_<id>.png · 사건 그림 → art/ev_<id>.png(320×180) · 지역 지도 → art/map_<지역>.png(지도 창 592×268을 1.5배로 그리므로 888×402)
#  이동 장면 배경 → art/travel_<지역>.png(960×540) · 유물 → icons/<유물 id>.png(32) + @16·@64
# python3 progression_install.py ~/broken-build-media love/assets
import io, json, os, shutil, sys
from PIL import Image
from gen_all import flat, square_crop, center_fit
from sprites import key_out, quant, outline
from busts import bust, with_face
from faces import mask

HERE = os.path.dirname(os.path.abspath(__file__))
P = json.load(open(os.path.join(HERE, 'progression_picks.json')))
PICKS = json.load(open(os.path.join(HERE, 'picks.json')))
FACES = json.load(open(os.path.join(HERE, 'faces.json')))
media, dst = sys.argv[1], sys.argv[2]
prog, gen = os.path.join(media, 'progression'), os.path.join(media, 'progression', 'gen')
out = lambda d, n: os.path.join(dst, d, n)
for d in ('portraits', 'busts', 'art', 'icons'):
    os.makedirs(os.path.join(dst, d), exist_ok=True)

for cid, seeds in P['titles'].items():
    f = FACES['cmd_' + cid]
    for t, seed in enumerate(seeds, 1):
        name, raw = f'cmd_{cid}_t{t}', os.path.join(prog, 'titles', 'raw', f'{cid}_t{t}_{seed}.png')
        src = square_crop(Image.open(raw)).convert('RGB')
        flat(src, 64, 64, 32).save(out('portraits', name + '.png'))
        cut = dict(zip(('step', 'far'), P['cut'].get(name, ())))  # 바탕 지우기가 옷·수염까지 번지는 초상만 좁게
        base = bust(raw, **cut)
        base.save(out('busts', name + '.png'))
        for ex in f['expr']:
            fs = PICKS.get(f'cmd_{cid}@{ex}')
            if fs is None:
                continue
            fimg = Image.open(os.path.join(media, 'assets-gen', 'face', f'cmd_{cid}_{ex}_{fs}.png')).convert('RGB')
            buf = io.BytesIO()
            Image.composite(fimg, src, mask(src.size, f['face'], 8)).save(buf, 'PNG')
            with_face(raw, buf, f['face'], base, **cut).save(out('busts', f'{name}_{ex}.png'))
    print('호칭', cid)

for nid, seed in P['npc'].items():
    bust(os.path.join(gen, 'portrait', 'raw', f'npc_{nid}_{seed}.png')).save(out('busts', f'npc_{nid}.png'))
for eid, seed in P['events'].items():
    shutil.copy(os.path.join(gen, 'illus', f'ev_{eid}_{seed}.png'), out('art', f'ev_{eid}.png'))
for z, n in P['maps'].items():
    flat(Image.open(os.path.join(gen, 'illus', 'raw', n + '.png')), 888, 402, 64).save(out('art', f'map_{z}.png'))
for z, seed in P['travel'].items():
    shutil.copy(os.path.join(gen, 'illus', f'travel_{z}_{seed}.png'), out('art', f'travel_{z}.png'))
for rid, n in P['relics'].items():
    shutil.copy(os.path.join(gen, 'icon', n + '.png'), out('icons', rid + '.png'))
    keyed = key_out(Image.open(os.path.join(gen, 'icon', 'raw', n + '.png')))
    for size, colors in ((16, 12), (64, 28)):
        outline(quant(center_fit(keyed, size, 1), colors)).save(out('icons', f'{rid}@{size}.png'))
print('사건 인물', len(P['npc']), '사건 그림', len(P['events']), '지도', len(P['maps']), '이동', len(P['travel']), '유물', len(P['relics']))
