"""PixelFX 효과를 LÖVE용 시트로: love/assets/fx/<이름>.png + meta.lua
쓰기: python3 pfx_export.py [--fps N] melee/sword-slash fire/fire-ring@ice ...
  <분류/효과>@<색> : PixelFX color.js의 PAL 색 이름으로 다시 칠한다 → <효과>@<색>.png
  --fps N         : 그 뒤 효과들을 N프레임/초로 (큰 범위 효과는 15로 줄여 텍스처 메모리를 반으로)
  --max S         : 그 뒤 한 번 도는 효과들은 S초까지만 남긴다 (연기 꼬리는 전투에서 끊으므로)
  custom/<이름>    : pfx_custom/<이름>.js (PixelFX에 없는 효과를 같은 방식으로 짠 것)
"""
import json, os, shutil, subprocess, sys, tempfile
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))  # 저장소 뿌리
PFX = os.path.expanduser('~/broken-build-media/pixelfx')
DST = os.path.join(REPO, 'love/assets/fx')
# 우리가 짠 효과(pfx_custom/*.js)는 PixelFX의 custom 분류로 복사해 같은 방법으로 그린다
CUSTOM = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'pfx_custom')
os.makedirs(os.path.join(PFX, 'src/fx/custom'), exist_ok=True)
for f in os.listdir(CUSTOM):
    if f.endswith('.js'): shutil.copy(os.path.join(CUSTOM, f), os.path.join(PFX, 'src/fx/custom', f))
PAL = json.loads(subprocess.run(['node', '-e', "import('./src/core/color.js').then(m=>console.log(JSON.stringify(m.PAL)))"],
                                cwd=PFX, check=True, capture_output=True, text=True).stdout)
metaf = os.path.join(DST, 'meta.json')
meta = json.load(open(metaf)) if os.path.exists(metaf) else {}
tmp = tempfile.mkdtemp()
fps, cap, done = None, None, 0
from PIL import Image
args = sys.argv[1:]
while args:
    a = args.pop(0)
    if a == '--fps':
        fps = args.pop(0)
        continue
    if a == '--max':
        cap = float(args.pop(0))
        continue
    fid, _, pal = a.partition('@')
    name = fid.split('/')[1] + ('@' + pal if pal else '')
    cmd = ['node', 'tools/render.mjs', fid, '--sheet', '--out', os.path.join(tmp, name)]
    if pal: cmd += ['--opts', json.dumps({'palette': PAL[pal]})]
    if fps: cmd += ['--fps', fps]
    subprocess.run(cmd, cwd=PFX, check=True, stdout=subprocess.DEVNULL)
    base = fid.split('/')[1]
    d = os.path.join(tmp, name, fid)
    m = json.load(open(os.path.join(d, base + '.json')))['meta']['pixelfx']
    im = Image.open(os.path.join(d, base + '.png'))
    w, h, cols, n = m['frameSize'][0], m['frameSize'][1], m['columns'], m['frames']
    if cap and not m['loop'] and n > cap * m['fps']:
        n = int(cap * m['fps'])
        im = im.crop((0, 0, cols * w, -(-n // cols) * h))
        for i in range(n, -(-n // cols) * cols):  # 마지막 줄의 남는 칸은 비운다
            im.paste((0, 0, 0, 0), ((i % cols) * w, (i // cols) * h, (i % cols + 1) * w, (i // cols + 1) * h))
    m['frames'] = n
    im.save(os.path.join(DST, name + '.png'), optimize=True)
    hits = (m.get('act') or {}).get('hits') or []
    meta[name] = dict(fps=m['fps'], n=m['frames'], w=m['frameSize'][0], h=m['frameSize'][1],
                      cols=m['columns'], ox=m['pivot'][0], oy=m['pivot'][1], loop=bool(m['loop']),
                      hit=hits[0]['t'] if hits else 0)
    done += 1
json.dump(meta, open(metaf, 'w'), indent=1)
with open(os.path.join(DST, 'meta.lua'), 'w') as f:
    f.write('-- pfx_export.py가 만든다 (PixelFX, MIT)\nreturn {\n')
    for k, v in sorted(meta.items()):
        f.write("  ['%s'] = { fps = %d, n = %d, w = %d, h = %d, cols = %d, ox = %d, oy = %d, loop = %s, hit = %g },\n"
                % (k, v['fps'], v['n'], v['w'], v['h'], v['cols'], v['ox'], v['oy'], str(v['loop']).lower(), v['hit']))
    f.write('}\n')
shutil.rmtree(tmp)
print(done, 'exported ->', DST)
