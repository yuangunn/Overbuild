# 모델을 한 번 올려 jobs.json의 소리를 차례로 만든다: [{name, prompt, duration, seed}]
import json, os, sys, time, torch, soundfile as sf
from stable_audio_3 import StableAudioModel
jobs = json.load(open(sys.argv[1], encoding='utf-8'))
out = sys.argv[2]
os.makedirs(out, exist_ok=True)
t0 = time.time()
model = StableAudioModel.from_pretrained('medium')
sr = model.model.sample_rate
print(f'load {time.time() - t0:.1f}s', flush=True)
for j in jobs:
    t = time.time()
    audio = model.generate(prompt=j['prompt'], duration=float(j['duration']), seed=int(j['seed']), steps=8)
    a = audio[0] if audio.dim() == 3 else audio
    sf.write(os.path.join(out, j['name'] + '.wav'), a.float().cpu().clamp(-1, 1).T.numpy(), sr, subtype='PCM_16')
    print(f"done {j['name']} {time.time() - t:.1f}s", flush=True)
