# 에셋 출처

- `bgm/*.ogg`, `sfx/real/*.ogg`: Stable Audio 3 Medium으로 만들었다 (프롬프트·시드는 `scripts/assets/sa3_jobs.json`, `<곡>_b.ogg`는 같은 프롬프트의 다른 시드). Powered by Stability AI. 모델은 Stability AI Community License를 따르고, 출력물은 만든 사람이 소유한다.
- `sfx/retro/*.ogg`: `scripts/assets/sfx.py`가 합성한 소리 (외부 소리·모델 없음).
- `units/`, `portraits/`, `busts/`(장면용 큰 초상, 초상과 같은 원본), `icons/`, `ui/`, `art/`, `bg/`, `cards/`: Z-Image Turbo(Tongyi-MAI, Apache 2.0)로 그려 세미도트로 줄였다. 묘사·시드는 `scripts/assets/assets.json`·`bg_jobs.json`, 고른 시드는 `picks.json`, 만드는 방법은 `scripts/assets/README.md`.
- 영웅(나만의 영웅 외형)·그림이 없을 때의 대체 도트: DawnLike by DragonDePlatino (CC-BY 4.0), 동방 도트: Ninja Adventure by Pixel-Boy (CC0), 팔레트: DawnBringer, 글꼴: 갈무리 (OFL) — `public/sprites`, `love/fonts` 참고.
- `atk/`, `walk/`: 유닛 그림을 첫·끝 프레임으로 주고 Wan 2.2 I2V A14B(Wan-AI, Apache 2.0)로 만든 동작 영상에서 프레임을 골라 세미도트로 줄였다. 작업 목록은 `scripts/assets/motion_jobs/`, 고른 프레임은 `scripts/assets/motion_build.py`.
- `fx/`: PixelFX(patch-gg/pixelfx, MIT, Copyright (c) 2026 Patch, Hugo Duprez)로 그린 효과 시트 (`scripts/assets/pfx_export.py`). 사용 허락 전문은 `fx/PIXELFX_LICENSE.txt`. `roar-wave`·`song-notes`·`net-throw`·`talisman`·`thrown-dagger`는 이 저장소의 `scripts/assets/pfx_custom/`에서 PixelFX 그리기 함수로 짠 효과다.
