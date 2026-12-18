# 세미도트 그림 한꺼번에: assets.json의 주문(kind·name·desc·seeds·size…)을 Z-Image Turbo로 그려 종류별로 다듬는다.
# kind: unit(투명 배경 스프라이트, 발 맞춤, 2프레임) · portrait(초상 정사각) · icon(투명 배경, 가운데) ·
#       ui(투명 배경, 정한 크기로 늘림) · illus(일러스트, 정한 크기)
# python3 gen_all.py assets.json 출력폴더 [--kind 종류] [--only 이름,이름] [--skip-gen: 있는 원본은 다시 그리지 않음]
import json, sys, os, time
import numpy as np
from PIL import Image
import zimage
from sprites import key_out, fit, fit_body, quant, outline, bob

MAGENTA = 'plain flat solid magenta background (#FF00FF), no shadow, no ground, no text'
PROMPT = {
    'unit': ('detailed HD pixel art game character sprite, a single full body character standing in an idle battle pose, side view facing right, {desc}. '
             'Semi-pixel art style for a modern 2D RPG, clean shading, dark outline, centered in frame, whole body visible, ' + MAGENTA),
    # 몸이 없는 떠다니는 괴물 (도깨비불·등롱): 'standing full body character'를 쓰면 사람 몸을 붙인다
    'unit_float': ('detailed HD pixel art game monster sprite, {desc}, floating in mid air, side view facing right. '
                   'Semi-pixel art style for a modern 2D RPG, clean shading, dark outline, centered in frame, ' + MAGENTA),
    'portrait': ('detailed HD pixel art character portrait, head and shoulders bust facing the viewer, {desc}. '
                 'Semi-pixel art style, rich colors, soft rim light, plain dark purple background, no text'),
    # portrait_b: 초상 그림체 맞추기 (바르도 그림체: 만화 캐릭터풍 세미도트. 카툰의 신체 왜곡·스티커 질감도, 실사도 아니게)
    'portrait_b': ('detailed HD pixel art character portrait, head and shoulders bust facing the viewer, {desc}. '
                   'Classic fantasy JRPG character portrait illustration, clean bold outlines, cel shading, natural proportions, '
                   'semi-pixel art style, rich colors, soft rim light, plain dark purple background, no text'),
    'icon': 'detailed HD pixel art game icon of {desc}, a single object centered, bold readable silhouette with dark outline, semi-pixel art style, ' + MAGENTA,
    # v2: 어둡거나 분홍 바탕 판을 그려 넣은 아이콘을 다시 그릴 때
    'icon_v2': ('detailed HD pixel art game icon of {desc}, a single object centered, bright saturated colors, high contrast, light rim highlight, '
                'bold readable silhouette with dark outline, no background tile, no frame, no border, semi-pixel art style, ' + MAGENTA),
    # v3: 'game icon'·'rim highlight'은 흰 띠를 두른 납작한 스티커로 나온다 → 인벤토리 물건 그림으로 부르고 칠한 음영·재질을 적는다
    'icon_v3': ('detailed HD pixel art RPG inventory item sprite of {desc}, a single object centered, '
                'rich painted shading with depth and material texture, the dark outline sits directly on the background, '
                'semi-pixel art style, ' + MAGENTA),
    'ui': ('pixel art game user interface element: {desc}. Front view, flat, perfectly symmetrical, semi-pixel art style, clean edges, '
           'plain flat solid magenta background (#FF00FF), no text, no letters, no symbols'),
    'illus': 'detailed HD pixel art game illustration, {desc}. Semi-pixel art style, rich colors, cinematic lighting, no text',
}
SIZE = {'unit': (1024, 1024), 'portrait': (1024, 1024), 'icon': (1024, 1024), 'ui': (1024, 1024), 'illus': (1664, 928)}


def center_fit(img, size, margin=1):
    """알파 범위로 잘라 정사각 size칸 가운데에 (투명도 고려 BOX 축소)"""
    out = fit(img, size, margin)  # 발 맞춤으로 넣은 뒤 세로만 가운데로 옮긴다
    a = np.array(out)
    ys = np.where(a[..., 3].max(axis=1) > 0)[0]
    if len(ys):
        h = ys[-1] - ys[0] + 1
        top = (size - h) // 2
        b = np.zeros_like(a)
        b[top:top + h] = a[ys[0]:ys[0] + h]
        a = b
    return Image.fromarray(a)


