# 에셋 만들기

게임의 소리·그림을 다시 만드는 스크립트. 생성 모델은 출력물을 공개 배포할 수 있는 것만 쓴다 (`love/assets/CREDITS.md`).

| 무엇 | 스크립트 | 어디서 |
|---|---|---|
| 배경음악·실사 효과음 | `sa3_batch.py sa3_jobs.json 출력폴더` (Stable Audio 3 Medium, 8스텝, 시드 고정) | GPU 컴퓨터의 stable-audio-3 가상환경 |
| 레트로 효과음 | `sfx.py 출력폴더` (파형·높이 변화·포락선 레시피, 모델 없음) | 아무 데서나 (numpy) |
| 소리 게임에 넣기 | `audio_prep.py bgm\|sfx 입력.wav 출력.ogg` | soundfile(libsndfile, OGG Vorbis 쓰기) + ffmpeg |
| 배경음악 늘리기 | `sa3_long.py sa3_long_jobs.json 원본폴더 출력폴더`: 90초 원본의 앞 80초는 두고 200초까지 같은 지시문으로 이어 만든다(inpaint, 곡마다 시드 2개). `bgm_loop.py 늘린폴더 출력폴더`: 박자 자리에서 4박 배수로 반복 구간을 잡고(앞뒤 2초 멜·크로마·음량이 가장 닮은 곳), 끝 0.2초를 반복 시작 직전 소리로 바꿔 잇는다. 이은 자리 튐·앞뒤 템포 차이로 시드를 고른다(타이틀은 느린 도입부 탓에 템포를 잘못 재 시드 1을 직접 골랐다). 전투·정예·보스·준비·평화·타이틀 11곡이 110~185초 반복 | 생성은 GPU 컴퓨터, 반복 찾기는 librosa |
| 그림 주문서 | `make_jobs.py` → `assets.json` (유닛·초상·아이콘·UI 틀·일러스트, 묘사·시드·크기·색 수) | 아무 데서나 |
| 그림 그리기·처리 | `gen_all.py assets.json 생성폴더 [--kind 종류] [--only 이름,이름] [--skip-gen]` (Z-Image Turbo, ComfyUI API 127.0.0.1:8188) | ComfyUI가 도는 GPU 컴퓨터로 터널 |
| 고르기 | `sheet.py assets.json 생성폴더 종류 비교표.png [배율] [한 줄 장수]` → 고른 시드를 `picks.json`에 | 아무 데서나 |
| 그림 게임에 넣기 | `install.py assets.json 생성폴더 picks.json love/assets` | 아무 데서나 |
| 구역 배경 | `backgrounds.py bg_jobs.json 출력폴더` → 고른 것을 `love/assets/bg/zone0..3.png`로 | ComfyUI 터널 |
| 상점 카드 그림 | `card_batch.py [유닛,유닛] [C11,C12,C13]` (Z-Image 새로 그리기 + 유닛 원본 img2img, 후보는 `~/broken-build-media/card-pilot`) → 고른 것을 `card_picks.json`에, `cards.py`가 86×80·40색으로 `love/assets/cards`에 | ComfyUI 터널 |
| 공격·걷기 동작 | `wan_motion.py 출력폴더 motion_jobs/jobsN.json` (Wan 2.2 I2V, 첫·끝 프레임 = 유닛 원본) → `wan_contact.py`로 프레임 번호 대조표 → 고른 번호를 `motion_build.py` PICKS에 → `motion_build.py [유닛]`이 `wan_frames.py`(자홍 지우기·몸 키 비율·첫 프레임 팔레트)와 `wan_pick.py`(16장·hit 프레임)로 `love/assets/atk/<id>.png`+`meta.lua` | ComfyUI 터널 |
| 이야기 그림 | `story_jobs.json`(리안·바르도 초상, 장소 그림 10장 640×360) → `gen_all.py`·`sheet.py`·`install.py`. 장소 그림에는 주요 인물을 그리지 않는다 | ComfyUI 터널 |
| 초상 그림체 맞추기 | `portrait_redraw_jobs.json` → `gen_all.py`: 사령관 9명을 바르도 그림체(만화 캐릭터풍 세미도트, 카툰의 신체 왜곡·스티커 질감도 실사도 아님)로 새로 그렸다. `portrait_b` 지시문(고전 JRPG 초상·깔끔한 외곽선·셀 명암·자연스러운 비율)이 기본 지시문보다 바르도에 가까웠다. 원본 img2img는 SD 비율이 남거나(0.55·0.7) 실사로 가서 쓰지 않았다. 'drill instructor'는 군대 교관 모자를 같이 그려서 교관은 'army trainer … bareheaded'로 적었다 | ComfyUI 터널 |
| 장면용 큰 초상 | `busts.py 생성폴더 picks.json love/assets [이름,…]`: 고른 초상 원본의 바탕을 지우고(위쪽 가장자리에서 시작해 이웃 칸과 색이 거의 같은 칸으로만 번진다. 바탕색 거리만 보면 어두운 옷·후드가 같이 지워진다) 128칸으로 줄여 외톨이 칸을 지우고 어두운 테두리를 둘러 128px로 → `love/assets/busts`. 작은 초상과 같은 원본이라 장면 속 인물이 같은 사람이다 | 아무 데서나 |
| 장면 표정 | `faces.py 생성폴더 picks.json faces.json [이름,…] [시드 수]`: 고른 초상 원본에서 얼굴 타원(`faces.json`, 얼굴이 둘이면 타원 둘)만 Z-Image Turbo로 다시 그린다(denoise 0.85, 타원 안 색 평균·편차를 원본에 맞춤, 타원 밖은 원본) → `face/<이름>_<표정>_<시드>.png`. 고른 시드는 `picks.json`의 `"<이름>@<표정>"`, `busts.py`가 `busts/<이름>_<표정>.png`로 만든다(바탕 범위는 원본에서 잰 것, 얼굴 타원 밖은 기본 큰 초상의 칸 그대로). 장면 대사의 `face`로 고른다. 눈을 감는 표정은 원본의 뜬 눈이 반투명하게 남아 쓰지 않는다 | ComfyUI 터널 |
| 판 밖 성장 그림 | `progression_install.py ~/broken-build-media love/assets`: 고른 것은 `progression_picks.json`(호칭 초상 9명×6단계·사건 인물 18·사건 그림 17·지역 지도 3·이동 배경 3·유물 25). 호칭 초상은 작은 초상·큰 초상·표정을 만든다. 호칭 초상은 얼굴 타원을 원본 초상에서 가져왔으므로 표정은 다시 그리지 않고, 이미 고른 표정 그림(`face/`)의 얼굴 타원을 호칭 초상 원본에 붙인다. 바탕 지우기가 수염·머리칼까지 번지는 초상은 `cut`에 좁은 `step`·`far`를 적는다. 지도는 지도 창(592×268을 1.5배로 그림)에 1:1이 되게 888×402로 줄인다 | 아무 데서나 |
| 효과 | `pfx_export.py 묶음/이름 ...` (PixelFX를 `~/broken-build-media/pixelfx`에 clone, node로 시트 렌더) → `love/assets/fx/<이름>.png`+`meta.lua` | node |

