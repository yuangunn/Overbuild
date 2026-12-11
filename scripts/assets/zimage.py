# Z-Image Turbo(Apache 2.0)로 그림을 뽑고(노트북 ComfyUI, ssh 터널 127.0.0.1:8188) 맥에서 DawnBringer 16색 도트로 바꾼다.
# python3 zimage.py jobs.json 출력폴더
import json, sys, os, time, uuid, urllib.request, urllib.parse
from PIL import Image

API = 'http://127.0.0.1:8188'
DB16 = ['140c1c', '442434', '30346d', '4e4a4e', '854c30', '346524', 'd04648', '757161',
        '597dce', 'd27d2c', '8595a1', '6daa2c', 'd2aa99', '6dc2ca', 'dad45e', 'deeed6']
NEG = 'text, letters, watermark, signature, logo, blurry, photo, 3d render, smooth gradient, anti-aliasing'


def graph(prompt, w, h, seed, prefix):
    return {
        '1': {'class_type': 'UNETLoader', 'inputs': {'unet_name': 'z_image_turbo_nvfp4.safetensors', 'weight_dtype': 'default'}},
        '2': {'class_type': 'CLIPLoader', 'inputs': {'clip_name': 'qwen_3_4b_fp8_mixed.safetensors', 'type': 'lumina2'}},
        '3': {'class_type': 'VAELoader', 'inputs': {'vae_name': 'ae.safetensors'}},
        '4': {'class_type': 'ModelSamplingAuraFlow', 'inputs': {'model': ['1', 0], 'shift': 3}},
        '5': {'class_type': 'CLIPTextEncode', 'inputs': {'clip': ['2', 0], 'text': prompt}},
        '6': {'class_type': 'CLIPTextEncode', 'inputs': {'clip': ['2', 0], 'text': NEG}},
        '7': {'class_type': 'EmptySD3LatentImage', 'inputs': {'width': w, 'height': h, 'batch_size': 1}},
        '8': {'class_type': 'KSampler', 'inputs': {'model': ['4', 0], 'positive': ['5', 0], 'negative': ['6', 0], 'latent_image': ['7', 0],
                                                    'seed': seed, 'steps': 8, 'cfg': 1.0, 'sampler_name': 'res_multistep', 'scheduler': 'simple', 'denoise': 1.0}},
        '9': {'class_type': 'VAEDecode', 'inputs': {'samples': ['8', 0], 'vae': ['3', 0]}},
        '10': {'class_type': 'SaveImage', 'inputs': {'images': ['9', 0], 'filename_prefix': prefix}},
    }


def post(path, data):
    req = urllib.request.Request(API + path, json.dumps(data).encode(), {'Content-Type': 'application/json'})
    return json.load(urllib.request.urlopen(req))


def run(prompt, w, h, seed, prefix):
    pid = post('/prompt', {'prompt': graph(prompt, w, h, seed, prefix), 'client_id': str(uuid.uuid4())})['prompt_id']
    while True:
        hist = json.load(urllib.request.urlopen(f'{API}/history/{pid}'))
        if pid in hist and hist[pid].get('outputs'):
            img = hist[pid]['outputs']['10']['images'][0]
            q = urllib.parse.urlencode({'filename': img['filename'], 'subfolder': img['subfolder'], 'type': img['type']})
            return urllib.request.urlopen(f'{API}/view?{q}').read()
        if pid in hist and hist[pid].get('status', {}).get('status_str') == 'error':
            raise RuntimeError(json.dumps(hist[pid]['status'])[:500])
        time.sleep(1)


def palette_img():
    p = Image.new('P', (1, 1))
    flat = []
    for c in DB16:
        flat += [int(c[i:i + 2], 16) for i in (0, 2, 4)]
    p.putpalette(flat + [0] * (768 - len(flat)))
    return p


def pixelate(src, size, dither=False):
    """BOX로 줄여 색을 평균한 뒤 DB16에 맞춘다. 미리보기는 4배 nearest"""
    small = src.convert('RGB').resize(size, Image.BOX)
    q = small.quantize(palette=palette_img(), dither=Image.Dither.FLOYDSTEINBERG if dither else Image.Dither.NONE)
    return q.convert('RGB')


if __name__ == '__main__':
    jobs = json.load(open(sys.argv[1]))
    out = sys.argv[2]
    os.makedirs(out, exist_ok=True)
    for j in jobs:
        for seed in j['seeds']:
            name = f"{j['name']}_{seed}"
            t0 = time.time()
            png = run(j['prompt'], j['w'], j['h'], seed, 'overbuild_' + name)
            raw = os.path.join(out, name + '_raw.png')
            open(raw, 'wb').write(png)
            src = Image.open(raw)
            for tag, dither in (('', False), ('_d', True)):
                px = pixelate(src, tuple(j['px']), dither)
                px.save(os.path.join(out, f'{name}{tag}_px.png'))
                px.resize((px.width * 4, px.height * 4), Image.NEAREST).save(os.path.join(out, f'{name}{tag}_x4.png'))
            print(f'{name}: {time.time() - t0:.1f}s', flush=True)