def stretch(img, w, h):
    """알파 범위로 잘라 정확히 w×h로 (UI 틀)"""
    img = img.crop(img.getchannel('A').getbbox())
    a = np.array(img).astype(float) / 255
    a[..., :3] *= a[..., 3:4]
    s = np.array(Image.fromarray((a * 255).astype(np.uint8)).resize((w, h), Image.BOX)).astype(float) / 255
    al = s[..., 3:4]
    rgb = np.where(al > 0, s[..., :3] / np.maximum(al, 1e-6), 0)
    out = np.dstack([rgb, (al > 0.5).astype(float)])
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8))


def flat(img, w, h, colors):
    small = img.convert('RGB').resize((w, h), Image.BOX)
    return small.quantize(colors=colors, method=Image.Quantize.FASTOCTREE, kmeans=4, dither=Image.Dither.NONE).convert('RGB')


def square_crop(img):
    w, h = img.size
    s = min(w, h)
    return img.crop(((w - s) // 2, 0, (w - s) // 2 + s, s))  # 초상은 위쪽(얼굴)을 남긴다


def process(j, raw, out, seed):
    k, name = j['kind'], f"{j['name']}_{seed}"
    src = Image.open(raw)
    if k == 'unit':
        keyed = key_out(src, 'unit')
        # h(몸 키, 무기 제외)가 있으면 압축 비례로, 없으면 무기까지 size칸에 꽉
        body = fit_body(keyed, j['h'], j.get('size', 48), 1) if 'h' in j else fit(keyed, j.get('size', 48), 1)
        sp = outline(quant(body, j.get('colors', 24)))
        sp.save(os.path.join(out, name + '_0.png'))
        bob(sp).save(os.path.join(out, name + '_1.png'))
    elif k == 'portrait':
        flat(square_crop(src), j.get('size', 64), j.get('size', 64), j.get('colors', 32)).save(os.path.join(out, name + '.png'))
    elif k == 'icon':
        outline(quant(center_fit(key_out(src), j.get('size', 32), 1), j.get('colors', 20))).save(os.path.join(out, name + '.png'))
    elif k == 'ui':
        w, h = j['wh']
        quant(stretch(key_out(src, 'ui'), w, h), j.get('colors', 24)).save(os.path.join(out, name + '.png'))
    elif k == 'illus':
        w, h = j['wh']
        flat(src, w, h, j.get('colors', 64)).save(os.path.join(out, name + '.png'))


if __name__ == '__main__':
    jobs = json.load(open(sys.argv[1]))
    root = sys.argv[2]
    arg = lambda flag: sys.argv[sys.argv.index(flag) + 1] if flag in sys.argv else None
    kind, only = arg('--kind'), arg('--only')
    only = set(only.split(',')) if only else None
    t0 = time.time()
    # 24장씩 한꺼번에 넣고 기다린다: 같은 ComfyUI를 다른 작업과 나눠 쓸 때 번갈아 돌고 모델을 덜 바꿔 올린다
    todo = []
    for j in jobs:
        if (kind and j['kind'] != kind) or (only and j['name'] not in only):
            continue
        out = os.path.join(root, j['kind'])
        os.makedirs(os.path.join(out, 'raw'), exist_ok=True)
        for seed in j['seeds']:
            todo.append((j, out, seed, os.path.join(out, 'raw', f"{j['name']}_{seed}.png")))
    n = 0
    for c in range(0, len(todo), 24):
        chunk = todo[c:c + 24]
        pids = []
        for j, out, seed, raw in chunk:
            need = not ('--skip-gen' in sys.argv and os.path.exists(raw))  # --skip-gen: 이미 그린 것은 다시 그리지 않는다
            w, h = SIZE[j['kind']]
            tpl = PROMPT[j['kind'] + ('_' + j['style'] if j.get('style') else '')]
            pids.append(zimage.submit(tpl.format(desc=j['desc']), w, h, seed, f"overbuild_{j['kind']}_{j['name']}") if need else None)
        for (j, out, seed, raw), pid in zip(chunk, pids):
            if pid:
                open(raw, 'wb').write(zimage.wait(pid))
            process(j, raw, out, seed)
            n += 1
            print(f"{j['kind']:8s} {j['name']}_{seed:<6d} {time.time() - t0:6.0f}s", flush=True)
    print(f'끝: {n}장 {time.time() - t0:.0f}s', flush=True)