- 배경음악: 끝 2초를 처음 2초에 등전력으로 겹쳐 끊김 없이 반복되게 하고, loudnorm(-16 LUFS, 최대 -1.5 dBTP) 뒤 OGG Vorbis 약 100kbps. OGG는 조각으로 쓴다(2분쯤 되는 곡을 한 번에 쓰면 libsndfile이 죽는다).
- 이야기 곡(story·story_dark·ending·defeat, 2026-12-15): 시드 둘씩 만들어 1초 단위 소리 크기로 골랐다(처음과 끝 크기가 비슷한 쪽). 끝에서 잦아드는 꼬리(중앙값 −8dB 아래)를 잘라 반복 이음매가 꺼지지 않게 했다. 후보 wav는 `~/broken-build-media/story-audio`.
- 효과음: 앞뒤 무음을 자르고 최대 -1 dB로 맞춘 뒤, 400ms 순간 음량이 -14 LUFS를 넘으면 그만큼 낮춘다(`CAP`). 최대값만 맞추면 꽉 찬 레트로 파형이 음악보다 10dB 넘게 커진다.
- 그림은 세미도트로 그린다. 게임 화면은 960×540이고 모두 1:1이다. 유닛은 `make_jobs.py`의 48px 기준 숫자(칸·몸 키·색 수)를 1.5배로 해서 72px(큰 적 84~120)로 줄인다. 공격·걷기 시트도 몸 키를 따라 커진다(사람 몸 키 60 = 칸 120×90). 생성 그림을 BOX로 줄이고 그림마다 옥트리 + k-평균으로 색을 줄인다(디더 없음). 게임 팔레트(DawnBringer 16)로 억지로 맞추면 얼룩지고 보라가 사라진다.
  - 유닛: 자홍(#FF00FF) 단색 배경으로 그려 지우고, 발을 칸 바닥에 맞춰 48px(큰 적 56·64·80, 소환수 40, 작은 적 32)로 줄인 뒤 24색 + 어두운 테두리, 두 번째 프레임은 몸통을 1px 내린다.
  - 아이콘 32px(20색), 화면에 따라 `@16`(12색)·`@64`(28색)을 원본에서 따로 만든다. 초상 64px, UI 틀은 정해진 크기(9분할·3분할로 늘려 쓴다), 일러스트 320×180(타이틀 640×360) 64색.
- 자홍 배경 지우기(`sprites.key_out`): 가장자리에서 채워 지우고 밝은 자홍을 더 지운다. 유닛·UI 틀은 색상 285~335°·채도 0.35·명도 0.45 이상(갇힌 자홍, 어두운 자홍 번짐)도 지우고, 유닛은 몸 아래 15%의 자홍 그림자까지 지운다. 아이콘에는 쓰지 않는다 — 분홍 하트·주사위처럼 그림 자체가 분홍인 것이 있다.
- 첫 시드가 나쁘면 `make_jobs.py`에서 묘사를 고치고 시드를 더해(`+5000`) `--only`로 그 이름만 다시 그린다. 아이콘은 밝은 색·바탕 판 없는 v2 프롬프트(`style: v2`)를 쓴다.
- 프롬프트에 사람을 떠올리는 말(군대·전투·'캐릭터 없음')을 넣으면 배경에 작은 병사를 그려 넣는다. 현대 복장으로 나오는 것(교관·도박꾼·거울)은 '중세 판타지'를 묘사에 넣는다.

- 확장 유닛(2026-12-14)은 이렇게 넣었다.
  - `assets.json`에는 `make_jobs.py`에 없는 손 수정(기존 유닛 몸 키 `h`, 물약·회수기 아이콘)이 있다. 그래서 새 항목만 뒤에 붙였다.
  - 비교표·설치는 새 항목만 담은 주문서로 돌렸다. `install.py`는 넘겨준 주문서로 `units/meta.lua`를 새로 쓰므로, 그 뒤에 전체 주문서의 몸 키로 `meta.lua`를 다시 만들었다.
  - 카드는 예전에 고른 33장 가운데 32장이 C(새로 그리기)여서 C11~13만 그렸다. `cards.py`에도 새 유닛만 담은 목록을 넘겼다.
  - 공격 동작은 `motion_jobs/jobs8.json`(wan5)이다. 맞히는 프레임 하나만 눈으로 골라 `motion_build.py`의 `XHIT`에 적으면, `spread`가 앞 9장과 뒤 7장을 고르게 나눈다.
  - 맞히는 프레임을 첫 프레임과의 차이나 오른쪽 끝으로 자동으로 찾아 보면, 손으로 고른 것과 ±4 안에서 33편 중 10편만 맞았다.
- 아이콘이 자홍 바탕 위에서 물건 자체가 자홍으로 칠해져 나오면(도끼·리본·발자국), 색을 묘사에 적어 다시 그린다(`make_jobs.py` XIREDO).
