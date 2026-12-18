# 고른 시드를 게임 에셋으로 넣는다: picks.json {"이름": 시드, …} (없으면 첫 시드)
#  unit → love/assets/units/<이름>_0·1.png, portrait → portraits/<이름>.png, icon → icons/<이름>.png(32) + @16·@20·@24·@48·@64,
#  ui → ui/<이름>.png, illus → art/<이름>.png
# python3 install.py assets.json 생성폴더 picks.json love/assets
import json, sys, os, shutil
from PIL import Image
from sprites import key_out, quant, outline
from gen_all import center_fit

jobs = json.load(open(sys.argv[1]))
root, dst = sys.argv[2], sys.argv[4]
picks = json.load(open(sys.argv[3])) if os.path.exists(sys.argv[3]) else {}
# 아이콘 크기별 파일(크기, 색 수): 화면이 쓰는 크기마다 원본에서 따로 줄여 늘려 그리지 않는다 (32는 기본 <이름>.png)
ICON_SIZES = ((16, 12), (20, 14), (24, 16), (32, 20), (48, 28), (64, 28))
DIR = {'unit': 'units', 'portrait': 'portraits', 'icon': 'icons', 'ui': 'ui', 'illus': 'art'}
n = 0
for j in jobs:
    kind, name = j['kind'], j['name']
    seed = picks.get(name, j['seeds'][0])
    if seed != 'skip' and seed not in j['seeds']:  # 같은 이름이 다른 종류에도 있을 때 (유닛 lantern·아이콘 lantern): 시드는 전체에서 겹치지 않는다
        seed = j['seeds'][0]
    if seed is None or seed == 'skip':
        continue
    src = os.path.join(root, kind, f'{name}_{seed}')
    out = os.path.join(dst, DIR[kind])
    os.makedirs(out, exist_ok=True)
    if kind == 'unit':
        for fr in (0, 1):
            shutil.copy(f'{src}_{fr}.png', os.path.join(out, f'{name}_{fr}.png'))
    elif kind == 'icon' and name != 'app':
        # key: 'ui'면 갇힌 자홍까지 지운다 (분홍이 없는 그림에 남은 배경 찌꺼기)
        keyed = key_out(Image.open(os.path.join(root, kind, 'raw', f'{name}_{seed}.png')), j.get('key'))
        for size, colors in ICON_SIZES:
            outline(quant(center_fit(keyed, size, 1), colors)).save(os.path.join(out, f'{name}.png' if size == 32 else f'{name}@{size}.png'))
    else:
        shutil.copy(src + '.png', os.path.join(out, name + '.png'))
    n += 1
# 유닛 몸 키(무기 제외, px): 게임이 체력바·오라·피격 범위를 몸 키에 맞춘다 (없는 유닛은 그림 크기로 어림)
hs = {j['name']: j['h'] for j in jobs if j['kind'] == 'unit' and 'h' in j}
if hs:  # 유닛이 없는 주문서(초상·일러스트만)로 돌리면 메타를 빈 표로 덮어쓰지 않는다
  with open(os.path.join(dst, 'units', 'meta.lua'), 'w') as f:
    f.write('-- install.py가 만든다: 유닛 몸 키(px, 무기 제외)\nreturn { ' + ', '.join(f'{k} = {{ h = {v} }}' for k, v in sorted(hs.items())) + ' }\n')
print(f'{n}개 넣음 → {dst} (몸 키 {len(hs)}종)')
