# 게임 곡 늘리기: 원본(90초)의 앞 keep초는 그대로 두고 그 뒤를 duration초까지 같은 지시문으로 이어 만든다(inpaint).
# 원본 끝의 마무리(끝맺음·잦아듦)를 다시 그려야 이어지는 자리에서 곡이 끝났다 다시 시작하지 않는다.
# 윈도우 Stable Audio 3 venv에서: python sa3_long.py sa3_long_jobs.json 원본폴더(out) 출력폴더
import json, os, sys, time, torch, soundfile as sf
from stable_audio_3 import StableAudioModel
jobs, src, out = json.load(open(sys.argv[1], encoding='utf-8')), sys.argv[2], sys.argv[3]
os.makedirs(out, exist_ok=True)
model = StableAudioModel.from_pretrained('medium')
sr = model.model.sample_rate
for j in jobs:
    x, xsr = sf.read(os.path.join(src, j['src']), dtype='float32', always_2d=True)
    assert xsr == sr, (j['src'], xsr)
    ref = torch.from_numpy(x.T.copy())
    for seed in j['seeds']:
        t = time.time()
        a = model.generate(prompt=j['prompt'], duration=float(j['duration']), seed=int(seed), steps=8, sample_size=model.model_config['sample_size'],  # 기본값은 120초로 잘린다
                           inpaint_audio=(sr, ref), inpaint_mask_start_seconds=float(j['keep']), inpaint_mask_end_seconds=float(j['duration']))
        a = a[0] if a.dim() == 3 else a
        sf.write(os.path.join(out, f"{j['name']}_{seed}.wav"), a.float().cpu().clamp(-1, 1).T.numpy(), sr, subtype='PCM_16')
        print(f"done {j['name']} {seed} {time.time() - t:.1f}s", flush=True)
