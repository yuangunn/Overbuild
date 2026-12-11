# 에셋 만들기

게임의 소리·그림을 다시 만드는 스크립트. 생성 모델은 출력물을 공개 배포할 수 있는 것만 쓴다 (`love/assets/CREDITS.md`).

| 무엇 | 스크립트 | 어디서 |
|---|---|---|
| 배경음악·실사 효과음 | `sa3_batch.py sa3_jobs.json 출력폴더` (Stable Audio 3 Medium, 8스텝, 시드 고정) | GPU 컴퓨터의 stable-audio-3 가상환경 |
| 레트로 효과음 | `sfx.py 출력폴더` (파형·높이 변화·포락선 레시피, 모델 없음) | 아무 데서나 (numpy) |
| 게임에 넣기 | `audio_prep.py bgm\|sfx 입력.wav 출력.ogg` | soundfile(libsndfile, OGG Vorbis 쓰기) + ffmpeg |
| 그림 | `zimage.py art_jobs.json 출력폴더` (Z-Image Turbo, ComfyUI API 127.0.0.1:8188) | ComfyUI가 도는 GPU 컴퓨터로 터널 |
| 유닛 스프라이트(시험) | `sprites.py sprite_jobs.json 출력폴더` | 위와 같음 |

- 배경음악: 끝 2초를 처음 2초에 등전력으로 겹쳐 끊김 없이 반복되게 하고, loudnorm(-16 LUFS, 최대 -1.5 dBTP) 뒤 OGG Vorbis 약 100kbps.
- 효과음: 앞뒤 무음을 자르고 최대 -1 dB로 맞춘다.
- 그림: 생성 그림의 도트 한 칸(약 8px)에 맞춰 BOX로 줄이고 그림마다 32색(옥트리 + k-평균, 디더 없음). 게임 팔레트(DawnBringer 16)로 억지로 맞추면 얼룩지고 보라가 사라진다.
- 스프라이트: 자홍 단색 배경으로 그려 가장자리부터 지우고(자홍 계열 그림자도), 발을 칸 바닥에 맞춰 32px로 줄인 뒤 15색 + 어두운 테두리, 두 번째 프레임은 몸통을 1px 내린다. 16px로 줄이면 뭉개져 손으로 찍은 도트보다 못하다.
