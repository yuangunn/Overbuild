"""PixelFX 효과를 LÖVE용 시트로: love/assets/fx/<이름>.png + meta.lua
쓰기: python3 pfx_export.py melee/sword-slash fire/fire-ring ...
"""
import json, os, shutil, subprocess, sys, tempfile
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))  # 저장소 뿌리
PFX = os.path.expanduser('~/broken-build-media/pixelfx')
DST = os.path.join(REPO, 'love/assets/fx')
ids = sys.argv[1:]
tmp = tempfile.mkdtemp()
subprocess.run(['node', 'tools/render.mjs', *ids, '--sheet', '--out', tmp], cwd=PFX, check=True, stdout=subprocess.DEVNULL)
metaf = os.path.join(DST, 'meta.json')
meta = json.load(open(metaf)) if os.path.exists(metaf) else {}
for i in ids:
    name = i.split('/')[1]
    d = os.path.join(tmp, i)
    m = json.load(open(os.path.join(d, name + '.json')))['meta']['pixelfx']
    shutil.copy(os.path.join(d, name + '.png'), os.path.join(DST, name + '.png'))
    hits = (m.get('act') or {}).get('hits') or []
    meta[name] = dict(fps=m['fps'], n=m['frames'], w=m['frameSize'][0], h=m['frameSize'][1],
                      cols=m['columns'], ox=m['pivot'][0], oy=m['pivot'][1], loop=bool(m['loop']),
                      hit=hits[0]['t'] if hits else 0)
json.dump(meta, open(metaf, 'w'), indent=1)
with open(os.path.join(DST, 'meta.lua'), 'w') as f:
    f.write('-- pfx_export.py가 만든다 (PixelFX, MIT)\nreturn {\n')
    for k, v in sorted(meta.items()):
        f.write("  ['%s'] = { fps = %d, n = %d, w = %d, h = %d, cols = %d, ox = %d, oy = %d, loop = %s, hit = %g },\n"
                % (k, v['fps'], v['n'], v['w'], v['h'], v['cols'], v['ox'], v['oy'], str(v['loop']).lower(), v['hit']))
    f.write('}\n')
shutil.rmtree(tmp)
print(len(ids), 'exported ->', DST)
