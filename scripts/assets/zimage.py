# Z-Image Turbo(Apache 2.0) 호출: 노트북 ComfyUI API(ssh 터널 127.0.0.1:8188)에 그래프를 넣고 PNG를 받는다.
import json, time, uuid, urllib.request, urllib.parse

API = 'http://127.0.0.1:8188'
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


def submit(prompt, w, h, seed, prefix):
    return post('/prompt', {'prompt': graph(prompt, w, h, seed, prefix), 'client_id': str(uuid.uuid4())})['prompt_id']


def run(prompt, w, h, seed, prefix):
    return wait(submit(prompt, w, h, seed, prefix))


def wait(pid):
    while True:
        hist = json.load(urllib.request.urlopen(f'{API}/history/{pid}'))
        if pid in hist and hist[pid].get('outputs'):
            img = hist[pid]['outputs']['10']['images'][0]
            q = urllib.parse.urlencode({'filename': img['filename'], 'subfolder': img['subfolder'], 'type': img['type']})
            return urllib.request.urlopen(f'{API}/view?{q}').read()
        if pid in hist and hist[pid].get('status', {}).get('status_str') == 'error':
            raise RuntimeError(json.dumps(hist[pid]['status'])[:500])
        time.sleep(1)
