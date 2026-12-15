# 늘린 배경음악(sa3_long.py)을 끊김 없이 도는 곡으로: 박자에 맞춘 반복 구간 [S, E)를 찾아 잘라 낸다.
#  예전 방식(끝 2초를 처음에 겹치기)은 곡 끝과 처음의 박자 위치가 달라 겹치는 동안 두 박자가 같이 들렸다.
#  - 박자: librosa 박자 추적. S는 앞 3~20초, E는 끝 3~60초 안의 박자 자리, S~E는 4박(한 마디)의 배수.
#  - 고르기: S·E 앞뒤 2초의 로그 멜·크로마가 가장 닮고 음량이 가까운 쌍. 파형 상호상관으로 E를 ±10ms 안에서 맞춘다.
#  - 잇기: 끝 0.2초를 S 바로 앞 0.2초로 바꿔 가며(선형) 이어서, 반복할 때 E → S가 곡 안의 흐름처럼 이어진다.
#  - 시드 고르기: 이어 만든 자리(keep초) 앞뒤 소리 변화와 앞뒤 템포 차이가 작은 쪽.
# ~/musicgen/magenta-rt2/.venv/bin/python bgm_loop.py 늘린폴더 출력폴더 [keep초=80]
import os, sys, glob
import numpy as np
import soundfile as sf
import librosa
from audio_prep import ogg

HOP = 512


def feats(y, sr):
    m = librosa.power_to_db(librosa.feature.melspectrogram(y=y, sr=sr, hop_length=HOP, n_mels=64))
    c = librosa.feature.chroma_stft(y=y, sr=sr, hop_length=HOP)
    f = np.vstack([(m - m.mean()) / (m.std() + 1e-6), c * 4])
    return f / (np.linalg.norm(f, axis=0, keepdims=True) + 1e-6)


def sim(F, a, b, w, db=None):
    v = float((F[:, a - w:a + w] * F[:, b - w:b + w]).sum(0).mean())
    if db is not None:  # 특징은 칸마다 정규화해 음량이 빠지므로 앞뒤 2초 음량 차이를 따로 깎는다 (1dB에 0.03)
        v -= 0.03 * (abs(db[a - w:a].mean() - db[b - w:b].mean()) + abs(db[a:a + w].mean() - db[b:b + w].mean()))
    return v


def tempo(y, sr):
    return float(np.atleast_1d(librosa.beat.beat_track(y=y, sr=sr, hop_length=HOP)[0])[0])


def drift(t1, t2):
    """템포 차이 비율. 박자 추적이 반·두 배로 읽는 일이 잦아 2배 차이는 같은 템포로 본다"""
    r = t2 / max(t1, 1)
    while r > 1.5: r /= 2
    while r < 0.75: r *= 2
    return abs(r - 1)


def judge(x, sr, keep):
    y = x.mean(1)
    on = librosa.onset.onset_strength(y=y, sr=sr, hop_length=HOP)
    k = int(keep * sr / HOP)
    jump = on[k - 20:k + 20].max() / (np.percentile(on, 99.5) + 1e-6)  # 이은 자리의 소리 변화 (곡에서 가장 센 소리 대비, 1을 넘으면 튐)
    rms = librosa.feature.rms(y=y, hop_length=HOP)[0]
    s = int(sr / HOP)
    dip = min(rms[i:i + s].mean() for i in range(s * 10, len(rms) - s * 10, s)) / (np.median(rms) + 1e-6)  # 가장 조용한 1초
    t1, t2 = tempo(y[:int(keep * sr)], sr), tempo(y[int((keep + 10) * sr):], sr)
    return jump, dip, t1, t2


def find(x, sr):
    y = x.mean(1)
    _, beats = librosa.beat.beat_track(y=y, sr=sr, hop_length=HOP)
    F = feats(y, sr)
    db = librosa.amplitude_to_db(librosa.feature.rms(y=y, hop_length=HOP)[0], ref=1.0)
    L = F.shape[1]
    w = int(2 * sr / HOP)
    fr = lambda t: int(t * sr / HOP)
    ss = [b for b in beats if fr(3) <= b <= fr(20)]
    if not ss:  # 느린 도입부라 박자가 늦게 잡히면 처음 잡힌 박자들에서
        ss = [b for b in beats if fr(3) <= b][:16]
    es = [b for b in beats if L - fr(60) <= b <= L - fr(3)]
    if not es:  # 끝이 잦아들어 박자가 안 잡히면 뒤쪽 절반의 박자에서
        es = [b for b in beats if L // 2 <= b <= L - fr(3)]
    best = None
    for i, a in enumerate(ss):
        ia = list(beats).index(a)
        for b in es:
            if (list(beats).index(b) - ia) % 4:
                continue
            v = sim(F, a, b, w, db)
            if not best or v > best[0]:
                best = (v, a, b)
    if not best:  # 마디를 맞춘 쌍이 없으면 박자만 맞춘다
        best = max((sim(F, a, b, w, db), a, b) for a in ss for b in es)
    v, a, b = best
    S, E = a * HOP, b * HOP
    # 파형 맞추기: E 둘레 ±10ms에서 S 앞뒤 50ms와 가장 닮은 자리
    r, n = int(0.01 * sr), int(0.05 * sr)
    ref = y[S - n:S + n]
    cs = [float(np.dot(ref, y[E + d - n:E + d + n])) for d in range(-r, r + 1)]
    E += int(np.argmax(cs)) - r
    return S, E, v


def cut(x, sr, S, E, fade=0.2):
    f = int(fade * sr)
    out = x[S:E].copy()
    t = np.linspace(0, 1, f)[:, None]
    out[-f:] = x[E - f:E] * (1 - t) + x[S - f:S] * t
    return out


if __name__ == '__main__':
    src, dst = sys.argv[1], sys.argv[2]
    keep = float(sys.argv[3]) if len(sys.argv) > 3 else 80
    os.makedirs(dst, exist_ok=True)
    names = sorted({os.path.basename(p).rsplit('_', 1)[0] for p in glob.glob(os.path.join(src, '*.wav'))})
    for name in names:
        rows = []
        for p in sorted(glob.glob(os.path.join(src, name + '_*.wav'))):
            if os.path.basename(p).rsplit('_', 1)[0] != name:
                continue
            x, sr = sf.read(p, always_2d=True)
            jump, dip, t1, t2 = judge(x, sr, keep)
            S, E, v = find(x, sr)
            score = v - 0.5 * max(0, jump - 1) - 2 * drift(t1, t2) - 0.5 * max(0, 0.25 - dip)
            rows.append((score, p, S, E, v, jump, dip, t1, t2, sr, x))
            print(f'{os.path.basename(p):22s} 반복 {S / sr:5.1f}~{E / sr:6.1f}s ({(E - S) / sr:5.1f}s) 이음매 닮음 {v:.3f} '
                  f'이은 자리 변화 {jump:4.1f} 조용한 1초 {dip:.2f} 템포 {t1:.0f}/{t2:.0f} → 점수 {score:.3f}', flush=True)
        score, p, S, E, v, jump, dip, t1, t2, sr, x = max(rows, key=lambda r: r[0])
        ogg(cut(x, sr, S, E), sr, os.path.join(dst, name + '.ogg'), True)
        print(f'  → {name}.ogg ← {os.path.basename(p)}', flush=True)
