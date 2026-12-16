# 게임에 넣을 소리 다듬기.
#  bgm: 끝 xf초를 처음에 등전력으로 겹쳐 끊김 없는 반복으로 → 한 배율로 -16 LUFS(최대 -1.5 dBFS) → ogg (늘린 곡은 bgm_loop.py)
#  sfx: 앞뒤 무음 자르기 → 짧은 끝 페이드 → 최대 -1 dB 맞춤 → 순간 음량이 CAP을 넘으면 낮춤 → ogg
# ~/musicgen/magenta-rt2/.venv/bin/python audio_prep.py bgm|sfx 입력.wav 출력.ogg
import sys, subprocess, tempfile, os, json
import numpy as np
import soundfile as sf


def loop(x, sr, xf=2.0):
    n = int(sr * xf)
    head, body, tail = x[:n], x[n:len(x) - n], x[len(x) - n:]
    t = np.linspace(0, np.pi / 2, n)[:, None]
    joined = tail * np.cos(t) + head * np.sin(t)  # 끝이 사라지며 처음이 들어온다
    return np.concatenate([joined, body])


def trim(x, sr, th=0.01):
    env = np.abs(x).max(axis=1)
    idx = np.where(env > th * env.max())[0]
    x = x[max(0, idx[0] - int(sr * 0.005)): idx[-1] + int(sr * 0.05)]
    f = min(len(x), int(sr * 0.03))
    x[-f:] *= np.linspace(1, 0, f)[:, None]
    return x / max(1e-6, np.abs(x).max()) * 0.89


# 효과음 순간 음량(EBU R128 M, 400ms) 상한. 최대값만 맞추면 꽉 찬 파형(레트로 동전·레벨업)이 -16 LUFS 음악보다 10dB 넘게 커진다.
# 게임 기본 음량(음악 0.55, 효과음 0.7)에서 음악은 약 -21, 상한에 닿은 효과음은 약 -17 LUFS로 들린다
CAP = -14


def mmax(x, sr):
    """순간 음량의 최댓값(LUFS). 400ms보다 짧은 소리도 재도록 뒤에 1초 무음을 붙인다"""
    with tempfile.TemporaryDirectory() as d:
        a = os.path.join(d, 'a.wav')
        sf.write(a, x, sr, subtype='FLOAT')
        r = subprocess.run(['ffmpeg', '-hide_banner', '-nostats', '-i', a, '-af',
                            'apad=pad_dur=1,ebur128=metadata=1,ametadata=print:key=lavfi.r128.M:file=-', '-f', 'null', '-'],
                           capture_output=True, text=True, check=True).stdout
    return max(float(l.split('=')[1]) for l in r.splitlines() if 'r128.M=' in l)


def cap(x, sr):
    return x * min(1, 10 ** ((CAP - mmax(x, sr)) / 20))


def ogg(x, sr, out, loudnorm):
    """loudnorm은 ffmpeg로, OGG Vorbis 쓰기는 libsndfile로 (ffmpeg에 libvorbis가 없음)"""
    if loudnorm:
        # 곡 전체에 같은 배율: ffmpeg loudnorm을 한 번만 돌리면 동적 모드라 곡 앞과 끝의 배율이 달라 반복 이음매에서 음량이 튄다.
        # 통합 음량만 재서(-16 LUFS로) 한 배율을 곱하고, 최대값이 -1.5 dBFS를 넘으면 그만큼 낮춘다
        with tempfile.TemporaryDirectory() as d:
            a = os.path.join(d, 'a.wav')
            sf.write(a, x, sr, subtype='FLOAT')
            r = subprocess.run(['ffmpeg', '-hide_banner', '-nostats', '-i', a, '-af', 'loudnorm=I=-16:print_format=json', '-f', 'null', '-'],
                               capture_output=True, text=True, check=True).stderr
            i = float(json.loads(r[r.rindex('{'):r.rindex('}') + 1])['input_i'])
            g = min(10 ** ((-16 - i) / 20), 10 ** (-1.5 / 20) / max(1e-6, np.abs(x).max()))
            x = x * g
    # 배경음악 약 100kbps. 한 번에 쓰면 2분쯤 되는 곡에서 libsndfile이 죽어(종료 139) 조각으로 나눠 쓴다
    with sf.SoundFile(out, 'w', sr, x.shape[1], format='OGG', subtype='VORBIS', compression_level=0.7 if loudnorm else 0.5) as f:
        for i in range(0, len(x), 65536):
            f.write(x[i:i + 65536])


if __name__ == '__main__':
    kind, src, out = sys.argv[1:4]
    x, sr = sf.read(src, always_2d=True)
    if kind == 'bgm':
        ogg(loop(x, sr), sr, out, True)
    else:
        ogg(cap(trim(x, sr), sr), sr, out, False)
    print(out, f'{len(sf.read(out)[0]) / sr:.1f}s')
