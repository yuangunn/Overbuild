# 레트로 효과음 합성 (sfxr 계열): 소리마다 파형·높이 변화·포락선을 레시피로 적는다. 모델·외부 소리 없음.
# python3 sfx.py 출력폴더  → 효과음별 wav + 전부 이어 붙인 미리듣기 _all.wav
import sys, wave, os
import numpy as np

SR = 44100
rng = np.random.default_rng(7)


def t_of(dur):
    return np.arange(int(SR * dur)) / SR


def osc(kind, freq, dur, duty=0.5):
    """freq: 상수 또는 샘플마다의 주파수 배열"""
    n = int(SR * dur)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    ph = np.cumsum(f) / SR % 1.0
    if kind == 'square':
        return np.where(ph < duty, 1.0, -1.0)
    if kind == 'saw':
        return 2 * ph - 1
    if kind == 'tri':
        return 4 * np.abs(ph - 0.5) - 1
    if kind == 'sine':
        return np.sin(2 * np.pi * ph)
    if kind == 'noise':
        # 높이에 따라 바뀌는 계단 잡음 (sfxr 방식): 주기마다 새 값
        steps = np.floor(np.cumsum(f) / SR * 2).astype(int)
        vals = rng.uniform(-1, 1, steps.max() + 2)
        return vals[steps]
    raise ValueError(kind)


def env(dur, a=0.005, d=None, sustain=0.0, punch=0.0):
    """attack → 지수 감쇠. punch: 시작 순간 더 세게"""
    t = t_of(dur)
    e = np.minimum(1, t / max(a, 1e-4))
    d = d or dur
    e = e * np.exp(-t / (d / 4)) * (1 - sustain) + e * sustain
    e[-int(SR * 0.004):] *= np.linspace(1, 0, int(SR * 0.004))  # 끝 딸깍 방지
    return e * (1 + punch * np.exp(-t / 0.02))


def slide(f0, f1, dur, curve=1.0):
    t = t_of(dur) / dur
    return f0 * (f1 / f0) ** (t ** curve)


