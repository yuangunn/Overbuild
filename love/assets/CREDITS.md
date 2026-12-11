# 에셋 출처

- `bgm/*.ogg`, `sfx/real/*.ogg`: Stable Audio 3 Medium으로 만들었다 (프롬프트·시드는 `scripts/assets/sa3_jobs.json`, `<곡>_b.ogg`는 같은 프롬프트의 다른 시드). Powered by Stability AI. 모델은 Stability AI Community License를 따르고, 출력물은 만든 사람이 소유한다.
- `sfx/retro/*.ogg`: `scripts/assets/sfx.py`가 합성한 소리 (외부 소리·모델 없음).
- `units/`, `portraits/`, `icons/`, `ui/`, `art/`, `bg/`: Z-Image Turbo(Tongyi-MAI, Apache 2.0)로 그려 세미도트로 줄였다. 묘사·시드는 `scripts/assets/assets.json`·`bg_jobs.json`, 고른 시드는 `picks.json`, 만드는 방법은 `scripts/assets/README.md`.
- 영웅(나만의 영웅 외형)·그림이 없을 때의 대체 도트: DawnLike by DragonDePlatino (CC-BY 4.0), 동방 도트: Ninja Adventure by Pixel-Boy (CC0), 팔레트: DawnBringer, 글꼴: 갈무리 (OFL) — `public/sprites`, `love/fonts` 참고.
