"""Wan 2.2 I2V로 유닛 원본 그림(1024², 자홍 배경)에서 동작 영상 프레임을 뽑는다.
python3 wan_motion.py 출력폴더 작업.json   (ComfyUI 127.0.0.1:8188 터널)
작업.json = [{ "name", "src", "prompt", "seed", "flf": 첫=끝 프레임, "length", "hi_lora", "hi_cfg", "steps" }, ...]

가속 LoRA(lightx2v 4단계)는 움직임을 느리고 작게 만든다. 고노이즈(큰 움직임) 단계의 LoRA 세기를 낮추고
CFG를 올리면 부정 프롬프트(느린 동작·가만히 서 있음)가 먹혀서 동작이 커진다. 저노이즈 단계는 LoRA 1.0·CFG 1."""
import json, sys, time, uuid, urllib.request, urllib.parse, io, os
from PIL import Image

HOST = 'http://127.0.0.1:8188'
NEG = ('slow motion, standing still, static pose, subtle movement, barely moving, frozen, '
       'camera movement, zoom, panning, background change, scenery, floor, shadow, text, watermark, blurry, '
       'extra limbs, extra weapons, deformed, morphing, melting, multiple characters, cropped')


def req(path, data=None, ctype=None):
    r = urllib.request.Request(HOST + path, data=data, headers={'Content-Type': ctype} if ctype else {})
    return urllib.request.urlopen(r, timeout=900).read()


def upload(img, name):
    buf = io.BytesIO(); img.save(buf, 'PNG')
    b = uuid.uuid4().hex
    body = (f'--{b}\r\nContent-Disposition: form-data; name="image"; filename="{name}"\r\nContent-Type: image/png\r\n\r\n').encode() \
        + buf.getvalue() + f'\r\n--{b}\r\nContent-Disposition: form-data; name="overwrite"\r\n\r\ntrue\r\n--{b}--\r\n'.encode()
    return json.loads(req('/upload/image', body, f'multipart/form-data; boundary={b}'))['name']


def graph(image, pos, j, prefix, size=512):
    steps = j.get('steps', 4)
    half = steps // 2
    vid = {'positive': ['2', 0], 'negative': ['3', 0], 'vae': ['4', 0], 'start_image': ['5', 0],
           'width': size, 'height': size, 'length': j.get('length', 33), 'batch_size': 1}
    if j.get('flf', True):
        vid['end_image'] = ['5', 0]
    return {
        '1': {'class_type': 'CLIPLoader', 'inputs': {'clip_name': 'umt5_xxl_fp8_e4m3fn_scaled.safetensors', 'type': 'wan'}},
        '2': {'class_type': 'CLIPTextEncode', 'inputs': {'text': pos, 'clip': ['1', 0]}},
        '3': {'class_type': 'CLIPTextEncode', 'inputs': {'text': NEG, 'clip': ['1', 0]}},
        '4': {'class_type': 'VAELoader', 'inputs': {'vae_name': 'wan_2.1_vae.safetensors'}},
        '5': {'class_type': 'LoadImage', 'inputs': {'image': image}},
        '6': {'class_type': 'WanFirstLastFrameToVideo' if j.get('flf', True) else 'WanImageToVideo', 'inputs': vid},
        '7': {'class_type': 'UnetLoaderGGUF', 'inputs': {'unet_name': 'Wan2.2-I2V-A14B-HighNoise-Q4_K_M.gguf'}},
        '8': {'class_type': 'LoraLoaderModelOnly', 'inputs': {'model': ['7', 0], 'lora_name': 'wan2.2_i2v_lightx2v_4steps_lora_v1_high_noise.safetensors',
                                                              'strength_model': j.get('hi_lora', 1.0)}},
        '9': {'class_type': 'ModelSamplingSD3', 'inputs': {'model': ['8', 0], 'shift': 5.0}},
        '10': {'class_type': 'UnetLoaderGGUF', 'inputs': {'unet_name': 'Wan2.2-I2V-A14B-LowNoise-Q4_K_M.gguf'}},
        '11': {'class_type': 'LoraLoaderModelOnly', 'inputs': {'model': ['10', 0], 'lora_name': 'wan2.2_i2v_lightx2v_4steps_lora_v1_low_noise.safetensors', 'strength_model': 1.0}},
        '12': {'class_type': 'ModelSamplingSD3', 'inputs': {'model': ['11', 0], 'shift': 5.0}},
        '13': {'class_type': 'KSamplerAdvanced', 'inputs': {'model': ['9', 0], 'add_noise': 'enable', 'noise_seed': j.get('seed', 1), 'steps': steps,
                                                            'cfg': j.get('hi_cfg', 1.0), 'sampler_name': 'euler', 'scheduler': 'simple',
                                                            'positive': ['6', 0], 'negative': ['6', 1], 'latent_image': ['6', 2],
                                                            'start_at_step': 0, 'end_at_step': half, 'return_with_leftover_noise': 'enable'}},
        '14': {'class_type': 'KSamplerAdvanced', 'inputs': {'model': ['12', 0], 'add_noise': 'disable', 'noise_seed': j.get('seed', 1), 'steps': steps,
                                                            'cfg': 1.0, 'sampler_name': 'euler', 'scheduler': 'simple',
                                                            'positive': ['6', 0], 'negative': ['6', 1], 'latent_image': ['13', 0],
                                                            'start_at_step': half, 'end_at_step': 10000, 'return_with_leftover_noise': 'disable'}},
        '15': {'class_type': 'VAEDecode', 'inputs': {'samples': ['14', 0], 'vae': ['4', 0]}},
        '16': {'class_type': 'SaveImage', 'inputs': {'images': ['15', 0], 'filename_prefix': prefix}},
    }


def run(out, j):
    tag = j['name']
    if os.path.isdir(f'{out}/{tag}') and len(os.listdir(f'{out}/{tag}')) >= j.get('length', 33):
        print(tag, 'skip (이미 있음)', flush=True); return
    img = Image.open(os.path.expanduser(j['src'])).convert('RGB').resize((512, 512), Image.LANCZOS)
    up = upload(img, f'mo_{tag}.png')
    pos = (f"{j['prompt']} Detailed pixel art game sprite, side view, static camera, the whole body and weapon stay inside the frame, "
           'flat solid magenta background, no shadow, no visual effects. ' + j.get('tail', 'Fast, snappy, powerful fighting game attack animation.'))
    pid = json.loads(req('/prompt', json.dumps({'prompt': graph(up, pos, j, f'motion/{tag}'), 'client_id': 'mo'}).encode(), 'application/json'))['prompt_id']
    t0 = time.time()
    while True:
        h = json.loads(req('/history/' + pid))
        st = h.get(pid, {}).get('status', {})
        if st.get('completed'):
            break
        if st.get('status_str') == 'error':
            print(tag, 'error', json.dumps(st)[:800], flush=True); return
        time.sleep(3)
    os.makedirs(f'{out}/{tag}', exist_ok=True)
    imgs = h[pid]['outputs']['16']['images']
    for i, im in enumerate(imgs):
        q = urllib.parse.urlencode({'filename': im['filename'], 'subfolder': im['subfolder'], 'type': im['type']})
        open(f'{out}/{tag}/{i:03d}.png', 'wb').write(req('/view?' + q))
    print(tag, len(imgs), 'frames', f'{time.time() - t0:.0f}s', flush=True)


if __name__ == '__main__':
    out, jobs = sys.argv[1], json.load(open(sys.argv[2]))
    for j in jobs:
        run(out, j)