def lowpass(x, cut):
    """한 극 저역 통과. cut: 상수 또는 배열(Hz)"""
    c = np.broadcast_to(np.asarray(cut, dtype=float), x.shape)
    a = 1 - np.exp(-2 * np.pi * c / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def notes(seq, kind='square', duty=0.5, gap=0.0, dec=None):
    """seq: [(주파수, 길이)…] 이어 붙인 짧은 선율"""
    out = []
    for f, d in seq:
        s = osc(kind, f, d, duty) * env(d, a=0.003, d=dec or d * 1.5, sustain=0.35)
        out.append(s)
        if gap:
            out.append(np.zeros(int(SR * gap)))
    return np.concatenate(out)


def mix(*parts):
    n = max(len(p) for p in parts)
    y = np.zeros(n)
    for p in parts:
        y[:len(p)] += p
    return y


def at(x, sec):
    return np.concatenate([np.zeros(int(SR * sec)), x])


N = {k: 440 * 2 ** ((i - 9) / 12) for i, k in enumerate('C C# D D# E F F# G G# A A# B'.split())}
def hz(name, octave):
    return N[name] * 2 ** (octave - 4)


R = {}
# ── 전투
R['hit'] = lambda: mix(lowpass(osc('noise', 1800, 0.09), 4000) * env(0.09, d=0.06) * 0.7,
                       osc('square', slide(180, 70, 0.08), 0.08, 0.4) * env(0.08, d=0.07) * 0.5)
R['crit'] = lambda: mix(R['hit']() * 1.1,
                        osc('square', slide(1800, 900, 0.16), 0.16, 0.25) * env(0.16, d=0.12) * 0.45,
                        at(osc('sine', 2600, 0.2) * env(0.2, d=0.2) * 0.25, 0.02))
R['cast'] = lambda: mix(osc('saw', slide(300, 1400, 0.32, 0.7), 0.32) * env(0.32, a=0.03, d=0.4, sustain=0.3) * 0.35,
                        osc('square', slide(600, 2800, 0.32, 0.7), 0.32, 0.25) * env(0.32, a=0.05, d=0.3) * 0.15)
R['explosion'] = lambda: mix(lowpass(osc('noise', slide(3000, 300, 0.6), 0.6), slide(5000, 400, 0.6)) * env(0.6, d=0.5, punch=1.5) * 0.9,
                             osc('square', slide(110, 35, 0.5), 0.5, 0.5) * env(0.5, d=0.4) * 0.4)
R['heal'] = lambda: notes([(hz('C', 5), 0.07), (hz('E', 5), 0.07), (hz('G', 5), 0.07), (hz('C', 6), 0.16)], 'tri') * 0.6
R['shield'] = lambda: (osc('tri', slide(700, 1100, 0.35), 0.35) * (0.6 + 0.4 * osc('sine', 18, 0.35))
                       * env(0.35, a=0.02, d=0.4, sustain=0.2) * 0.5)
R['death'] = lambda: mix(osc('square', slide(700, 90, 0.28, 0.6), 0.28, 0.5) * env(0.28, d=0.3) * 0.45,
                         lowpass(osc('noise', 900, 0.25), 2500) * env(0.25, d=0.15) * 0.3)
R['zap'] = lambda: mix(lowpass(osc('noise', 6000, 0.12), 9000) * env(0.12, d=0.06, punch=2) * 0.6,
                       osc('saw', slide(2400, 400, 0.25), 0.25) * (osc('square', 60, 0.25) * 0.5 + 0.5) * env(0.25, d=0.2) * 0.35)
R['boss_roar'] = lambda: mix(lowpass(osc('saw', slide(90, 55, 1.1), 1.1) * (1 + 0.3 * osc('sine', 9, 1.1)), 900) * env(1.1, a=0.08, d=1.2, sustain=0.4) * 0.8,
                             lowpass(osc('noise', 400, 1.1), 700) * env(1.1, a=0.1, d=1.0) * 0.4)
R['whoosh'] = lambda: lowpass(osc('noise', 3000, 0.35), slide(300, 6000, 0.35, 0.6)) * env(0.35, a=0.12, d=0.3) * 0.8
# ── 상점·보드
R['click'] = lambda: osc('square', 1400, 0.03, 0.5) * env(0.03, d=0.03) * 0.4
R['coin'] = lambda: notes([(hz('B', 5), 0.06), (hz('E', 6), 0.22)], 'square', 0.5, dec=0.18) * 0.45
R['sell'] = lambda: notes([(hz('E', 6), 0.05), (hz('B', 5), 0.05), (hz('E', 5), 0.12)], 'square', 0.5) * 0.4
R['reroll'] = lambda: np.concatenate([lowpass(osc('noise', 2500 + 600 * i, 0.03), 5000) * env(0.03, d=0.03) * 0.6
                                      for i in range(4) for _ in [0]] + [np.zeros(1)])
R['place'] = lambda: mix(osc('square', slide(220, 120, 0.06), 0.06, 0.3) * env(0.06, d=0.05) * 0.5,
                         lowpass(osc('noise', 1200, 0.05), 2500) * env(0.05, d=0.03) * 0.3)
R['merge'] = lambda: mix(notes([(hz('C', 5), 0.06), (hz('E', 5), 0.06), (hz('G', 5), 0.06), (hz('C', 6), 0.06), (hz('E', 6), 0.25)], 'square', 0.25) * 0.4,
                         at(osc('sine', slide(2000, 4000, 0.4), 0.4) * (osc('square', 25, 0.4) * 0.5 + 0.5) * env(0.4, d=0.4) * 0.15, 0.25))
R['levelup'] = lambda: notes([(hz('G', 4), 0.08), (hz('C', 5), 0.08), (hz('E', 5), 0.08), (hz('G', 5), 0.08), (hz('C', 6), 0.4)], 'square', 0.5) * 0.4
R['augment'] = lambda: mix(notes([(hz('A', 4), 0.09), (hz('E', 5), 0.09), (hz('A', 5), 0.09), (hz('C#', 6), 0.5)], 'tri') * 0.5,
                           at(osc('square', hz('A', 6), 0.5, 0.125) * (osc('square', 12, 0.5) * 0.5 + 0.5) * env(0.5, d=0.5) * 0.12, 0.27))
# ── 결과 징글
R['victory'] = lambda: mix(notes([(hz('C', 5), 0.12), (hz('C', 5), 0.12), (hz('C', 5), 0.12), (hz('C', 5), 0.3), (hz('G#', 4), 0.3), (hz('A#', 4), 0.3), (hz('C', 5), 0.2), (hz('A#', 4), 0.1), (hz('C', 5), 0.6)], 'square', 0.5, gap=0.02) * 0.4,
                           notes([(hz('C', 3), 0.48), (hz('G#', 2), 0.3), (hz('A#', 2), 0.3), (hz('C', 3), 0.95)], 'tri', gap=0.02) * 0.35)
R['defeat'] = lambda: mix(notes([(hz('G', 4), 0.25), (hz('F#', 4), 0.25), (hz('F', 4), 0.25), (hz('E', 4), 0.8)], 'square', 0.5, gap=0.03) * 0.35,
                          notes([(hz('C', 3), 0.53), (hz('B', 2), 0.53), (hz('A#', 2), 0.9)], 'tri', gap=0.03) * 0.35)


def save(path, x):
    x = x / max(1e-6, np.abs(x).max()) * 0.89  # -1 dBFS
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())


if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else 'sfx'
    os.makedirs(out, exist_ok=True)
    allx = []
    for name, fn in R.items():
        x = fn()
        save(os.path.join(out, name + '.wav'), x)
        allx += [x / max(1e-6, np.abs(x).max()) * 0.89, np.zeros(int(SR * 0.45))]
        print(f'{name:10s} {len(x) / SR:.2f}s')
    save(os.path.join(out, '_all.wav'), np.concatenate(allx))
