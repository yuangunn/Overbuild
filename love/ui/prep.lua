-- 원정 화면: 준비(상점·보드·대기석·끌어 놓기·설명창·시너지·증강체·아이템)와 창(사령관·증강체·전리품·갈림길·상인·휴식·사건·결과·원정 끝),
-- 전투(ui/arena.lua). src/ui/app.ts의 runScreen·modal·act·끌어 놓기를 옮겼다. 규칙은 전부 core/run.lua를 부른다.
-- 화면 640×360: 위 띠 26 · 가운데 보드(칸 46) · 왼쪽 시너지 · 오른쪽 증강체·아이템 · 아래 대기석 8칸 · 상점.
local lg = love.graphics
local G = require 'ui.gfx'
local K = require 'ui.kit'
local UI = require 'ui.ui'
local Tip = require 'ui.tip'
local Spr = require 'ui.sprites'
local Sound = require 'ui.sound'
local Arena = require 'ui.arena'
local R = require 'core.run'
local Meta = require 'core.meta'
-- 전투력·예상 승률 (확장, core/power.lua): 지금 판(cur)과 갈림길 문마다(doors). 상태 서명이 바뀔 때만 다시 재고, 모의전은 프레임마다 한 판씩.
-- 이 파일은 루아 지역 변수 한도(200)에 닿아 있어 한 표에 모은다
local POWER = { lib = require('core.extra').on and require 'core.power' or nil, cur = { sig = nil, job = nil }, doors = { sig = nil, list = {} },
  C = { up = '#6daa2c', even = '#dad45e', down = '#d04648' } }
local Profile = require 'ui.profile'
local Hints = require 'ui.hints'
local U = require 'core.data.units'
local A = require 'core.data.augments'
local I = require 'core.data.items'
local T = require 'core.data.traits'
local EN = require 'core.data.enemies'
local C = require 'core.data.commanders'
local H = require 'core.data.heat'
local Story = require 'core.story'
local Scenes = require 'core.data.scenes'
local EV = require 'core.data.events'
local floor, min, max, sin = math.floor, math.min, math.max, math.sin

local P = {}
local VW, VH = 960, 540
local MW, MH = 640, 360         -- 선택 창은 640×360으로 짜서 1.5배로 화면 전체에 깐다 (도트가 화소 3칸에 딱 맞음)
local MX, MY, MS = 0, 0, 1.5
local SM = 8                    -- 창 안 작은 글자 (1.5배 틀 안에서 화면 12px)
local TXT, DIM, GOLD, GOOD, BAD, SKY = '#deeed6', '#8595a1', '#dad45e', '#6daa2c', '#d04648', '#6dc2ca'
local RAR_C = Tip.RAR_C
local COST_C = { '#9badb7', '#6abe30', '#5fcde4', '#d77bba', '#fbf236' } -- 상점 확률 칩: 1~5골드 (TFT 관례 회색·초록·파랑·보라·금)
local stars = Tip.stars
local cardName, eventOpen

-- 배치: 배경 장면이 화면 전체이고 UI는 가장자리 그라데이션 위에 띄운다 (상자 없음)
local TOP = 26
local PW, PH = 84, 64                 -- 판 칸 (가로·세로)
local BX, BY = 214, 46                -- 아군 칸 왼쪽 위 (3열 × 4행)
local EX = 600                        -- 적 칸 (전투 화면처럼 오른쪽)
-- 육각 판 (전투 칸과 같은 모양, core/battle.lua): 평평한 위 육각, 너비 HW·높이(줄 간격) HR·열 간격 HC. 예전 네모 판(3×PW · 4×PH) 자리 가운데에 놓는다.
-- 두 진영 모두 가운데 열이 반 칸 아래 (전투 칸의 홀수 열)
local HW, HR = 69, 56
local HC = HW * 3 / 4
local HBX = (3 * PW - (2 * HC + HW)) / 2 + HW / 2 -- 판 왼쪽 끝 → 0열 가운데
local HBY = BY + (4 * PH - 4.5 * HR) / 2 + HR / 2 -- 0줄 가운데
local MID_X, MID_W = BX + 3 * PW + 6, EX - BX - 3 * PW - 12 -- 판 사이: 웨이브 설명
local BENCH_X, BENCH_FEET, BENCH_STEP = 216, 384, 72 -- 대기석 발판 8개 (발밑 y)
local SHOP_Y = 408                    -- 상점 카드 (100×128)
local SHOP_L, SHOP_R = 184, 752       -- 상점 카드가 놓이는 가로 범위
local RIGHT_X = 756                   -- 오른쪽 아래 묶음: 골드·배속·전투 시작
local FIELD = { x = 0, y = 40, w = 960, h = 470, s = 96 } -- 전투 화면

-- 상태
local meta, run, battle, arena, battleSyn
local recipeOpen, recipeModal -- 조합표 창 (아래 recipeModal에서 그린다)
local peek = false -- 선택지(보상·증강체·갈림길 등)를 잠깐 숨기고 판을 본다
-- 찜 (TFT 팀 플래너처럼): 원정마다 유닛 틀 최대 5개. 상점에 뜨면 표시, 그때 새로고침은 한 번 묻는다
local WANT_MAX = 5
local confirmReroll = false
local function wants(s, id) for _, w in ipairs(s.want or {}) do if w == id then return true end end return false end
local function toggleWant(s, id)
  s.want = s.want or {}
  for i, w in ipairs(s.want) do if w == id then table.remove(s.want, i); return '찜 해제: ' .. U.UNIT[id].name end end
  if #s.want >= WANT_MAX then return '찜은 ' .. WANT_MAX .. '명까지' end
  s.want[#s.want + 1] = id
  return '찜: ' .. U.UNIT[id].name
end
local function wantInShop(s) for _, id in ipairs(s.shop) do if id and wants(s, id) then return true end end return false end
local sand -- 샌드박스 판 (타이틀에 다녀와도 그대로)
local brush, bStar, bAff, palTab, palScroll = nil, 1, '', 'ally', 0 -- 샌드박스 붓 { k = 'unit'|'item'|'erase', id } · 별 · 적 접두사 · 팔레트 탭
local sel = {}
local press, drag
local showSummary, earned, rankUp = false, 0, nil -- rankUp = { 사령관, 레벨 전, 후 }
local hallOut -- 원정 끝에 전당에 남긴 결과 (core/hall.lua settle)
local picking               -- { key, t, apply }
local cuts = {}             -- 공명·인연 컷인 차례 { r | bond, isNew, t, dur, talk }
local TALK0, TALK = 0.7, 2.0 -- 인연 대화: 첫 줄이 나오는 때, 한 줄 길이(초)
local anims, ghosts, synUp = {}, {}, {}
local tokPos = {}           -- 유닛 id → 지난 프레임 화면 위치 (승급 연출)
local clock = 0
local flipAt = -10 -- 상점 새로고침으로 카드가 뒤집히기 시작한 때 (clock)
local drawnModal, drawnBattle = 'none', false -- 지난 프레임에 그린 창 종류·전투 여부 (영역이 그 화면 것)

-- ── 그림 도우미
local imgs = {}
local function image(p)
  if imgs[p] == nil then
    imgs[p] = love.filesystem.getInfo(p) and lg.newImage(p) or false
    if imgs[p] then imgs[p]:setFilter('nearest', 'nearest') end
  end
  return imgs[p] or nil
end
local function zoneOf(s)
  local boss = s.wave.kind == 'boss'
  for _, sp in ipairs(s.wave.spawns) do if EN.ENEMIES[sp.tpl] and EN.ENEMIES[sp.tpl].boss then boss = true end end
  return boss and 3 or s.round <= 5 and 0 or s.round <= 10 and 1 or 2
end
local function bgmOf(s, zone)
  if zone == 3 then return 'boss' end
  if s.wave.kind == 'elite' then return 'elite' end
  return ({ [0] = 'battle_forest', 'battle_ruins', 'battle_abyss' })[zone]
end
local function frameOf(id) return floor(clock * 2.2 + id * 0.37) % 2 end
-- 유닛 그림은 72px(큰 적 84~120)로 만들어 1:1로 그린다
local function sprSize(id) local c = Spr.cell(id); return c > 16 and c or 64 end -- 16px 도트(나만의 영웅 외형)는 4배
local function white(a) lg.setColor(1, 1, 1, a or 1) end
local function txt(s, x, y, col, o) return G.txt(s, x, y, 12, col or TXT, 1, o) end
local function ltxt(s, x, y, col, bold) return G.txt(s, x, y, 12, col or TXT, 1, { align = 'left', bold = bold ~= false }) end

-- ── 창 종류 (app.ts modal과 같은 순서)
local shopPeek -- 아래 modalKind 뒤에 정의 (상인 창에서 '가방·판 보기' 중)
-- 사령관 한마디 (core/data/scenes.lua LINES): 원정 시작·정예·보스·승패·★3 완성 때 3초 동안 말풍선
local bubble
local pendingScenes -- 이번 원정에서 끝낸 장의 장면 (끝 화면에서 다음으로 넘어갈 때 보인다)
local function say(kind, chance)
  local L = run and run.cmd and Scenes.LINES[run.cmd]
  if not (L and L[kind]) or (chance and love.math.random() > chance) then return end
  bubble = { text = L[kind][love.math.random(#L[kind])], t = 3.2 }
end
-- 배속은 이야기에서 열린 것만 (2배속 서장). 예전 저장에 남은 배속이 잠겨 있으면 1배속
local function canSpeed(v) return v == 1 or (v == 2 and Story.feat(meta, 'speed2')) end -- 전투가 60초까지라 2배속이 끝 (예전 4배속 저장값은 1배속으로)
local function curSpeed() return canSpeed(meta.speed) and meta.speed or 1 end
-- 오버빌드 표시: 위로 쌓인 꺾쇠 n개 (금 → 주황 → 빨강)
local function overIcon(cx, cy, n, a)
  for k = 1, math.min(n, 5) do
    local y = cy + 6 - (k - 1) * 4
    G.color(k >= 4 and '#ff4040' or (k >= 2 and '#ff9d3c' or GOLD), a or 1)
    lg.polygon('fill', cx - 6, y + 2, cx - 6, y, cx, y - 4, cx + 6, y, cx + 6, y + 2, cx, y - 2)
  end
end
-- 말풍선: (x, y)에 왼쪽 위로 꼬리 (left면 왼쪽 가운데로 꼬리). 나타날 때·사라질 때 잠깐 흐려진다
local function drawBubble(x, y, left)
  if not bubble then return end
  local a = math.max(0, math.min(1, bubble.t / 0.3, (3.2 - bubble.t) / 0.15))
  local w = G.tw(bubble.text, true) + 16
  G.color('#deeed6', 0.95 * a); lg.rectangle('fill', x, y, w, 20)
  if left then lg.polygon('fill', x, y + 5, x, y + 15, x - 6, y + 10) else lg.polygon('fill', x + 6, y, x + 16, y, x + 4, y - 8) end
  G.color('#442434', a); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, 19)
  G.txt(bubble.text, x + 8, y + 10, 12, '#442434', a, { align = 'left', stroke = false })
end
local function modalKind(s)
  if battle or not s then return nil end
  if showSummary and s.last then return 'summary' end
  if s.over then return 'end' end
  local q = s.queue[1]
  if q == 'commander' then return 'cmd' end
  if q == 'path' then return 'path' end
  if q == 'room' then return 'room' end
  if R.isAugQ(q) then return 'aug' end
  if q == 'reward' then return 'reward' end
end
P.modalKind = function() return modalKind(run) end
P.busy = function() return picking ~= nil end
P.cutting = function() return #cuts > 0 end

eventOpen = function() return modalKind(run) == 'room' and run.room and run.room.kind == 'event' end

local function prepBgm()
  if run.over == 'win' and not run.endless then Sound.bgm('victory'); return end -- 원정 성공: 승리 곡 (victory·victory_b 중 하나)
  if run.over then Sound.bgm('defeat'); return end -- 원정 실패·무한 원정 끝
  local k = run.room and run.room.kind
  Sound.bgm((k and R.includes(R.PEACE, k) and #run.wave.spawns == 0) and 'peace' or 'prep')
end

-- ── 시작
-- P.noSave: 자동 진행·검사는 진짜 저장을 읽거나 쓰지 않는다
-- seed: 시드(없으면 무작위), s: 미리 만든 원정(일일 도전 등)
function P.start(seed, s)
  -- 확장: 새 원정은 출정 준비(사령관·덱·테마)를 거친다. 자동 진행·검사(noSave)는 예전 흐름
  if not s and not P.noSave and require('core.extra').on then
    local Scene = require 'ui.scene'
    local function muster() Game = require 'ui.muster'; Game.enter(seed) end
    if Story.on(Profile.get()) and not Scene.seen('prologue') then Scene.play('prologue', muster) else muster() end
    return
  end
  if not meta then
    if P.noSave then meta = Meta.default(); meta.chapter = nil else meta = Profile.get() end -- 자동 진행·검사는 이야기 잠금 없이
  end
  run = s or R.newRun(meta, seed)
  bubble, pendingScenes = nil, nil
  if run.round == 1 and #run.units == 0 then say('start') end
  battle, arena, sel, showSummary, picking, cuts = nil, nil, {}, false, nil, {}
  anims, ghosts, synUp = {}, {}, {}
  UI.toasts = {}
  prepBgm()
end
function P.state() return run, meta, battle end
-- 샌드박스: 유닛·적·아이템·증강체를 마음대로 놓고 싸워 본다 (지운 영웅·없어진 적·증강체는 걸러 낸다)
-- useHero: 이 영웅을 붓으로 들고 시작 (나만의 영웅 화면의 '샌드박스에서 쓰기')
function P.startSandbox(useHero)
  meta = meta or (P.noSave and Meta.default() or Profile.get())
  require('ui.heroes').register()
  local s = sand or R.newSandbox()
  local units, spawns, augs = {}, {}, {}
  for _, u in ipairs(s.units) do if U.UNIT[u.tpl] and u.pos ~= nil then units[#units + 1] = u end end
  for _, x in ipairs(s.wave.spawns) do if R.tplOf(x.tpl) then spawns[#spawns + 1] = x end end
  for _, id in ipairs(s.augments) do if A.AUG[id] then augs[#augs + 1] = id end end
  s.units, s.wave.spawns, s.augments, s.queue, s.over = units, spawns, augs, {}, nil
  P.start(nil, s)
  brush = nil
  if useHero and U.UNIT[useHero] then brush, palTab = { k = 'unit', id = useHero }, 'hero' end
end

-- ── 연출: 행동 전후를 견줘 승급·등장·시너지 상승을 보여 준다
local function snapshot()
  local units, syn = {}, {}
  for _, u in ipairs(run.units) do units[u.id] = { star = u.star, tpl = u.tpl, pos = tokPos[u.id] } end
  for _, s in ipairs(R.synergies(run)) do syn[s.id] = s.tier end
  return { units = units, syn = syn }
end
local function animateDiff(before)
  local now = {}
  for _, u in ipairs(run.units) do now[u.id] = u end
  local gone = {}
  for id, v in pairs(before.units) do if not now[id] then gone[#gone + 1] = v end end
  local merged = false
  for id, u in pairs(now) do
    local old = before.units[id]
    local fed = {}
    for _, g in ipairs(gone) do if g.tpl == u.tpl and g.star < u.star then fed[#fed + 1] = g end end
    if (old and u.star > old.star) or (not old and #fed > 0) then
      anims[id] = { k = 'merge', t = 0 }
      if u.star >= 3 then say('star3') end
      for _, g in ipairs(fed) do if g.pos then ghosts[#ghosts + 1] = { tpl = g.tpl, x = g.pos[1], y = g.pos[2], to = id, t = 0 } end end
      merged = true
    elseif not old then anims[id] = { k = 'appear', t = 0 } end
  end
  if merged then Sound.sfx('merge') end
  for _, s in ipairs(R.synergies(run)) do if s.tier > (before.syn[s.id] or 0) then synUp[s.id] = 0 end end
end

-- 숨은 아이템을 처음 손에 넣으면 도감에 기록
local function discover(ids)
  for _, id in ipairs(ids) do
    if I.ITEM[id] and I.ITEM[id].tier and not R.includes(meta.seen, id) then
      meta.seen[#meta.seen + 1] = id
      UI.toast('새로 발견! ' .. I.ITEM[id].name, true, id)
    end
  end
end
local function celebrate(fresh)
  for _, id in ipairs(fresh or {}) do
    local isNew = not R.includes(meta.found, id)
    if isNew then meta.found[#meta.found + 1] = id; run.stats.fresh = run.stats.fresh + 1 end
    cuts[#cuts + 1] = { r = Tip.resOf(id), isNew = isNew, t = 0 }
    Sound.sfx('augment')
  end
end

-- 숨은 인연: 이번 원정에서 처음 켜지면 컷인, 처음 찾은 것이면 진행 데이터에 남긴다
local function bondCheck()
  if run.sandbox then return end
  for _, bd in ipairs(R.activeBonds(run)) do
    run.bondsSeen = run.bondsSeen or {}
    if not R.includes(run.bondsSeen, bd.id) then
      run.bondsSeen[#run.bondsSeen + 1] = bd.id
      meta.bonds = meta.bonds or {}
      local isNew = not R.includes(meta.bonds, bd.id)
      if isNew then meta.bonds[#meta.bonds + 1] = bd.id; if not P.noSave then Profile.save() end end
      local talk = isNew and bd.talk or nil -- 처음 찾은 인연: 두 유닛의 짧은 대화
      cuts[#cuts + 1] = { bond = bd, isNew = isNew, t = 0, talk = talk, dur = talk and TALK0 + TALK * #talk + 0.6 or 3.4 }
      Sound.sfx('augment')
    end
  end
end

local Save = require 'ui.save'
-- 원정 이어하기: 바뀔 때마다 쓰고 끝나면 지운다 (샌드박스·검사·전투 중은 쓰지 않는다)
local function saveRun()
  if P.noSave or run.sandbox or battle then return end
  if run.over then Save.clearRun() else Save.saveRun(run) end
end

local function after(before)
  bondCheck()
  saveRun()
  for _, n in ipairs(run.notes) do
    UI.toast(n)
    if n:find('지휘 레벨') then Sound.sfx('levelup') end
  end
  run.notes = {}
  if before then animateDiff(before) end
  if not battle then prepBgm() end
end
local function err(e) if e then UI.toast(e); Sound.sfx('click') end return e end

-- ── 전투
local function startBattle()
  if run and run.sandbox and not battle and #run.wave.spawns == 0 then UI.toast('적을 한 명 이상 놓으세요'); return end
  if not run or battle or run.over or #run.queue > 0 or #R.boardOf(run) == 0 or #run.wave.spawns == 0 then return end
  battle = R.buildBattle(run)
  sel = {}
  local zone = zoneOf(run)
  local res = {}
  for _, x in ipairs(R.activeRes(run)) do res[#res + 1] = { id = x.id, name = x.name, ids = { x.pair[1], x.pair[2], x.id } } end
  battleSyn = R.synergies(run)
  if run.wave.kind == 'elite' then say('elite') elseif run.wave.kind == 'boss' then say('boss') end
  arena = Arena.new(battle, { zone = zone, res = res, x = FIELD.x, y = FIELD.y, w = FIELD.w, h = FIELD.h, s = FIELD.s,
    bg = image(('assets/bg/zone%d.png'):format(zone)), sfx = function(n) if not P.quiet then Sound.sfx(n) end end })
  Sound.bgm(bgmOf(run, zone))
end
-- 원정이 끝났을 때: 별조각 정산 · 전당 기록 · 이야기 장 넘김 · 저장
local function settleRun()
  UI.toasts = {} -- 원정 끝 화면에는 전투 중 알림(오버빌드 등)을 남기지 않는다
  local lv0 = meta.cmds and run.cmd and Meta.cmdLevel(meta, run.cmd)
  earned = Meta.settle(meta, run)
  hallOut = require('core.extra').on and require('core.hall').settle(meta, run, os.date('%Y-%m-%d')) or nil -- 되찾은 기록의 별조각은 여기서 더한다
  if hallOut then earned = earned + hallOut.restored * require('core.hall').RESTORE_SHARDS end
  rankUp = nil
  local done, n = Story.advance(meta, run, H.heatOf(run.heat)) -- 이번 장의 목표를 이뤘으면 다음 장으로
  if done then
    UI.toast(done.name .. ' 완료 — ' .. Story.unlockText(n), true)
    pendingScenes = { 'ch' .. (n - 1) }
    if n == Story.LAST then pendingScenes[2] = 'ending' end
  end
  if lv0 then -- 사령관 레벨: 새로 열린 것을 알리고, 호칭이 오르면 승급 장면 (docs/PROGRESSION.md)
    local RK = require 'core.data.ranks'
    local lv1 = Meta.cmdLevel(meta, run.cmd)
    rankUp = { run.cmd, lv0, lv1 }
    for l = lv0 + 1, lv1 do
      for t, at in ipairs(RK.SKILL_LV) do if at == l then UI.toast('스킬 ' .. t .. '단계', true) end end
      for i, at in ipairs(RK.RELIC_LV) do if at == l then UI.toast('유물 칸 ' .. i, true) end end
    end
    local t0, t1 = RK.tier(lv0), RK.tier(lv1)
    if t1 > t0 then
      pendingScenes = pendingScenes or {}
      local who = run.cmd
      pendingScenes[#pendingScenes + 1] = { bg = 'scene_tower', music = false, rank = { who, t1 },
        lines = { { who, RK.RANKUP[who][t1 - 1], face = 'smile' }, { who, '— ' .. RK.TITLES[who][t1] } } }
    end
  end
  if not P.noSave then Profile.save() end
end
P.settleRun = settleRun -- 화면 찍기 검사가 끝 화면을 실제 정산으로 만든다
local function finishBattle()
  if run.sandbox then run.last = R.summarize(run, battle) else R.endBattle(run, battle) end -- 샌드박스는 생명·라운드가 그대로
  battle, arena = nil, nil
  if not run.sandbox then
    if run.over == 'win' then say('win') elseif run.last and run.last.win then say('win', 0.4) else say('lose') end
  end
  showSummary = true
  if run.over then settleRun() end
  after()
end

-- ── 행동
-- 샌드박스 붓: a = 'cell'(아군 칸) · 'unit'(아군 유닛 id) · 'ecell'(적 칸)
local function sandClick(a, v)
  local s = run
  local side, cell = a == 'ecell' and 1 or 0, v
  if a == 'unit' then
    local u = R.unitById(s, v)
    if not u or u.pos == nil then return end
    cell = u.pos
  end
  local b, e = brush, nil
  if b.k == 'erase' then R.sandErase(s, side, cell)
  elseif b.k == 'item' then
    local u
    if side == 0 then for _, x in ipairs(s.units) do if x.pos == cell then u = x end end end
    if not u then e = '아이템은 아군 유닛에게만 줄 수 있습니다'
    else
      local items = {}
      for k, x in ipairs(u.items) do items[k] = x end
      items[#items + 1] = b.id
      local nx = I.combine(items)
      if #nx > 3 then e = '아이템은 유닛당 3개까지 (지우개로 비우기)' else u.items = nx end
    end
  elseif side == 1 then R.sandEnemy(s, b.id, cell, bStar, bAff ~= '' and bAff or nil)
  elseif U.UNIT[b.id] then R.sandAlly(s, b.id, cell, bStar)
  else e = '적 유닛은 오른쪽(적 진영)에만 놓을 수 있습니다' end
  if e then UI.toast(e); Sound.sfx('click') else Sound.sfx('place') end
end

local function swapWith(a, b)
  if a == b then return nil end
  local ua, ub = R.unitById(run, a), R.unitById(run, b)
  if not ua or not ub then return nil end
  if ub.pos ~= nil then return R.move(run, a, ub.pos) end
  if ua.pos ~= nil then return R.move(run, b, ua.pos) end
  return nil
end
local function sellUnit(id)
  local v = R.sell(run, id)
  if v > 0 then UI.toast('+' .. v .. ' 골드', false, 'coin'); Sound.sfx('sell') end
  sel = {}
end

local function choose(key, apply)
  if picking then return end
  picking = { key = key, t = 0, apply = apply }
  Sound.sfx('click')
end

function P.act(r)
  if r.act == 'share' and run and run.daily then
    local names = {}
    for _, id in ipairs(run.augments) do names[#names + 1] = A.AUG[id].name end
    local res = run.over == 'win' and ('클리어 (생명 ' .. run.lives .. ')') or (run.round .. '라운드')
    love.system.setClipboardText(('오버빌드 일일 도전 %s · %s · %s%s · 최대 일격 %s'):format(run.daily, res, run.cmd and C.CMD[run.cmd].name or '',
      #names > 0 and (' · 증강체 ' .. table.concat(names, '/')) or '', Arena.fmt(run.stats.bestHit)))
    UI.toast('결과를 복사했습니다')
    Sound.sfx('click')
    return
  end
  local a, v = r.act, r.arg
  local s = run
  if not s then return end
  if pendingScenes and (a == 'new' or a == 'title' or a == 'store' or a == 'endless') then
    local list = pendingScenes
    pendingScenes = nil
    local Scene = require 'ui.scene'
    local function back() Game = P; P.act(r) end
    local function chain(i) if list[i] then Scene.play(list[i], function() chain(i + 1) end) else back() end end -- 장 장면·결말·승급 장면을 차례로
    chain(1)
    return
  end
  if a ~= 'reroll' and a ~= 'rerollNo' then confirmReroll = false end -- 다른 걸 하면 새로고침 확인은 닫힌다
  if a == 'opt' or a == 'optClose' then return Settings.act(r) end
  if a == 'hintOk' or a == 'hintOff' then Hints.act(r); Sound.sfx('click'); return end
  if a == 'settings' then Settings.open = true; Sound.sfx('click'); return end
  if a == 'speed' then if canSpeed(v) then meta.speed = v end; Sound.sfx('click'); return end
  if a == 'skip' then if arena then arena:skip() end return end
  if battle then return end
  if a == 'peek' then peek = true; Sound.sfx('click'); return end
  if a == 'overInfo' then Sound.sfx('click'); return end
  if a == 'peekOff' then peek = false; Sound.sfx('click'); return end
  -- 숨긴 선택지가 있는 동안은 보기만. 상인 창에서는 아이템 조합·장착만 된다
  if peek and modalKind(s) and not (shopPeek(s) and (a == 'item' or (a == 'unit' and sel.item))) then return end
  if s.sandbox and not modalKind(s) then
    if a == 'sRound' then R.sandRound(s, s.round + v); Sound.sfx('click'); return end
    if a == 'sWave' then R.sandWave(s, s.round); Sound.sfx('click'); return end
    if a == 'sClear' then if v == 1 then s.wave.spawns = {} else s.units = {} end Sound.sfx('click'); return end
    if a == 'sAug' then R.sandAug(s, v); Sound.sfx('click'); return end
    if a == 'sTab' then palTab, palScroll = v, 0; Sound.sfx('click'); return end
    if a == 'sStar' then bStar = v; Sound.sfx('click'); return end
    if a == 'sAff' then bAff = v; Sound.sfx('click'); return end
    if a == 'sErase' then brush = not (brush and brush.k == 'erase') and { k = 'erase' } or nil; Sound.sfx('click'); return end
    if a == 'sBrush' then brush = not (brush and brush.k == v[1] and brush.id == v[2]) and { k = v[1], id = v[2] } or nil; Sound.sfx('click'); return end
    if brush and (a == 'cell' or a == 'unit' or a == 'ecell') then return sandClick(a, v) end
  end
  local before = snapshot()
  if a == 'fight' then startBattle(); return
  elseif a == 'continue' then showSummary = false
  elseif a == 'endless' then R.goEndless(s); showSummary = false
  elseif a == 'recipe' then recipeOpen = not recipeOpen; Sound.sfx('click'); return
  elseif a == 'sortBench' then R.sortBench(s); Sound.sfx('place')
  elseif a == 'new' then P.start(); return
  elseif a == 'store' then Sound.sfx('click'); Game = require 'ui.store'; Game.enter(P); return
  elseif a == 'title' then if s.sandbox then sand = s end Sound.sfx('click'); Game = require 'ui.title'; Game.enter(); return
  elseif a == 'buy' then if not err(R.buy(s, v)) then Sound.sfx('coin') end
  elseif a == 'reroll' then
    if not confirmReroll and wantInShop(s) then confirmReroll = true; Sound.sfx('click')
    else confirmReroll = false; if not err(R.reroll(s)) then Sound.sfx('reroll'); flipAt = clock end end
  elseif a == 'rerollNo' then confirmReroll = false; Sound.sfx('click')
  elseif a == 'unwant' then UI.toast(toggleWant(s, v)); Sound.sfx('click')
  elseif a == 'buyXp' then if not err(R.buyXp(s)) then Sound.sfx('coin') end
  elseif a == 'useCmd' then if not err(R.useCmd(s)) then Sound.sfx('reroll') end
  elseif a == 'rerollOrigins' then if R.rerollOrigins(s) then Sound.sfx('reroll') end
  elseif a == 'leave' then R.leaveRoom(s); Sound.sfx('click')
  elseif a == 'sell' then if sel.unit then sellUnit(sel.unit) end
  elseif a == 'item' then
    if sel.item and sel.item ~= v and I.isBase(s.items[sel.item]) and I.isBase(s.items[v]) then -- 가방에서 기본 아이템 둘을 눌러 합치기
      if not err(R.combineBag(s, sel.item, v)) then Sound.sfx('levelup') end
      sel = {}
    else sel = sel.item == v and {} or { item = v }; Sound.sfx('click') end
  elseif a == 'unit' then
    if sel.item then
      if not err(R.equip(s, sel.item, v)) then Sound.sfx('place') end
      sel = {}
    elseif sel.unit and sel.unit ~= v then
      if not err(swapWith(sel.unit, v)) then Sound.sfx('place') end
      sel = {}
    else sel = sel.unit == v and {} or { unit = v }; Sound.sfx('click') end
  elseif a == 'cell' then
    if sel.unit then if not err(R.move(s, sel.unit, v)) then Sound.sfx('place') end end
    sel = {}
  elseif a == 'bench' then
    if sel.unit then if not err(R.move(s, sel.unit, nil)) then Sound.sfx('place') end end
    sel = {}
  elseif a == 'pickCmd' then return choose(r.key, function() R.pickCmd(s, v) end)
  elseif a == 'pickPath' then return choose(r.key, function() R.pickPath(s, v) end)
  elseif a == 'pickAug' then return choose(r.key, function() Sound.sfx('augment'); celebrate(R.pickAug(s, v)) end)
  elseif a == 'pickReward' then
    return choose(r.key, function()
      local rw = s.rewardChoices[v]
      R.pickReward(s, v)
      if rw and rw.kind == 'item' then discover(rw.ids) end
    end)
  elseif a == 'rerollAug' then R.rerollAugs(s); Sound.sfx('reroll')
  elseif a == 'buyOffer' then
    if not err(R.buyOffer(s, v)) then Sound.sfx('coin'); local f = s.newRes; s.newRes = {}; celebrate(f) end
  elseif a == 'leaveShop' then R.leaveShop(s); Sound.sfx('click')
  elseif a == 'rest' then if not err(R.rest(s, v)) then Sound.sfx('levelup') end
  elseif a == 'eventPick' then
    local n0 = #s.items
    local ev = EV.EVENT[s.room and s.room.event or '']
    local e, info = R.eventPick(s, v)
    if not err(e) then
      local got = {}
      for i = n0 + 1, #s.items do got[#got + 1] = s.items[i] end
      discover(got)
      Sound.sfx('click')
      -- 확장: 결과 컷씬 (core/data/evscenes.lua). 결과는 장면 대사가 말하므로 사건 알림은 빼고, 다른 알림은 장면이 끝난 뒤에 보인다
      local sc = info and require('core.extra').on and require('core.data.evscenes').build(s, info, ev)
      if sc then
        if s.notes[#s.notes] == info.msg then table.remove(s.notes) end
        after(before)
        before = nil
        require('ui.scene').play(sc, function() Game = P end)
      end
    end
  end
  after(before)
end

shopPeek = function(s) return peek and modalKind(s) == 'room' and s.room and s.room.kind == 'shop' end
local function drop(d, x, y)
  local t = UI.at(x, y, function(r) return r.drop end)
  local before = snapshot()
  local e
  if d[1] == 'item' then
    if t and t.drop == 'unit' then e = R.equip(run, d[2], t.arg); if not e then Sound.sfx('place') end
    elseif t and t.drop == 'item' and t.arg ~= d[2] then e = R.combineBag(run, d[2], t.arg); if not e then Sound.sfx('levelup') end
    elseif t and t.drop == 'forge' then -- 대장장이: 같은 등급의 다른 아이템으로
      local new = R.reforge(run, d[2])
      if new then Sound.sfx('levelup') else e = R.forgeKind(run.items[d[2]] or '') and '이번 라운드에 이미 벼렸습니다' or '다시 벼릴 수 없는 아이템입니다' end
    end
  elseif d[1] == 'over' then -- 오버빌드 주입: 골드를 내고 +1
    if t and t.drop == 'unit' then e = R.inject(run, t.arg); if not e then Sound.sfx('levelup') end end
  elseif d[1] == 'shop' then -- 상점 카드를 끌어 놓으면 사서 그 칸에 둔다 (셋이 모여 합쳐지면 합친 유닛은 그대로)
    if t and (t.drop == 'cell' or t.drop == 'bench' or t.drop == 'unit') then
      local tpl, last = run.shop[d[2]], run.nextId
      e = R.buy(run, d[2])
      if not e then
        Sound.sfx('coin')
        local nu
        for _, u in ipairs(run.units) do if u.tpl == tpl and u.star == 1 and u.id >= last then nu = u end end
        if nu then
          if t.drop == 'cell' then R.move(run, nu.id, t.arg)
          elseif t.drop == 'bench' then R.move(run, nu.id, nil)
          else swapWith(nu.id, t.arg) end
        end
      end
    end
  elseif t then
    if t.drop == 'sell' then sellUnit(d[2])
    elseif t.drop == 'unit' then e = swapWith(d[2], t.arg); if not e then Sound.sfx('place') end
    elseif t.drop == 'cell' then e = R.move(run, d[2], t.arg); if not e then Sound.sfx('place') end
    elseif t.drop == 'bench' then e = R.move(run, d[2], nil); if not e then Sound.sfx('place') end end
  end
  sel = {}
  err(e)
  after(before)
end

-- ── 입력 (좌표는 가상 화면 640×360)
function P.mousemoved(x, y)
  UI.mx, UI.my = x, y
  if press and not drag and press.r and press.r.drag and not battle and (not modalKind(run) or (shopPeek(run) and press.r.drag[1] == 'item')) and not picking then
    if (x - press.x) ^ 2 + (y - press.y) ^ 2 > 16 then drag = press.r.drag; sel = {} end
  end
end
function P.mousepressed(x, y, b)
  UI.mx, UI.my = x, y
  if b == 2 then
    sel = {}
    local r = run and not battle and not modalKind(run) and not run.sandbox and UI.at(x, y, function(h) return h.act == 'buy' or h.act == 'unit' end)
    if r then
      local id = r.act == 'buy' and run.shop[r.arg] or (R.unitById(run, r.arg) or {}).tpl
      if id then UI.toast(toggleWant(run, id)); confirmReroll = false; Sound.sfx('click') end
    end
    return
  end
  if b ~= 1 then return end
  UI.down = true
  if #cuts > 0 then table.remove(cuts, 1); return end
  if picking then return end
  -- 지난 프레임에 그린 창과 지금 창이 다르면 (막 닫힌 창의 카드가 아직 영역에 남아 있다) 이 누름은 버린다
  if drawnModal ~= (modalKind(run) or 'none') or (battle ~= nil) ~= drawnBattle then return end
  press = { x = x, y = y, r = UI.at(x, y) }
end
function P.cur() return run end -- 시험(test/uishot)용
function P.grabbing() return drag ~= nil end -- 커서(main.lua)용

function P.mousereleased(x, y, b)
  UI.mx, UI.my = x, y
  if b ~= 1 then return end
  UI.down = false
  local p, d = press, drag
  press, drag = nil, nil
  if d then return drop(d, x, y) end
  if not p then return end
  if not p.r then sel = {}; return end
  local r = UI.at(x, y)
  if r and r.key == p.r.key and p.r.act then P.act(p.r) end
end
function P.keypressed(k)
  if not run then return end
  if k == 'escape' then
    if recipeOpen then recipeOpen = false else Settings.open = not Settings.open end
    return
  end
  if Settings.open then return end
  if battle then
    if k == 's' and Story.feat(meta, 'skip') then P.act({ act = 'skip' })
    elseif (k == '1' or k == '2') and canSpeed(tonumber(k)) then meta.speed = tonumber(k) end
    return
  end
  if #cuts > 0 then table.remove(cuts, 1); return end
  if picking then return end
  local m = modalKind(run)
  if k == 'space' then
    if m == 'summary' then P.act({ act = 'continue' })
    elseif not m then P.act({ act = (#run.wave.spawns > 0 or run.sandbox) and 'fight' or 'leave' }) end
  elseif k == 'd' and not m and not run.sandbox then P.act({ act = 'reroll' })
  elseif k == 'f' and not m and not run.sandbox then P.act({ act = 'buyXp' })
  elseif k == 'e' and not m then
    local h = UI.hovered
    local id = (h and h.act == 'unit' and h.arg) or sel.unit
    if id then local before = snapshot(); sellUnit(id); after(before) end
  elseif k == 'escape' then sel = {} end
end

-- ── 시간
-- 설명창은 같은 곳에 TIP_DELAY초 머물러야 뜬다 (지나가며 스칠 때 상점·대기석을 가리지 않게)
local TIP_DELAY, tipKey, tipT = 0.4, nil, 0
function P.update(dt)
  if UI.hoverKey == tipKey then tipT = tipT + dt else tipKey, tipT = UI.hoverKey, 0 end
  if not run then return end
  clock = clock + dt
  if bubble then bubble.t = bubble.t - dt; if bubble.t <= 0 then bubble = nil end end
  if not eventOpen() then UI.updateToasts(dt) end
  if arena then
    arena:update(dt, curSpeed())
    if arena.finished then finishBattle() end
  elseif POWER.lib and not run.over then
    local Power, doors, pw = POWER.lib, POWER.doors, POWER.cur
    local q = run.queue[1]
    if q == 'path' then
      local sig = 'path' .. run.round .. #run.paths
      if doors.sig ~= sig then
        doors.sig, doors.list = sig, {}
        for i in ipairs(run.paths) do doors.list[i] = Power.job(run, i) or false end
      end
      for i in ipairs(run.paths) do if Power.step(doors.list[i]) then break end end
    elseif not q and #run.wave.spawns > 0 then
      local sig = Power.sig(run)
      if pw.sig ~= sig then pw.sig, pw.job = sig, Power.job(run) end
      Power.step(pw.job)
    end
  end
  if run.map and run.map.cut and modalKind(run) == 'path' then -- 지역 지도: 새 지역(폐허·심연)에 들어설 때 이동 장면
    if run.map.cut > 1 then cuts[#cuts + 1] = { zone = run.map.cut, t = 0, dur = require('ui.map').ZONE_CUT } end
    run.map.cut = nil
  end
  if picking then
    picking.t = picking.t + dt
    if picking.t >= 0.43 then
      local p = picking
      picking = nil
      local before = snapshot()
      p.apply()
      after(before)
    end
  end
  if cuts[1] then
    cuts[1].t = cuts[1].t + dt
    if cuts[1].t > (cuts[1].dur or 3.4) then table.remove(cuts, 1) end
  end
  for id, a in pairs(anims) do a.t = a.t + dt; if a.t > 0.5 then anims[id] = nil end end
  for i = #ghosts, 1, -1 do ghosts[i].t = ghosts[i].t + dt; if ghosts[i].t > 0.32 then table.remove(ghosts, i) end end
  for id, t in pairs(synUp) do synUp[id] = t + dt; if synUp[id] > 0.8 then synUp[id] = nil end end
end

-- ───────────────────────── 준비 화면 그리기
local function backdrop(dim)
  white()
  local bg = image(('assets/bg/zone%d.png'):format(zoneOf(run)))
  if bg then lg.draw(bg, floor(VW / 2 - bg:getWidth() / 2), floor(VH / 2 - bg:getHeight() / 2)) end
  G.color('#140c1c', dim); lg.rectangle('fill', 0, 0, VW, VH)
  -- 가장자리를 어둡게 (글자가 배경 위에서 읽히게)
  G.grad('left', 0, 0, 240, VH, '#140c1c', 0.7)
  G.grad('right', VW - 120, 0, 120, VH, '#140c1c', 0.6)
  G.grad('bottom', 0, VH - 150, VW, 150, '#140c1c', 0.95)
end

-- 위 띠: 라운드·적·다음 정예·위험도 | 생명·설정
local function topBar(s)
  G.grad('top', 0, 0, VW, TOP + 16, '#140c1c', 0.92)
  local x, cy = 8, 13
  local function pill(label, col, icon, tip, w0)
    local x0 = x
    if icon then white(); Spr.icon(icon, x + 8, cy, 16); x = x + 18 end
    x = x + ltxt(label, x, cy, col) + 10
    if tip then UI.hit({ x = x0 - 2, y = 2, w = x - x0 - 6, h = TOP - 4, tip = tip, key = 'tip:' .. tip[1] }) end
  end
  if s.daily then pill('일일', GOLD, nil, { 'z' }) end
  pill(s.endless and ('무한 %dR'):format(s.round) or ('R%d/%d'):format(s.round, R.MAX_ROUND), s.endless and BAD or TXT, nil, { 'z' })
  local wk = s.wave.kind
  pill(G.fit(s.wave.label, 260), wk == 'normal' and TXT or GOLD, wk == 'normal' and 'wave' or wk)
  -- 다음 정예·보스
  local el = s.elites or {}
  local nr
  for r in pairs(el) do if r > s.round and (not nr or r < nr) then nr = r end end
  if nr then
    local id = el[nr]
    white()
    Spr.draw(id, 0, x + 11, cy + 11, 24, Spr.flipFor(id, 1))
    local x0 = x
    x = x + 25
    x = x + ltxt(nr .. 'R ' .. EN.ENEMIES[id].name, x, cy, id == 'boss' and BAD or GOLD) + 10
    UI.hit({ x = x0, y = 2, w = x - x0 - 6, h = TOP - 4, tip = { 'x', nr }, key = 'tip:x' })
  end
  local heat = H.heatOf(s.heat)
  if heat > 0 then pill('위험도 ' .. heat, BAD, 'elite', { 'h' }) end
  local j = POWER.lib and not arena and #s.queue == 0 and POWER.cur.job
  if j and POWER.cur.sig == POWER.lib.sig(s) then
    local p = POWER.lib.winRate(j)
    pill(('전투력 %s : %s'):format(POWER.lib.fmt(j.a), POWER.lib.fmt(j.e)), TXT, nil, { 'pw' })
    pill(POWER.lib.say(s, p), p and POWER.C[POWER.lib.grade(p)] or DIM, nil, { 'pw' })
  end
  -- 오른쪽부터: 설정 · 지휘력 · 골드 · 생명
  local rx = VW - 8
  local stw = G.tw('설정')
  G.txt('설정', rx, cy, 12, UI.isHover('settings') and GOLD or DIM, 1, { align = 'right', bold = false })
  UI.hit({ x = rx - stw - 4, y = 2, w = stw + 8, h = TOP - 4, act = 'settings', key = 'settings' })
  rx = rx - stw - 12
  -- 골드는 상점 옆(fightBlock), 배치 수는 판 아래에만
  for i = s.maxLives, 1, -1 do
    white(); Spr.icon(i <= s.lives and 'heart' or 'heart0', rx - 8, cy, 16)
    rx = rx - 17
  end
end

-- 시너지: 배지(아이콘) · 이름 · 개수/다음 단계 · 단계 막대. 안 켜진 것은 흐리게
local function synList(s, y, bottom)
  local syn = R.synergies(s)
  if #syn == 0 then
    return
  end
  bottom = bottom or BENCH_FEET + 10
  for _, bd in ipairs(R.activeBonds(s)) do -- 켜진 숨은 인연 (금색 한 줄)
    white(); if not Spr.icon(bd.id, 18, y + 7, 16) then Spr.icon('charm', 18, y + 7, 16) end -- 인연 아이콘이 없으면 부적
    ltxt(G.fit('인연 · ' .. bd.name, 150), 30, y + 7, GOLD)
    UI.hit({ x = 6, y = y - 1, w = 170, h = 16, tip = { 'b', bd.id }, key = 'bond:' .. bd.id })
    y = y + 18
  end
  local rh = min(32, max(22, floor((bottom - y) / #syn)))
  for _, sy in ipairs(syn) do
    if y + rh > bottom + 4 then break end
    local d = T.TRAITS[sy.id]
    local on = sy.tier > 0
    local col = on and d.color or '#5a5a6a'
    local up = synUp[sy.id]
    if up then lg.setBlendMode('add'); G.color(d.color, 0.35 * (1 - up / 0.8)); lg.rectangle('fill', 6, y - 2, 200, rh - 2); lg.setBlendMode('alpha') end -- 단계 막대(4단계면 x 201까지)를 덮게
    local nxt = d.tiers[min(#d.tiers, sy.tier + 1)]
    local cnt = (sy.crest and '+' or '') .. sy.count .. '/' .. nxt
    local bs = rh >= 28 and 26 or 20 -- 줄이 좁으면(샌드박스) 작은 배지에 이름·개수 한 줄
    G.color('#140c1c', on and 0.85 or 0.6); lg.rectangle('fill', 10, y, bs, bs)
    G.color(col); lg.rectangle('line', 10.5, y + 0.5, bs - 1, bs - 1)
    white(on and 1 or 0.45); Spr.icon(sy.id, 10 + bs / 2, y + bs / 2, bs >= 26 and 24 or 16)
    local by
    if bs >= 26 then
      ltxt(d.name, 44, y + 7, on and TXT or DIM)
      G.txt(cnt, 44, y + 20, 12, on and col or DIM, 1, { align = 'left', bold = false })
      by = y + 16
    else
      local nx = 36 + ltxt(d.name, 36, y + bs / 2, on and TXT or DIM) + 6
      G.txt(cnt, nx, y + bs / 2, 12, on and col or DIM, 1, { align = 'left', bold = false })
      by = y + bs / 2 - 3
    end
    for i, v in ipairs(d.tiers) do
      local bx = 140 + (i - 1) * 16
      G.color('#140c1c'); lg.rectangle('fill', bx - 1, by, 14, 8)
      G.color(sy.count >= v and col or '#30346d'); lg.rectangle('fill', bx, by + 1, 12, 6)
    end
    UI.hit({ x = 8, y = y - 2, w = 198, h = rh - 2, tip = { 's', sy.id }, key = 'syn:' .. sy.id })
    y = y + rh
  end
end

-- 왼쪽 묶음: 사령관 · 증강체/공명(아이콘, 이름은 설명창) · 시너지
local function leftColumn(s)
  local y = TOP + 10
  if s.cmd then
    local c = C.CMD[s.cmd]
    local im = Tip.portrait(Tip.cmdArt(c.id, meta.cmds and require('core.data.ranks').tier(Meta.cmdLevel(meta, c.id)) or 1))
    if im then white(); lg.draw(im, 10, y, 0, 32 / im:getWidth(), 32 / im:getHeight()) end
    local rk = require('core.extra').on and meta.hall and select(2, require('core.hall').rank(meta)) -- 전당 등급의 초상 틀 색
    G.color(rk and rk[3] or GOLD); lg.rectangle('line', 9.5, y - 0.5, 33, 33)
    ltxt(G.fit(Tip.cmdLabel(c.id, meta), 128), 50, y + 7, GOLD) -- '이름 · 호칭'
    UI.hit({ x = 8, y = y - 2, w = 170, h = 36, tip = { 'c' }, key = 'tip:cmd' })
    if c.active then
      local off = s.cmdUsed or s.gold < c.active.cost or #s.queue > 0
      local label = c.active.label .. (s.cmdUsed and ' 사용함' or (' ' .. c.active.cost .. '골드'))
      UI.button('useCmd', 48, y + 14, 130, G.fit(label, 116), { off = off, tip = { 'c' } })
      y = y + 46
    else
      local st = R.forgeLeft(s) > 0 and ('다시 벼리기 ' .. R.forgeLeft(s)) or (s.cmd == 'merchant' and R.hoardPct(s) > 0) and ('골드 보너스 +' .. R.hoardPct(s) .. '%') or '패시브'
      txt(st, 50, y + 23, DIM, { bold = false, align = 'left' })
      y = y + 40
    end
  end
  -- 덱 원정의 이번 판 출신 넷 (금테 = 사령관 고정). 1라운드에 한 번 다시 뽑는다
  if s.origins and s.deck then
    local fixed = (s.cmd and C.CMD[s.cmd].origins) or {}
    txt('출신', 12, y + 11, DIM, { bold = false, align = 'left' })
    for i, o in ipairs(s.origins) do
      local ox = 42 + (i - 1) * 25
      G.color(R.includes(fixed, o) and GOLD or '#30346d'); lg.rectangle('line', ox + 0.5, y + 0.5, 21, 21)
      white(); Spr.icon(o, ox + 11, y + 11, 16)
      UI.hit({ x = ox, y = y, w = 22, h = 22, tip = { 's', o }, key = 'orig:' .. o })
    end
    if s.round == 1 and (s.originRolls or 0) > 0 then
      UI.button('rerollOrigins', 142, y - 1, 56, '다시', { off = #s.queue > 0 })
    end
    y = y + 30
  end
  -- 증강체·공명: 24px 아이콘 6개씩
  local list = {}
  for _, id in ipairs(s.augments) do list[#list + 1] = { id, { 'a', id }, 'aug:' .. id } end
  for _, r in ipairs(R.activeRes(s)) do list[#list + 1] = { r.id, { 'r', r.id }, 'res:' .. r.id, true } end
  if #list == 0 then
    txt(s.noAug and '증강체는 1장을 끝내면 열립니다' or ('증강체는 ' .. R.AUG_ROUNDS[1] .. '라운드 뒤에'), 12, y + 8, DIM, { bold = false, align = 'left' }); y = y + 22
  else
    for i, e in ipairs(list) do
      local ix, iy = 10 + ((i - 1) % 6) * 28, y + floor((i - 1) / 6) * 28
      G.color('#140c1c', 0.7); lg.rectangle('fill', ix, iy, 26, 26)
      G.color(e[4] and GOLD or '#30346d'); lg.rectangle('line', ix + 0.5, iy + 0.5, 25, 25)
      white(); Spr.icon(e[1], ix + 13, iy + 13, 24)
      UI.hit({ x = ix, y = iy, w = 26, h = 26, tip = e[2], key = e[3] })
    end
    y = y + math.ceil(#list / 6) * 28 + 4
  end
  synList(s, y + 6)
end

-- 유닛에 낀 아이템 칸: unitToken이 모아 두고, 유닛 영역을 등록한 바로 뒤에 그 위로 등록한다
local itemTips = {}
local function itemHits()
  for _, t in ipairs(itemTips) do
    UI.hit({ x = t.x, y = t.y, w = t.w, h = t.h, act = 'unit', arg = t.u, drop = 'unit', tip = { 'i', t.it }, drag = { 'unit', t.u }, key = 'uitem:' .. t.u .. ':' .. t.k })
  end
  itemTips = {}
end

-- 칸 번호 → 육각 가운데
local function cellCenter(cell, side)
  local c, r = floor(cell / R.ROWS), cell % R.ROWS
  return (side == 0 and BX or EX) + HBX + c * HC, HBY + r * HR + c % 2 * HR / 2
end
-- 그리는 차례 (위에서 아래로): 가운데 열은 반 칸 아래라 같은 줄의 다른 열 다음
local function cellDepth(cell) return cell % R.ROWS * 2 + floor(cell / R.ROWS) % 2 end
-- 누르는 영역: 육각 가운데 띠 (열마다 반 칸 어긋나 벽돌처럼 빈틈없이 맞물린다)
local function cellBox(cell, side)
  local cx, cy = cellCenter(cell, side)
  return cx - HC / 2, cy - HR / 2, HC, HR
end
-- 유닛을 그릴 상자 (발밑 = 가운데보다 조금 아래)
local function tokenBox(cx, cy) return cx - 36, cy - 36, 72, 58 end
local function hexPts(cx, cy, inset)
  local w, h = HW / 2 - inset, HR / 2 - inset
  return { cx - w, cy, cx - w / 2, cy - h, cx + w / 2, cy - h, cx + w, cy, cx + w / 2, cy + h, cx - w / 2, cy + h }
end

-- hex = { 가운데 x, y }: 판 위 유닛이면 고른 표시·폭주 경고를 육각으로
local function unitToken(u, x, y, w, h, side, dragging, hex)
  local t = U.UNIT[u.tpl]
  local cx, feet = x + w / 2, y + h - 5
  local col = G.STAR_C[u.star]
  local a = anims[u.id]
  local sc = 1
  if a and a.k == 'appear' then sc = max(0.2, min(1, 1 + 2.7 * (a.t / 0.25 - 1) ^ 3 + 1.7 * (a.t / 0.25 - 1) ^ 2)) end
  if a and a.k == 'merge' then sc = 1 + 0.25 * max(0, 1 - a.t / 0.35) end
  local isSel = sel.unit == u.id
  if isSel then
    G.color(GOLD, 0.25 + 0.15 * sin(clock * 8))
    if hex then lg.polygon('fill', hexPts(hex[1], hex[2], 3)) else lg.rectangle('fill', x + 2, y + 2, w - 4, h - 4) end
  end
  if u.star == 3 then lg.setBlendMode('add'); G.color(col, 0.22 + 0.08 * sin(clock * 3)); G.radial(G.glow, cx, feet - 2, 20); lg.setBlendMode('alpha') end
  G.color(col, 0.22); lg.ellipse('fill', cx, feet, 15, 5)
  G.color(col, dragging and 0.4 or 0.9); lg.setLineWidth(u.star >= 2 and 2 or 1); lg.ellipse('line', cx, feet, 15, 5); lg.setLineWidth(1)
  if R.evoOf(u) then lg.setBlendMode('add'); G.color(GOLD, 0.25 + 0.1 * sin(clock * 4)); G.radial(G.glow, cx, feet - 20, 26); lg.setBlendMode('alpha') end
  white(dragging and 0.35 or 1)
  local bob = isSel and floor(sin(clock * 8) * 1.5 + 0.5) or 0
  Spr.draw(t.id, frameOf(u.id), cx, feet - bob, sprSize(t.id), Spr.flipFor(t.id, side), sc, sc)
  if a and a.k == 'merge' then
    lg.setBlendMode('add'); white(0.8 * max(0, 1 - a.t / 0.35))
    Spr.draw(t.id, frameOf(u.id), cx, feet, sprSize(t.id), Spr.flipFor(t.id, side), sc, sc, true)
    lg.setBlendMode('alpha')
  end
  if u.star >= 2 then G.pips(u.star, x + 6, y + 6, col, 1, dragging and 0.4 or 1) end
  local ov = R.overOf(u)
  if ov > 0 and run and not run.sandbox then -- 오버빌드: 오른쪽 위 꺾쇠, 폭주 확률이 높으면 붉게 깜박인다
    if R.overRisk(run, ov) >= 0.36 then
      lg.setBlendMode('add'); G.color('#ff4040', 0.12 + 0.1 * sin(clock * 6))
      if hex then lg.polygon('fill', hexPts(hex[1], hex[2], 4)) else lg.rectangle('fill', x + 3, y + 3, w - 6, h - 6) end
      lg.setBlendMode('alpha')
    end
    overIcon(x + w - 10, y + 14, ov, dragging and 0.4 or 1)
  end
  for k, it in ipairs(u.items) do -- 낀 아이템: 올리면 그 아이템 설명창 (누르기·끌기는 유닛 그대로)
    local ix, iy = x + 12 + (k - 1) * 21, y + h - 11
    G.color('#140c1c', dragging and 0.3 or 0.75); lg.rectangle('fill', ix - 10, iy - 10, 20, 20, 3, 3)
    white(dragging and 0.4 or 1); Spr.icon(it, ix, iy, 20)
    itemTips[#itemTips + 1] = { x = ix - 10, y = iy - 10, w = 20, h = 20, it = it, u = u.id, k = k }
  end
  tokPos[u.id] = { cx, feet - 20 }
end

-- 판 위·아래 글(다음 적 · 배치 수): 키 큰 적이나 대기석 유닛 머리에 덮이지 않게 유닛을 다 그린 뒤 어두운 띠 위에 그린다
local lateList = {}
local function late(text, x, y, col, o)
  lateList[#lateList + 1] = { text, x, y, col, o }
end
local function drawLate()
  for _, l in ipairs(lateList) do
    local w = G.tw(l[1], true) + 12
    G.color('#140c1c', 0.7); lg.rectangle('fill', l[2] - w / 2, l[3] - 8, w, 16, 3, 3)
    txt(l[1], l[2], l[3], l[4], l[5])
  end
  lateList = {}
end

local function board(s)
  local dragUnit = drag and (drag[1] == 'unit' or drag[1] == 'shop') -- 상점 카드를 끌어 사면서 놓을 때도
  local dragItem = drag and drag[1] == 'item'
  local slots, n = R.slotsOf(s), #R.boardOf(s)
  -- 아군 칸: 바닥에 옅은 칸 선 (끌 때 진하게)
  lg.setLineStyle('rough')
  for cell = 0, 11 do
    local cx, cy = cellCenter(cell, 0)
    local hov = (dragUnit or sel.unit) and UI.isHover('cell:' .. cell)
    G.color('#597dce', hov and 0.35 or (dragUnit and 0.16 or 0.07)); lg.polygon('fill', hexPts(cx, cy, 1.5))
    G.color('#597dce', dragUnit and 0.6 or 0.35); lg.polygon('line', hexPts(cx, cy, 1.5))
    local x, y, w, h = cellBox(cell, 0)
    UI.hit({ x = x, y = y, w = w, h = h, act = 'cell', arg = cell, drop = 'cell', key = 'cell:' .. cell })
  end
  -- 아래 칸이 위 칸 유닛 머리를 덮도록 위에서부터 그린다
  local onBoard = {}
  for _, u in ipairs(s.units) do if u.pos ~= nil then onBoard[#onBoard + 1] = u end end
  table.sort(onBoard, function(a, b) local da, db = cellDepth(a.pos), cellDepth(b.pos); return da < db or (da == db and a.pos < b.pos) end)
  for _, u in ipairs(onBoard) do
    local cx, cy = cellCenter(u.pos, 0)
    local x, y, w, h = tokenBox(cx, cy)
    unitToken(u, x, y, w, h, 0, drag and drag[2] == u.id and dragUnit, { cx, cy })
    if dragItem then G.color(GOLD, 0.6 + 0.3 * sin(clock * 6)); lg.polygon('line', hexPts(cx, cy, 3)) end
    local bx, by, bw, bh = cellBox(u.pos, 0)
    UI.hit({ x = bx, y = by, w = bw, h = bh, act = 'unit', arg = u.id, drop = 'unit', tip = { 'u', u.id }, drag = { 'unit', u.id }, key = 'unit:' .. u.id })
    itemHits()
  end
  -- 적 칸 (이번 적 미리 보기)
  for cell = 0, 11 do
    local cx, cy = cellCenter(cell, 1)
    local hov = s.sandbox and brush and UI.isHover('ecell:' .. cell)
    G.color('#d04648', hov and 0.3 or 0.05); lg.polygon('fill', hexPts(cx, cy, 1.5))
    G.color('#d04648', s.sandbox and brush and 0.6 or 0.3); lg.polygon('line', hexPts(cx, cy, 1.5))
    local x, y, w, h = cellBox(cell, 1)
    if s.sandbox then UI.hit({ x = x, y = y, w = w, h = h, act = 'ecell', arg = cell, key = 'ecell:' .. cell }) end
  end
  local order = {}
  for i, sp in ipairs(s.wave.spawns) do order[#order + 1] = { i = i, sp = sp } end
  table.sort(order, function(a, b) local da, db = cellDepth(a.sp.cell), cellDepth(b.sp.cell); return da < db or (da == db and a.i < b.i) end)
  for _, o in ipairs(order) do
    local sp = o.sp
    local t = R.tplOf(sp.tpl)
    if t then
      local hx, hy = cellCenter(sp.cell, 1)
      local x, y, w, h = tokenBox(hx, hy)
      local cx, feet = hx, y + h - 5
      local aff = sp.aff and EN.AFFIX[sp.aff]
      if aff or t.flee then lg.setBlendMode('add'); G.color(aff and aff.color or GOLD, 0.35); G.radial(G.glow, cx, feet - 24, 30); lg.setBlendMode('alpha') end
      G.color('#000000', 0.4); lg.ellipse('fill', cx, feet, 16, 5)
      if s.wave.echo then lg.setBlendMode('add'); G.color('#9a3bff', 0.3 + 0.1 * sin(clock * 3 + o.i)); G.radial(G.glow, cx, feet - 24, 32); lg.setBlendMode('alpha') end
      white()
      Spr.draw(t.id, floor(clock * 2.2 + o.i * 0.37) % 2, cx, feet, sprSize(t.id), Spr.flipFor(t.id, 1))
      if s.wave.echo then G.color('#4a1a78', 0.35); Spr.draw(t.id, floor(clock * 2.2 + o.i * 0.37) % 2, cx, feet, sprSize(t.id), Spr.flipFor(t.id, 1), 1, 1, true) end -- 심연에 물든 기록
      if (sp.star or 1) > 1 then G.pips(sp.star, x + w - 6, y + 6, G.STAR_C[sp.star], -1) end
      local bx, by, bw, bh = cellBox(sp.cell, 1)
      UI.hit({ x = bx, y = by, w = bw, h = bh, tip = { 'e', o.i }, key = 'enemy:' .. o.i, act = s.sandbox and 'ecell' or nil, arg = sp.cell })
    end
  end
  -- 판 사이: 다음 적 · 웨이브 설명 · 빈 칸 (고르기 창이 떠 있으면 그리지 않는다: 금색 글이 어두운 막 너머로 비쳐 창 글과 섞인다)
  local cy = BY + 8
  if modalKind(s) and not peek then
  elseif #s.wave.spawns == 0 and s.sandbox then
  elseif shopPeek(s) then
    G.para('아이템끼리 겹치면 조합', MID_X, cy + 10, MID_W, 12, GOLD, 1, { align = 'center', lead = 14, bold = true }) -- 위의 '상인에게 돌아가기' 단추 아래
  elseif #s.wave.spawns == 0 then
    G.para('전투 없는 방 — 준비를 마치면 다음으로', MID_X, cy, MID_W, 12, GOLD, 1, { align = 'center', lead = 14, bold = true })
  else
    late('다음 적 · ' .. #s.wave.spawns .. '명', EX + 3 * PW / 2, BY - 7, '#ff9d3c')
    if s.wave.hint then G.para(s.wave.hint, MID_X, cy, MID_W, 12, GOLD, 1, { align = 'center', lead = 14 }) end
  end
  if not s.sandbox then -- 배치 수 (빈 칸이 있으면 금색)
    local bt = ('배치 %d/%d'):format(n, slots)
    late(bt, BX + 3 * PW / 2, BY + 4 * PH + 8, n < slots and GOLD or DIM, { bold = n < slots })
    local bw = G.tw(bt, true)
    UI.hit({ x = BX + 3 * PW / 2 - bw / 2, y = BY + 4 * PH, w = bw, h = 16, tip = { 'l' }, key = 'tip:l' })
  end
end

-- 오른쪽: 아이템 아이콘 (상자 없이 2열 48px, 많으면 3열 32px·4열 24px — 아이콘 파일이 크기마다 있어 1:1) · 조합표
local function itemColumn(s)
  local x0, y = VW - 116, TOP + 12
  ltxt('아이템 ' .. #s.items, x0, y, GOLD)
  if require('core.extra').on and not s.sandbox then -- 오버빌드: 유닛에 끌어 놓으면 골드를 내고 +1
    local ox, oy, on = x0 + 64, y - 11, drag and drag[1] == 'over'
    G.color('#442434', on and 0.4 or 0.9); lg.rectangle('fill', ox, oy, 24, 24)
    G.color('#ff9d3c', UI.isHover('over') and 1 or 0.7); lg.rectangle('line', ox + 0.5, oy + 0.5, 23, 23)
    overIcon(ox + 12, oy + 12, 3, on and 0.4 or 1)
    UI.hit({ x = ox, y = oy, w = 24, h = 24, act = 'overInfo', key = 'over', drag = { 'over' }, rows = {
      { t = 'head', title = '오버빌드', tc = '#ff9d3c' },
      { t = 'p', s = '골드를 내고 그 유닛을 한 단계 더 쌓습니다. 단계마다 체력·공격력 +35%, 값은 2·4·6·8·10골드.' },
      { t = 'p', s = '단계마다 전투 중 폭주 확률 +12%. 폭주하면 주변 적에게 큰 피해를 주고 가까운 아군도 다치며, 그 전투에서 빠집니다.', c = BAD },
      { t = 'p', s = '★3에 같은 유닛 ★2가 모이거나 아이템을 4·5개 끼워도 단계가 오릅니다.', c = DIM } } })
  end
  if R.forgeLeft(s) > 0 or (require('core.extra').on and s.cmd == 'smith') then -- 대장장이 모루: 아이템을 끌어 놓는다
    local fx, fy, left = x0 + 92, y - 11, R.forgeLeft(s)
    local on = drag and drag[1] == 'item' and left > 0
    G.color('#30346d', left > 0 and 0.9 or 0.4); lg.rectangle('fill', fx, fy, 24, 24)
    G.color(on and GOLD or '#597dce', (UI.isHover('forge') or on) and 1 or 0.6); lg.rectangle('line', fx + 0.5, fy + 0.5, 23, 23)
    lg.setColor(1, 1, 1, left > 0 and 1 or 0.35); Spr.icon('b_forge', fx + 12, fy + 12, 16)
    UI.hit({ x = fx, y = fy, w = 24, h = 24, drop = 'forge', key = 'forge', rows = {
      { t = 'head', title = '모루 · 남은 횟수 ' .. left, tc = GOLD },
      { t = 'p', s = '아이템을 같은 등급의 다른 아이템으로 다시 벼린다. 기본은 기본, 조합은 조합, 찬란한 것은 찬란한 것으로.' },
      { t = 'p', s = '보물·소모품은 벼리지 못한다.', c = DIM } } })
  end
  y = y + 14
  -- 소모품(회수기·물약·교본)은 같은 것끼리 한 칸에 겹친다. 칸은 그 묶음의 첫 아이템 번호를 쓴다
  local slots, at = {}, {}
  for i, it in ipairs(s.items) do
    if I.ITEM[it].tool and at[it] then slots[at[it]].n = slots[at[it]].n + 1
    else slots[#slots + 1] = { i = i, id = it, n = 1 }; if I.ITEM[it].tool then at[it] = #slots end end
  end
  local cols, cs, isz = 2, 56, 48
  if #slots > 18 then cols, cs, isz = 4, 28, 24 elseif #slots > 8 then cols, cs, isz = 3, 38, 32 end
  local dragItem = drag and drag[1] == 'item' and s.items[drag[2]]
  for k, sl in ipairs(slots) do
    local i, it = sl.i, sl.id
    local ix, iy = x0 + ((k - 1) % cols) * cs, y + floor((k - 1) / cols) * cs
    if iy + cs > 308 then break end
    local on = sel.item == i
    local dragging = drag and drag[1] == 'item' and drag[2] == i
    local canMix = dragItem and not dragging and I.isBase(dragItem) and I.isBase(it)
    G.color(on and GOLD or '#140c1c', on and 0.55 or 0.6); lg.rectangle('fill', ix, iy, cs - 4, cs - 4)
    if on then G.color(GOLD); lg.rectangle('line', ix + 0.5, iy + 0.5, cs - 5, cs - 5) end
    if canMix then G.color(GOLD, 0.6 + 0.3 * sin(clock * 6)); lg.rectangle('line', ix + 0.5, iy + 0.5, cs - 5, cs - 5) end
    white((dragging and sl.n == 1) and 0.3 or 1); Spr.icon(it, ix + (cs - 4) / 2, iy + (cs - 4) / 2, isz)
    if sl.n > 1 then G.txt('x' .. sl.n, ix + cs - 6, iy + cs - 12, SM, TXT, 1, { align = 'right' }) end
    UI.hit({ x = ix, y = iy, w = cs - 4, h = cs - 4, act = 'item', arg = i, drop = 'item', tip = { 'i', it }, drag = { 'item', i }, key = 'item:' .. i })
  end
  if #s.items == 0 then txt('없음', x0, y + 10, DIM, { bold = false, align = 'left' }) end
  -- 조합표: 기본 아이템 둘 → 조합 아이템 표
  local ry = y + math.max(1, math.ceil(#slots / cols)) * cs + 6
  ry = min(ry, 318)
  G.txt('조합표 ▸', x0, ry, 12, UI.isHover('recipe') and GOLD or SKY, 1, { align = 'left', bold = false })
  UI.hit({ x = x0 - 4, y = ry - 8, w = 70, h = 16, act = 'recipe', key = 'recipe' })
end

-- 대기석: 판과 같은 바닥 위 발판 8개. 오른쪽에 개수·정렬 (유닛을 고르면 판매)
local function benchRow(s)
  local bench = R.benchOf(s)
  local dragUnit = drag and (drag[1] == 'unit' or drag[1] == 'shop')
  local bw = R.BENCH * BENCH_STEP
  local top = BENCH_FEET - 70
  local hov = (dragUnit or sel.unit) and UI.isHover('bench')
  if hov then G.color('#597dce', 0.18); lg.rectangle('fill', BENCH_X, top, bw, 86) end
  UI.hit({ x = BENCH_X, y = top, w = bw, h = 86, act = 'bench', drop = 'bench', key = 'bench' })
  for i = 1, R.BENCH do
    local x = BENCH_X + (i - 1) * BENCH_STEP
    local cx, feet = x + BENCH_STEP / 2, BENCH_FEET
    G.color('#1b1d3f'); lg.rectangle('fill', cx - 28, feet + 5, 56, 10)
    G.color('#30346d'); lg.rectangle('fill', cx - 28, feet - 7, 56, 12)
    G.color('#597dce', dragUnit and 0.9 or 0.55); lg.rectangle('line', cx - 27.5, feet - 6.5, 55, 11)
    local u = bench[i]
    if u then
      -- unitToken은 발을 (칸 아래 - 5)에 둔다
      unitToken(u, x, feet + 5 - 76, BENCH_STEP, 76, 0, drag and drag[2] == u.id and dragUnit)
      if drag and drag[1] == 'item' then G.color(GOLD, 0.6 + 0.3 * sin(clock * 6)); lg.rectangle('line', x + 4.5, top + 2.5, BENCH_STEP - 9, 80) end
      UI.hit({ x = x, y = top, w = BENCH_STEP, h = 86, act = 'unit', arg = u.id, drop = 'unit', tip = { 'u', u.id }, drag = { 'unit', u.id }, key = 'unit:' .. u.id })
      itemHits()
    end
  end
  local rx = BENCH_X + bw + 10
  local su = sel.unit and R.unitById(run, sel.unit)
  if su then UI.button('sell', rx, BENCH_FEET - 30, VW - 8 - rx, '판매 +' .. R.sellValue(su), { red = true })
  else
    ltxt('대기석', rx, BENCH_FEET - 44, TXT)
    txt(#bench .. '/' .. R.BENCH, VW - 10, BENCH_FEET - 44, #bench >= R.BENCH and BAD or DIM, { bold = false, align = 'right' })
    UI.button('sortBench', rx, BENCH_FEET - 30, VW - 8 - rx, '정렬', { off = #bench < 2 })
  end
end

local function words(name) local w = {}; for p in name:gmatch('%S+') do w[#w + 1] = p end return w end
local function tightW(ws) local n = 0; for _, p in ipairs(ws) do n = n + G.tw(p, true) end return n + 2 * (#ws - 1) end
local function tightLine(ws, cx, y, col)
  local x = cx - tightW(ws) / 2
  for _, p in ipairs(ws) do x = x + G.txt(p, x, y, 12, col, 1, { align = 'left' }) + 2 end
end
cardName = function(name, cx, y, col)
  local ws = words(name)
  if tightW(ws) <= 88 or #ws < 2 then return tightLine(ws, cx, y, col) end
  local last = table.remove(ws)
  tightLine(ws, cx, y - 12, col)
  tightLine({ last }, cx, y, col)
end

local function shopCard(s, id, i, x, y)
  local t = U.UNIT[id]
  local key = 'buy:' .. i
  local hov = UI.isHover(key)
  local poor = s.gold < t.cost or not R.canAdd(s, id)
  local own, own2 = 0, 0
  for _, u in ipairs(s.units) do if u.tpl == id then if u.star == 1 then own = own + 1 elseif u.star == 2 then own2 = own2 + 1 end end end
  local up = own >= 2 and (own2 >= 2 and 3 or 2) or nil -- 사면 ★2가 된다 (★2가 이미 둘이면 이어서 ★3)
  local upC = up == 3 and GOLD or GOOD
  local dy = hov and not poor and -2 or 0
  local pulse = 0.7 + 0.3 * sin(clock * 4 + i)
  if up and not poor then -- 바깥으로 번지는 빛 (카드 뒤): 넓은 판부터 겹쳐 가장자리일수록 밝다
    lg.setBlendMode('add')
    for k = 9, 1, -1 do G.color(upC, 0.1 * pulse); lg.rectangle('fill', x - k * 2, y + dy - k * 2, 100 + k * 4, 128 + k * 4, 4 + k, 4 + k) end
    lg.setBlendMode('alpha')
  end
  K.shopCard(t.cost, x, y + dy)
  white(poor and 0.5 or 1)
  local art = Spr.card(id)
  if art then
    -- 카드 틀 안쪽 윗부분(58×55)에 일러스트. 두 줄 이름은 첫 줄이 그림 아래쪽에 걸리므로 어두운 띠를 깐다
    lg.draw(art, x + 7, y + dy + 6)
    local ws = words(t.name)
    if tightW(ws) > 88 and #ws > 1 then G.color('#140c1c', 0.7); lg.rectangle('fill', x + 7, y + dy + 77, 86, 9) end
  else
    Spr.draw(id, frameOf(i), x + 50, y + dy + 84, sprSize(id), Spr.flipFor(id, 0))
  end
  cardName(t.name, x + 50, y + dy + 96, poor and DIM or TXT)
  for k, tr in ipairs(t.traits) do white(poor and 0.5 or 1); Spr.icon(tr, x + 50 + (k - 1.5) * 18, y + dy + 113, 16) end
  white(); Spr.icon('coin', x + 13, y + dy + 13, 16)
  ltxt(tostring(t.cost), x + 22, y + dy + 13, s.gold < t.cost and BAD or GOLD)
  if own > 0 then txt(up and ('★' .. up .. '!') or own .. '/3', x + 89, y + dy + 13, up and upC or SKY, { align = 'right' }) end
  if up and not poor then -- 카드 안: 옅은 맥박 + 비스듬히 지나가는 빛줄기 (1.8초마다)
    lg.setBlendMode('add'); G.color(upC, 0.08 * pulse); lg.rectangle('fill', x + 4, y + dy + 4, 92, 120)
    local ph = (clock / 1.8 + i * 0.13) % 1
    if ph < 0.55 then
      local k = ph / 0.55
      local bx, top, bot = x - 30 + k * 160, y + dy + 4, y + dy + 124
      lg.setScissor(x + 4, top, 92, 120)
      G.color('#ffffff', 0.4 * sin(k * math.pi)); lg.polygon('fill', bx, top, bx + 18, top, bx - 22, bot, bx - 40, bot)
      lg.setScissor()
    end
    lg.setBlendMode('alpha')
    G.color(upC, 0.6 + 0.4 * pulse); lg.setLineWidth(2); lg.rectangle('line', x + 1, y + dy + 1, 98, 126, 3, 3); lg.setLineWidth(1)
  end
  if wants(s, id) then -- 찜한 유닛: 금색 테두리 + 위 가운데 '찜'
    G.color(GOLD, 0.7 + 0.3 * sin(clock * 5)); lg.setLineWidth(2); lg.rectangle('line', x + 2, y + dy + 2, 96, 124); lg.setLineWidth(1)
    G.color('#140c1c', 0.85); lg.rectangle('fill', x + 38, y + dy + 5, 24, 14)
    txt('찜', x + 50, y + dy + 12, GOLD)
  end
  UI.hit({ x = x, y = y, w = 100, h = 128, act = 'buy', arg = i, tip = { 't', id }, key = key, drag = not poor and { 'shop', i } or nil })
end

local function shopRow(s)
  local dragUnit = drag and drag[1] == 'unit'
  local n = s.shopSize
  -- 카드 5장은 108 간격, 6장이면 범위에 맞춰 조금 겹친다
  local step = min(108, floor((SHOP_R - SHOP_L - 100) / max(1, n - 1)))
  local x0 = floor((SHOP_L + SHOP_R) / 2 - ((n - 1) * step + 100) / 2)
  UI.hit({ x = SHOP_L, y = SHOP_Y - 6, w = SHOP_R - SHOP_L, h = VH - SHOP_Y + 6, drop = 'sell', key = 'shop' })
  local back = Spr.back(require('core.hall').back(require('ui.profile').get()))
  for i = 1, n do
    local x = x0 + (i - 1) * step
    local id = s.shop[i]
    -- 새로고침: 왼쪽부터 0.04초씩 늦게, 0.3초 동안 뒷면 → 앞면으로 뒤집는다 (가로로 줄였다 편다)
    local p = (clock - flipAt - (i - 1) * 0.04) / 0.3
    local flip = p >= 0 and p < 1
    if flip then
      lg.push(); lg.translate(x + 50, 0); lg.scale(max(0.02, math.abs(math.cos(p * math.pi))), 1); lg.translate(-(x + 50), 0)
    end
    if id and not (flip and p < 0.5) then shopCard(s, id, i, x, SHOP_Y)
    elseif back then lg.setColor(1, 1, 1, id and 1 or 0.7); lg.draw(back, x, SHOP_Y, 0, 100 / back:getWidth(), 128 / back:getHeight())
    else G.color('#30346d', 0.35); lg.rectangle('fill', x + 4, SHOP_Y + 4, 92, 120) end
    if flip then lg.pop() end
  end
  if dragUnit then
    local u = R.unitById(run, drag[2])
    local hov = UI.isHover('shop')
    G.color('#140c1c', hov and 0.85 or 0.7); lg.rectangle('fill', SHOP_L, SHOP_Y - 6, SHOP_R - SHOP_L, VH - SHOP_Y + 6)
    txt(u and ('판매 +' .. R.sellValue(u) .. '골드') or '판매', (SHOP_L + SHOP_R) / 2, SHOP_Y + 64, hov and GOLD or TXT)
  end
  -- 왼쪽 아래: 찜 목록 (누르면 빼기) · 지휘 레벨·경험치·새로고침
  if s.want and #s.want > 0 then
    ltxt('찜', 12, SHOP_Y - 4, GOLD)
    for i, id in ipairs(s.want) do
      local ix = 30 + (i - 1) * 30
      G.color('#140c1c', 0.7); lg.rectangle('fill', ix, SHOP_Y - 16, 26, 26)
      G.color(GOLD, 0.8); lg.rectangle('line', ix + 0.5, SHOP_Y - 15.5, 25, 25)
      lg.setScissor(ix + 1, SHOP_Y - 15, 24, 24)
      white(); Spr.draw(id, 0, ix + 13, SHOP_Y + 20, sprSize(id) / 2, false)
      lg.setScissor()
      UI.hit({ x = ix, y = SHOP_Y - 16, w = 26, h = 26, act = 'unwant', arg = id, tip = { 't', id }, key = 'want:' .. i })
    end
  end
  local L = R.levelOf(s.xp)
  local maxed = L.lv >= R.MAX_LV
  local lx, lw = 12, 164
  ltxt('지휘 Lv' .. L.lv, lx, SHOP_Y + 22, SKY)
  G.txt(maxed and '최대' or (L.cur .. '/' .. L.need), lx + lw, SHOP_Y + 22, 12, DIM, 1, { bold = false, align = 'right' })
  G.color('#140c1c'); lg.rectangle('fill', lx - 1, SHOP_Y + 31, lw + 2, 9)
  G.color('#30346d'); lg.rectangle('fill', lx, SHOP_Y + 32, lw, 7)
  G.color(SKY); lg.rectangle('fill', lx, SHOP_Y + 32, floor(lw * (maxed and 1 or L.cur / L.need) + 0.5), 7)
  -- 지금 레벨의 상점 확률 (TFT처럼 늘 보이게): 비용 칩 + 확률. 다섯 개가 폭을 넘으면 '%'를 뺀다
  local od, pct = R.ODDS[L.lv], '%'
  local function ow(sfx) local w = 0; for _, p in ipairs(od) do if p > 0 then w = w + 14 + G.tw(p .. sfx) + 5 end end; return w end
  if ow(pct) > lw then pct = '' end
  local ox = lx
  for j, p in ipairs(od) do
    if p > 0 then
      G.color(COST_C[j] or GOLD); lg.rectangle('fill', ox, SHOP_Y + 42, 12, 13, 2, 2)
      G.txt(tostring(j), ox + 6, SHOP_Y + 48.5, 12, '#140c1c', 1, { stroke = false })
      G.txt(p .. pct, ox + 14, SHOP_Y + 48.5, 12, TXT, 1, { align = 'left', bold = false })
      ox = ox + 14 + G.tw(p .. pct) + 5
    end
  end
  UI.hit({ x = lx, y = SHOP_Y + 12, w = lw, h = 44, tip = { 'l' }, key = 'tip:lv' })
  UI.button('buyXp', lx, SHOP_Y + 60, lw, maxed and '지휘 레벨 최대' or ('경험치 +' .. R.BUY_XP .. ' · ' .. R.BUY_XP .. '골드  F'),
    { off = maxed or s.gold < R.BUY_XP, tip = { 'l' } })
  local free = s.freeRerolls > 0
  UI.button('reroll', lx, SHOP_Y + 96, lw, '새로고침 · ' .. (free and '무료' or R.rerollCost(s) .. '골드') .. '  D',
    { off = s.gold < R.rerollCost(s) and not free })
  if confirmReroll then -- 찜한 유닛이 상점에 있다: 한 번 더 누르면 진행
    UI.block()
    local by = SHOP_Y + 14 -- 위의 찜 목록(SHOP_Y-16~+10)을 덮지 않게
    G.color('#140c1c'); lg.rectangle('fill', lx - 4, by - 4, lw + 8, 120) -- 아래 새로고침 단추(SHOP_Y+96~)까지 덮는다
    G.color(GOLD); lg.rectangle('line', lx - 3.5, by - 3.5, lw + 7, 119)
    G.para('찜한 유닛이 상점에 있습니다. 새로고침할까요?', lx + 4, by + 4, lw - 8, 12, TXT, 1, { lead = 14 })
    UI.button('reroll', lx, by + 38, lw, '그래도 새로고침  D', { red = true })
    UI.button('rerollNo', lx, by + 74, lw, '취소') -- 단추 사이 8 (경험치·새로고침 단추와 같게)
  end
end

-- 오른쪽 아래: 골드 · 배속 · 전투 시작 (1.5배 단추)
local function fightBlock(s)
  local x, w = RIGHT_X, VW - 8 - RIGHT_X
  if not s.sandbox then
    white(); Spr.icon('coin', x + 14, SHOP_Y + 22, 24)
    G.txt(tostring(s.gold), x + 32, SHOP_Y + 22, 24, GOLD, 1, { align = 'left' })
  end
  -- 배속
  for i, v in ipairs({ 1, 2 }) do
    local on = curSpeed() == v
    local bx = VW - 8 - (3 - i) * 34
    local key = 'speed:' .. v
    local ok = canSpeed(v) -- 잠긴 배속은 흐리게, 누를 수 없게
    G.color(on and GOLD or '#30346d', on and 0.9 or (ok and 0.8 or 0.3)); lg.rectangle('fill', bx, SHOP_Y + 14, 32, 15)
    G.txt(v .. 'x', bx + 16, SHOP_Y + 21, 12, on and '#140c1c' or (UI.isHover(key) and TXT or DIM), ok and 1 or 0.35, { stroke = false })
    if ok then UI.hit({ x = bx, y = SHOP_Y + 14, w = 32, h = 15, act = 'speed', arg = v, key = key }) end
  end
  local n = #R.boardOf(s)
  UI.frame(x, SHOP_Y + 60, 1.5)
  if #s.wave.spawns == 0 and not s.sandbox then UI.button('leave', 0, 0, w / 1.5, '다음으로 ▶', { off = #s.queue > 0 })
  else UI.button('fight', 0, 0, w / 1.5, '전투 시작', { red = true, off = n == 0 }) end
  UI.unframe()
end

-- ───────────────────────── 샌드박스
local PAL_Y = 318 -- 팔레트 위쪽 끝
-- 위 띠: 샌드박스 · 적 강도(라운드 배율) · 그 라운드 적 불러오기 · 아군/적 수 | 설정 · 나가기
local function sandTop(s)
  G.grad('top', 0, 0, VW, TOP + 16, '#140c1c', 0.92)
  local x, cy = 8, 16 -- 단추(높이 28)를 y=2에 두고 글을 단추 가운데 줄에
  white(); Spr.icon('train', x + 8, cy, 16)
  x = x + 18
  x = x + ltxt('샌드박스', x, cy, GOLD) + 16
  x = x + ltxt('적 강도', x, cy, DIM, false) + 6
  UI.button('sRoundDown', x, 2, 26, '◀', { act = 'sRound', arg = -1 })
  x = x + 30
  x = x + ltxt(s.round .. 'R', x, cy, TXT) + 4
  x = x + G.txt(('×%.1f'):format(EN.enemyMult(s.round)), x, cy, 12, DIM, 1, { align = 'left', bold = false }) + 4
  UI.button('sRoundUp', x, 2, 26, '▶', { act = 'sRound', arg = 1 })
  x = x + 34
  local lbl = s.round .. '라운드 적 불러오기'
  local w = G.tw(lbl, true) + 28
  UI.button('sWave', x, 2, w, lbl)
  x = x + w + 12
  G.txt(('아군 %d · 적 %d'):format(#R.boardOf(s), #s.wave.spawns), x, cy, 12, DIM, 1, { align = 'left', bold = false })
  UI.button('title', VW - 88, 2, 84, '나가기')
  local stw = G.tw('설정')
  G.txt('설정', VW - 98, cy, 12, UI.isHover('settings') and GOLD or DIM, 1, { align = 'right', bold = false })
  UI.hit({ x = VW - 102 - stw, y = 2, w = stw + 8, h = TOP - 4, act = 'settings', key = 'settings' })
end

-- 왼쪽: 증강체 전부(눌러서 켜고 끄기, 이름은 설명창) · 켜진 공명 · 시너지
local function sandLeft(s)
  local y = TOP + 12
  ltxt('증강체', 10, y, GOLD)
  y = y + 10
  for i, a in ipairs(A.AUGMENTS) do -- 8개씩 22px 칸 (16px 아이콘)
    local ix, iy = 8 + ((i - 1) % 8) * 22, y + floor((i - 1) / 8) * 22
    local on = R.includes(s.augments, a.id)
    G.color('#140c1c', 0.7); lg.rectangle('fill', ix, iy, 20, 20)
    if on then G.color(RAR_C[a.rarity]); lg.rectangle('line', ix + 0.5, iy + 0.5, 19, 19) end
    white(on and 1 or 0.3); Spr.icon(a.id, ix + 10, iy + 10, 16)
    UI.hit({ x = ix, y = iy, w = 20, h = 20, act = 'sAug', arg = a.id, tip = { 'a', a.id }, key = 'sAug:' .. a.id })
  end
  y = y + math.ceil(#A.AUGMENTS / 8) * 22 + 2
  for _, r in ipairs(R.activeRes(s)) do
    white(); Spr.icon(r.id, 22, y + 8, 16)
    ltxt(G.fit(r.name, 140), 34, y + 8, GOLD)
    UI.hit({ x = 10, y = y, w = 170, h = 16, tip = { 'r', r.id }, key = 'res:' .. r.id })
    y = y + 17
  end
  synList(s, y + 4, PAL_Y - 30)
end

-- 아래: 팔레트 (아군·적·나만의 영웅·아이템 탭, 별, 적 접두사, 지우개, 비우기) · 유닛을 이 칸으로 끌면 빠진다
local function palList()
  if palTab == 'item' then
    local list = {}
    for _, it in ipairs(I.ITEMS) do list[#list + 1] = { 'item', it.id } end
    for _, it in ipairs(I.COMBOS) do list[#list + 1] = { 'item', it.id } end
    for _, it in ipairs(I.RELICS) do if R.includes(meta.seen, it.id) then list[#list + 1] = { 'item', it.id } end end
    for _, it in ipairs(I.RADIANTS) do if R.includes(meta.seen, it.id) then list[#list + 1] = { 'item', it.id } end end
    return list
  end
  local list = {}
  if palTab == 'ally' then for _, u in ipairs(U.UNITS) do if not u.custom then list[#list + 1] = { 'unit', u.id } end end
  elseif palTab == 'hero' then for _, h in ipairs(meta.heroes or {}) do if U.UNIT[h.id] then list[#list + 1] = { 'unit', h.id } end end
  else for _, e in ipairs(EN.ENEMY_LIST) do list[#list + 1] = { 'unit', e.id } end end
  return list
end
local function chip(key, x, y, w, label, on, act, arg, col)
  local hov = UI.isHover(key)
  G.color(on and '#30346d' or '#140c1c', on and 1 or 0.75); lg.rectangle('fill', x, y, w, 22)
  G.color(on and GOLD or (hov and '#597dce' or '#30346d')); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, 21)
  G.txt(label, x + w / 2, y + 11, 12, on and GOLD or (col or (hov and TXT or DIM)), 1, { bold = on })
  UI.hit({ x = x, y = y, w = w, h = 22, act = act, arg = arg, key = key })
  return w + 4
end
local function sandPalette(s)
  G.grad('bottom', 0, PAL_Y - 24, VW, VH - PAL_Y + 24, '#140c1c', 0.96)
  UI.hit({ x = 0, y = PAL_Y, w = RIGHT_X - 8, h = VH - PAL_Y, drop = 'sell', key = 'shop' })
  local nh = #(meta.heroes or {})
  local x, y = 10, PAL_Y + 2
  for _, t in ipairs({ { 'ally', '아군 유닛' }, { 'foe', '적' }, { 'hero', '나만의 영웅 ' .. nh }, { 'item', '아이템' } }) do
    x = x + chip('sTab:' .. t[1], x, y, G.tw(t[2], true) + 20, t[2], palTab == t[1], 'sTab', t[1])
  end
  x = x + 10
  for n = 1, 3 do x = x + chip('sStar:' .. n, x, y, 34, ('★'):rep(n), bStar == n, 'sStar', n) end
  x = x + 10
  x = x + chip('sErase', x, y, 60, '지우개', brush and brush.k == 'erase', 'sErase')
  x = x + chip('sClear0', x, y, 84, '아군 비우기', false, 'sClear', 0)
  chip('sClear1', x, y, 74, '적 비우기', false, 'sClear', 1)
  x, y = 10, PAL_Y + 28
  G.txt('적 접두사', x, y + 11, 12, DIM, 1, { align = 'left', bold = false })
  x = x + 62
  x = x + chip('sAff:none', x, y, 44, '없음', bAff == '', 'sAff', '')
  for _, af in ipairs(EN.AFFIXES) do x = x + chip('sAff:' .. af.id, x, y, G.tw(af.name, true) + 16, af.name, bAff == af.id, 'sAff', af.id, af.color) end
  -- 카드 격자 (휠로 넘긴다)
  local list = palList()
  local gx, gy, cs = 10, PAL_Y + 56, 54
  local cols, rows = floor((RIGHT_X - 18) / cs), floor((VH - gy) / cs)
  local maxScroll = max(0, math.ceil(#list / cols) - rows)
  palScroll = max(0, min(palScroll, maxScroll))
  if #list == 0 then
    txt(palTab == 'hero' and '아직 영웅이 없습니다. 타이틀의 나만의 영웅에서 만들 수 있습니다.' or '없음', (RIGHT_X - 8) / 2, gy + 40, DIM, { bold = false })
  end
  for i = palScroll * cols + 1, min(#list, (palScroll + rows) * cols) do
    local e = list[i]
    local k = i - 1 - palScroll * cols
    local x, y = gx + (k % cols) * cs, gy + floor(k / cols) * cs
    local key = 'pal:' .. e[2]
    local on = brush and brush.k == e[1] and brush.id == e[2]
    G.color(on and '#30346d' or '#140c1c', on and 1 or 0.7); lg.rectangle('fill', x, y, cs - 4, cs - 4)
    G.color(on and GOLD or (UI.isHover(key) and '#597dce' or '#30346d')); lg.rectangle('line', x + 0.5, y + 0.5, cs - 5, cs - 5)
    white()
    if e[1] == 'item' then Spr.icon(e[2], x + (cs - 4) / 2, y + (cs - 4) / 2, 32)
    else
      local c = Spr.cell(e[2])
      lg.setScissor(x + 1, y + 1, cs - 6, cs - 6)
      Spr.draw(e[2], 0, x + (cs - 4) / 2, y + cs - (c <= 16 and 6 or 2), c <= 16 and 48 or min(c, 72), Spr.flipFor(e[2], palTab == 'foe' and 1 or 0)) -- 16px 도트(영웅)는 3배
      lg.setScissor()
    end
    UI.hit({ x = x, y = y, w = cs - 4, h = cs - 4, act = 'sBrush', arg = { e[1], e[2] }, tip = e[1] == 'item' and { 'i', e[2] } or { 'n', e[2] }, key = key })
  end
  if maxScroll > 0 then G.txt(('휠로 넘기기 %d/%d'):format(palScroll + 1, maxScroll + 1), RIGHT_X - 12, PAL_Y + 39, 12, DIM, 1, { align = 'right', bold = false }) end
  -- 붓 안내
  local b = brush
  local msg = not b and '' or b.k == 'erase' and '지우개' or b.k == 'item' and I.ITEM[b.id].name
    or ((R.tplOf(b.id) and R.tplOf(b.id).name or '') .. ' ' .. ('★'):rep(bStar))
  G.txt(msg, BX, BY + 4 * PH + 6, 12, b and GOLD or DIM, 1, { align = 'left', bold = false })
end

function P.wheelmoved(_, y)
  if run and run.sandbox and not battle then palScroll = palScroll - (y > 0 and 1 or y < 0 and -1 or 0) end
end

-- 조합표: 기본 9종 × 9종 → 조합 아이템 (같은 재료 둘은 그 재료 효과 두 배). 칸에 올리면 설명
recipeOpen = false
recipeModal = function()
  UI.block()
  G.color('#140c1c', 0.75); lg.rectangle('fill', 0, 0, MW, MH)
  UI.hit({ x = 0, y = 0, w = MW, h = MH, act = 'recipe', key = 'recipeBg' }) -- 바깥을 누르면 닫힘
  local n, cs = #I.ITEMS, 26
  local w = (n + 1) * cs
  local x0, y0 = floor(MW / 2 - w / 2), floor((MH - (w + 72)) / 2) + 36 -- 창(높이 w+72)을 세로 가운데에
  K.panel(x0 - 14, y0 - 36, w + 28, w + 72)
  txt('조합표 · 기본 둘을 한 유닛에 → 조합', MW / 2, y0 - 14, GOLD)
  UI.hit({ x = x0 - 14, y = y0 - 36, w = w + 28, h = w + 72, key = 'recipePanel' }) -- 판 안을 눌러도 닫히지 않게
  -- 올린 칸의 가로·세로 줄과 재료를 밝힌다 (도감 조합표와 같게)
  local hk = UI.hoverKey or ''
  local hi, hj = hk:match('^rcx:(%d+):(%d+)$')
  hi, hj = tonumber(hi), tonumber(hj)
  local hr = hk:match('^rrow:(.+)$') or hk:match('^rcol:(.+)$')
  for i, a in ipairs(I.ITEMS) do
    local on = hi == i or hj == i or hr == a.id
    if on then G.color('#854c30', 0.9); lg.rectangle('fill', x0 + i * cs + 1, y0 + 1, cs - 2, cs - 2); lg.rectangle('fill', x0 + 1, y0 + i * cs + 1, cs - 2, cs - 2) end
    white(); Spr.icon(a.id, x0 + i * cs + cs / 2, y0 + cs / 2, 16)
    UI.hit({ x = x0 + i * cs, y = y0, w = cs, h = cs, tip = { 'i', a.id }, key = 'rcol:' .. a.id })
    Spr.icon(a.id, x0 + cs / 2, y0 + i * cs + cs / 2, 16)
    UI.hit({ x = x0, y = y0 + i * cs, w = cs, h = cs, tip = { 'i', a.id }, key = 'rrow:' .. a.id })
    for j, b in ipairs(I.ITEMS) do
      local c = I.recipeOf(a.id, b.id)
      local cx, cy = x0 + j * cs, y0 + i * cs
      local line = hi == i or hj == j or hr == a.id or hr == b.id
      G.color((hi == i and hj == j) and '#854c30' or (line and '#3f3f74' or ((i + j) % 2 == 0 and '#30346d' or '#1c2050')), 0.9)
      lg.rectangle('fill', cx + 1, cy + 1, cs - 2, cs - 2)
      if c then
        white((hi or hr) and not line and 0.45 or 1); Spr.icon(c.id, cx + cs / 2, cy + cs / 2, 24)
        UI.hit({ x = cx, y = cy, w = cs, h = cs, tip = { 'i', c.id }, key = 'rcx:' .. i .. ':' .. j })
      end
    end
  end
end

local function drawDrag()
  if not drag then return end
  white(0.9)
  if drag[1] == 'unit' then
    local u = R.unitById(run, drag[2])
    if u then Spr.draw(u.tpl, frameOf(u.id), UI.mx, UI.my + 22, sprSize(u.tpl), Spr.flipFor(u.tpl, 0)) end
  elseif drag[1] == 'shop' then
    local tpl = run.shop[drag[2]]
    if tpl then Spr.draw(tpl, 0, UI.mx, UI.my + 22, sprSize(tpl), Spr.flipFor(tpl, 0)) end
  elseif drag[1] == 'over' then
    overIcon(UI.mx, UI.my, 3)
    local t = UI.at(UI.mx, UI.my, function(r) return r.drop end)
    local u = t and t.drop == 'unit' and R.unitById(run, t.arg)
    if u then
      local ov, cost = R.overOf(u), R.injectCost(u)
      local msg, col
      if ov >= R.OVER.MAX then msg, col = '오버빌드는 ' .. R.OVER.MAX .. '단계까지', BAD
      elseif run.gold < cost then msg, col = '골드가 ' .. cost .. ' 필요합니다', BAD
      else msg, col = ('오버빌드 %d단계 · %d골드 · 폭주 %d%%'):format(ov + 1, cost, floor(R.overRisk(run, ov + 1) * 100 + 0.5)), '#ff9d3c' end
      local mw = G.tw(msg, true) + 12
      G.color('#140c1c', 0.85); lg.rectangle('fill', UI.mx - mw / 2, UI.my - 34, mw, 17)
      G.txt(msg, UI.mx, UI.my - 26, 12, col, 1)
    end
  else
    local it = run.items[drag[2]]
    if it then Spr.icon(it, UI.mx, UI.my, 48) end
    -- 유닛 위에 대면: 회수 / 조합 결과 / 그냥 장착을 미리 보여 준다
    local t = UI.at(UI.mx, UI.my, function(r) return r.drop end)
    local u = it and t and t.drop == 'unit' and R.unitById(run, t.arg)
    if u then
      local msg, col
      if it == I.REMOVER then msg, col = #u.items > 0 and '아이템 모두 회수' or '회수할 아이템 없음', #u.items > 0 and SKY or DIM
      else
        local items = {}
        for k, v in ipairs(u.items) do items[k] = v end
        items[#items + 1] = it
        local nx = I.combine(items)
        local made
        for _, v in ipairs(nx) do
          local had = false
          for _, w in ipairs(u.items) do if w == v then had = true end end
          if not had and I.ITEM[v].from then made = v end
        end
        local cap = R.itemCap(run, u)
        if #nx > cap then msg, col = '아이템은 ' .. cap .. '개까지', BAD
        elseif made then msg, col = '조합 → ' .. I.ITEM[made].name, GOLD
        else msg, col = '장착', TXT end
      end
      local mw = G.tw(msg, true) + 12 -- 유닛 그림 위에 겹치므로 어두운 바탕을 깐다
      G.color('#140c1c', 0.85); lg.rectangle('fill', UI.mx - mw / 2, UI.my - 34, mw, 17)
      G.txt(msg, UI.mx, UI.my - 26, 12, col, 1)
    end
  end
end

local function drawGhosts()
  for _, g in ipairs(ghosts) do
    local to = tokPos[g.to]
    if to then
      local p = g.t / 0.32
      local e = p * p
      white(1 - p * 0.8)
      local x, y = g.x + (to[1] - g.x) * e, g.y + (to[2] - g.y) * e
      local k = 1 - 0.6 * p
      Spr.draw(g.tpl, 0, x, y + 20 * k, sprSize(g.tpl), false, k, k)
    end
  end
end

-- ───────────────────────── 창
local CW, CH = K.CARD_W, K.CARD_H

-- 카드 줄: n장을 가운데 정렬. 고르는 중이면 고른 카드는 빛나고 나머지는 가라앉는다
local function cardRow(n, y, gap)
  gap = gap or 10
  local x0 = floor(MW / 2 - (n * CW + (n - 1) * gap) / 2)
  return function(i) return x0 + (i - 1) * (CW + gap), y end
end
local function cardFx(key)
  if not picking then return 0, 1 end
  local p = min(1, picking.t / 0.43)
  if picking.key == key then return -6 * p, 1 end
  return 18 * p, 1 - p
end
local function cardHit(key, x, y, act, arg, tip)
  UI.hit({ x = x, y = y, w = CW, h = CH, act = act, arg = arg, key = key, tip = tip })
end
local function modalTitle(title, sub)
  K.banner(title, MW / 2, 2, max(240, G.tw(title, true, 24) + 80))
  if sub then
    local w = G.tw(sub, false, SM) + 24
    G.color('#140c1c', 0.85); lg.rectangle('fill', MW / 2 - w / 2, 49, w, 15)
    G.txt(sub, MW / 2, 56, SM, DIM, 1, { bold = false })
  end
end
local function cardText(x, y, title, tc, desc, top)
  if top then G.txt(top, x + CW / 2, y + 18, SM, DIM, 1, { bold = false }) end
  G.txt(G.fit(title, CW - 32), x + CW / 2, y + 98, 12, tc or TXT, 1)
  if desc then G.para(desc, x + 18, y + 110, CW - 36, SM, TXT, 1, { align = 'center', lead = 10 }) end
end

local function augModal(s)
  local gold = s.queue[1] == 'goldaug'
  local theme = s.queue[1] == 'theme' and s.themeOrigins
  modalTitle(theme and '테마 선택' or gold and '정예 조우 보상' or '증강체 선택',
    not theme and not gold and s.pity > 0 and '역전의 기회 — 실버 등급이 거의 나오지 않습니다' or nil)
  local pos = cardRow(#s.augChoices, 70, #s.augChoices > 3 and 8 or 12)
  for i, id in ipairs(s.augChoices) do
    local a = A.AUG[id]
    local x, y = pos(i)
    local key = 'pickAug:' .. id
    local dy, al = cardFx(key)
    y = y + dy
    local now, later = {}, {}
    for _, r in ipairs(A.RESONANCES) do
      if r.pair[1] == id or r.pair[2] == id then
        local o = r.pair[1] == id and r.pair[2] or r.pair[1]
        if R.includes(s.augments, o) then now[#now + 1] = r
        elseif not A.AUG[o].locked or R.includes(s.unlocked, 'a_' .. o) then later[#later + 1] = { r = r, o = o } end
      end
    end
    local hov = UI.isHover(key) or (picking and picking.key == key)
    white(al)
    K.card(a.rarity, x, y, (hov or #now > 0) and RAR_C[a.rarity], al)
    if #now > 0 then lg.setBlendMode('add'); G.color(GOLD, (0.15 + 0.1 * sin(clock * 5)) * al); lg.rectangle('fill', x + 6, y + 6, CW - 12, CH - 12); lg.setBlendMode('alpha') end
    for k, tr in ipairs(a.fit or {}) do white(al); Spr.icon(tr, k == 1 and x + 32 or x + CW - 32, y + 24, 16) end -- 모서리 장식 안쪽
    white(al); Spr.icon(id, x + CW / 2, y + 56, 64) -- 64px 그림 1:1 (틀 1.5배 → 화소 3칸)
    G.txt(G.fit(a.name, CW - 32), x + CW / 2, y + 98, 12, RAR_C[a.rarity], al)
    G.para(a.desc, x + 18, y + 110, CW - 36, SM, TXT, al, { align = 'center', lead = 10 })
    -- 테마 고르기: 카드 아래에 이 원정의 출신 넷 (두 줄)
    local os = theme and theme[id] or {}
    local cw = { 0, 0 } -- 열마다 가장 긴 칸 (아이콘 16 + 이름)
    for k, o in ipairs(os) do local c = (k - 1) % 2 + 1; cw[c] = max(cw[c], 19 + G.tw(T.TRAITS[o].name, true, SM)) end
    local ox0 = x + CW / 2 - (cw[1] + 12 + cw[2]) / 2
    for k, o in ipairs(os) do
      local c = (k - 1) % 2
      local ox, oy = ox0 + 8 + c * (cw[1] + 12), y + CH + 11 + floor((k - 1) / 2) * 18
      white(al); Spr.icon(o, ox, oy, 16)
      G.txt(T.TRAITS[o].name, ox + 11, oy, SM, T.TRAITS[o].color, al, { align = 'left' })
    end
    -- 공명 표시는 카드 아래
    local hy = y + CH + 4
    for _, r in ipairs(now) do
      white(al); Spr.icon(r.id, x + 10, hy + 7, 16)
      G.txt(G.fit('공명 발동! ' .. r.name, CW - 22, SM), x + 20, hy + 7, SM, GOLD, al, { align = 'left' })
      hy = hy + 16
    end
    for _, l in ipairs(later) do
      if hy > y + CH + 36 then break end
      local known = R.includes(meta.found, l.r.id)
      white(al); Spr.icon(l.o, x + 10, hy + 7, 16)
      G.txt(G.fit(A.AUG[l.o].name .. ' → ' .. (known and l.r.name or '？？？'), CW - 22, SM, false), x + 20, hy + 7, SM, DIM, al, { align = 'left', bold = false })
      hy = hy + 16
    end
    cardHit(key, x, y, 'pickAug', id, { 'a', id })
  end
  UI.button('rerollAug', MW / 2 - 70, 316, 140, '새로고침 ' .. s.augRerolls .. '회', { off = s.augRerolls <= 0 })
end

local function cmdModal(s)
  modalTitle('사령관 선택', s.daily and ('일일 도전 ' .. s.daily) or nil)
  local list = s.cmdChoices or {}
  local pos = cardRow(#list, 76)
  for i, id in ipairs(list) do
    local c = C.CMD[id]
    local x, y = pos(i)
    local key = 'pickCmd:' .. id
    local dy, al = cardFx(key)
    y = y + dy
    white(al)
    K.card(c.active and 2 or 1, x, y, UI.isHover(key) and GOLD, al)
    local im = Tip.portrait(Tip.cmdArt(id))
    if im then white(al); lg.draw(im, x + CW / 2 - 32, y + 24) end
    G.txt(c.active and ('능력 · 라운드마다 ' .. c.active.cost .. '골드') or '패시브', x + CW / 2, y + 18, SM, DIM, al, { bold = false })
    G.txt(c.name, x + CW / 2, y + 98, 12, GOLD, al)
    G.para(c.desc, x + 18, y + 110, CW - 36, SM, TXT, al, { align = 'center', lead = 10 })
    cardHit(key, x, y, 'pickCmd', id)
  end
end

local DOOR = {
  fight = { ic = 'wave', name = '전투', desc = '평범한 전투. 이기면 전리품과 문 보너스.', r = 1 },
  elite = { ic = 'elite', name = '정예 조우', desc = ('적 전원 ×%s, 둘은 접두사. 이기면 골드 증강체를 하나 더 고른다.'):format(R.ELITE_ROOM), r = 2 },
  treasure = { ic = 'gold', name = '보물 창고', desc = '적 둘과 보물 고블린 셋. 도망치기 전에 잡을수록 골드.', r = 2 },
  shop = { ic = 'shop6', name = '떠돌이 상인', desc = '전투 없음. 아이템과 증강체를 골드로 판다.', r = 1 },
  rest = { ic = 'life', name = '휴식처', desc = '전투 없음. 생명 +1, 전원 단련, 지휘 경험치 중 하나.', r = 1 },
  event = { ic = 'codex', name = '사건 ?', desc = '전투 없음. 무슨 일이 기다리는지는 들어가 봐야 안다.', r = 3 },
}
-- 문 카드 윗줄: 만날 적의 전투력과 예상 승률. 못 재면(전투 없는 방·확장 꺼짐) false
function POWER.door(i, x, y, al)
  local j = POWER.lib and POWER.doors.list[i]
  if not j then return false end
  local p = POWER.lib.winRate(j)
  G.txt(('적 %s · %s'):format(POWER.lib.fmt(j.e), POWER.lib.say(run, p)), x + CW / 2, y + 18, SM, p and POWER.C[POWER.lib.grade(p)] or DIM, al)
  return true
end
local function pathModal(s)
  if s.map and s.paths[1] and s.paths[1].mz then return require('ui.map').draw(s, { door = DOOR, power = POWER, picking = picking, title = modalTitle }) end -- 확장: 지역 지도
  modalTitle('갈림길 — ' .. (s.round + 1) .. '라운드')
  local pos = cardRow(#s.paths, 76)
  for i, d in ipairs(s.paths) do
    local k = DOOR[d.kind]
    local x, y = pos(i)
    local key = 'pickPath:' .. i
    local dy, al = cardFx(key)
    y = y + dy
    white(al)
    K.card(k.r, x, y, UI.isHover(key) and RAR_C[k.r], al)
    if not POWER.door(i, x, y, al) then G.txt(R.includes(R.PEACE, d.kind) and '전투 없음' or '전투 있음', x + CW / 2, y + 18, SM, DIM, al, { bold = false }) end
    white(al); Spr.icon(k.ic, x + CW / 2, y + 56, 64)
    G.txt(k.name, x + CW / 2, y + 98, 12, GOLD, al)
    G.para(k.desc, x + 18, y + 110, CW - 36, SM, TXT, al, { align = 'center', lead = 10 })
    if d.bonus then G.para('보너스: ' .. R.bonusText(d.bonus), x + 18, y + CH - 40, CW - 36, SM, GOOD, al, { align = 'center', lead = 10, bold = true }) end
    cardHit(key, x, y, 'pickPath', i)
  end
end

local function rewardBody(s, r, x, y, al)
  if r.kind == 'unit' then
    local t = U.UNIT[r.tpl]
    local full = (r.star == 1 and not R.canAdd(s, r.tpl)) or (r.star > 1 and #R.benchOf(s) >= R.BENCH and #R.boardOf(s) >= R.slotsOf(s))
    G.txt('영입', x + CW / 2, y + 18, SM, DIM, al, { bold = false })
    white(al); Spr.draw(r.tpl, frameOf(1), x + CW / 2, y + 80, sprSize(r.tpl) * 2 / 3, Spr.flipFor(r.tpl, 0)) -- 틀 1.5배라 2/3로 (화면에서 1:1)
    G.txt(t.name, x + CW / 2, y + 92, 12, TXT, al)
    if r.star >= 2 then G.pips(r.star, x + CW / 2 - (r.star - 1) * 3, y + 104, G.STAR_C[r.star], 1, al) end
    -- 특성 줄: 아이콘 + 이름을 글자 폭대로 이어 놓고 가운데 정렬
    local ws, tot = {}, 0
    for k, tr in ipairs(t.traits) do ws[k] = 18 + G.tw(T.TRAITS[tr].name, true, SM); tot = tot + ws[k] + (k > 1 and 8 or 0) end
    local tx = x + CW / 2 - tot / 2
    for k, tr in ipairs(t.traits) do
      white(al); Spr.icon(tr, tx + 8, y + 108, 16)
      G.txt(T.TRAITS[tr].name, tx + 18, y + 108, SM, T.TRAITS[tr].color, al, { align = 'left' })
      tx = tx + ws[k] + 8
    end
    G.para(t.skillName .. ' — ' .. t.skillDesc, x + 18, y + 120, CW - 36, SM, full and DIM or TXT, al, { align = 'center', lead = 10 })
    if full then G.txt('가득 차면 골드로 바뀜', x + CW / 2, y + CH - 16, 12, BAD, al) end
    return { 't', r.tpl, r.star }
  elseif r.kind == 'gold' then
    G.txt('보물', x + CW / 2, y + 18, SM, DIM, al, { bold = false })
    white(al); Spr.icon('gold', x + CW / 2, y + 56, 64)
    cardText(x, y, '+' .. r.n .. ' 골드', GOLD, '상점을 더 돌리거나 비싼 유닛을 사세요.')
  elseif r.kind == 'item' then
    local it = I.ITEM[r.ids[1]]
    local new = it.tier and not R.includes(meta.seen, r.ids[1])
    G.txt((Tip.TIER_NAME[it.tier or ''] or '장비') .. (new and ' · 처음' or ''), x + CW / 2, y + 18, SM, new and GOLD or DIM, al, { bold = false })
    local n = #r.ids
    for k, id in ipairs(r.ids) do
      white(al)
      Spr.icon(id, x + CW / 2 + (k - (n + 1) / 2) * 52, y + 56, n > 1 and 32 or 64)
    end
    local names, descs = {}, {}
    for _, id in ipairs(r.ids) do names[#names + 1] = I.ITEM[id].name; if not I.ITEM[id].tool then descs[#descs + 1] = I.ITEM[id].desc end end
    local ny = 110
    if n > 1 then -- 두 개면 이름이 한 줄에 들어가지 않아 두 줄까지
      ny = 92 + G.para(table.concat(names, ' + '), x + 16, y + 91, CW - 32, 12, TXT, al, { align = 'center', lead = 14 }) + 3
    else G.txt(G.fit(names[1], CW - 32), x + CW / 2, y + 98, 12, TXT, al) end
    G.para(table.concat(descs, ' / '), x + 18, y + ny, CW - 36, SM, TXT, al, { align = 'center', lead = 10 })
    return n == 1 and { 'i', r.ids[1] } or nil
  elseif r.kind == 'train' then
    G.txt('단련', x + CW / 2, y + 18, SM, DIM, al, { bold = false })
    white(al); Spr.icon('train', x + CW / 2, y + 56, 64)
    cardText(x, y, ('전원 +%d%%'):format(floor(r.n * 100 + 0.5)), GOOD, '지금 배치된 모든 유닛의 공격력·체력이 영구히 올라갑니다.')
  else
    G.txt('지휘력', x + CW / 2, y + 18, SM, DIM, al, { bold = false })
    white(al); Spr.icon('slot', x + CW / 2, y + 56, 64)
    cardText(x, y, '배치 칸 +1', SKY, '이번 원정 내내 한 명 더 내보낼 수 있습니다.')
  end
end

local FORGE = {
  relic = { '보물 모루' },
  radiant = { '찬란한 무기고' },
}
local function rewardModal(s)
  local rare = s.last and s.last.kind ~= 'normal'
  local f = s.forge and FORGE[s.forge]
  modalTitle(f and f[1] or (rare and '정예 전리품' or '전리품'))
  local pos = cardRow(#s.rewardChoices, 76)
  for i, r in ipairs(s.rewardChoices) do
    local x, y = pos(i)
    local key = 'pickReward:' .. i
    local dy, al = cardFx(key)
    y = y + dy
    white(al)
    local rr = (r.kind == 'unit' and r.star > 1 or s.forge) and 3 or (r.kind == 'item' and I.ITEM[r.ids[1]].tier) and 3 or (rare and 2 or 1)
    K.card(rr, x, y, UI.isHover(key) and RAR_C[rr], al)
    local tip = rewardBody(s, r, x, y, al)
    cardHit(key, x, y, 'pickReward', i, tip)
  end
end

local function roomModal(s)
  local k = s.room and s.room.kind
  if k == 'shop' then
    modalTitle('떠돌이 상인', '골드 ' .. s.gold)
    local cards, tools = {}, {}
    for i, o in ipairs(s.offers or {}) do local t = o.kind == 'tool' and tools or cards; t[#t + 1] = i end
    local pos = cardRow(#cards, 70, 8)
    -- 도구 선반 (물약·회수기): 카드 아래 작은 칸
    local tw = 176
    local tx0 = floor(MW / 2 - (#tools * tw + (#tools - 1) * 8) / 2)
    for k, i in ipairs(tools) do
      local o, x, y = s.offers[i], tx0 + (k - 1) * (tw + 8), 268
      local key = 'buyOffer:' .. i
      local al = o.sold and 0.4 or 1
      K.tooltip(x, y, tw, 30) -- 높이 30 칸에 모서리 24 돌 틀을 쓰면 글자가 틀에 닿는다
      if UI.isHover(key) and not o.sold then lg.setBlendMode('add'); G.color('#ffffff', 0.1); lg.rectangle('fill', x + 4, y + 4, tw - 8, 22); lg.setBlendMode('alpha') end
      white(al); Spr.icon(o.id, x + 20, y + 15, 16)
      G.txt(G.fit(I.ITEM[o.id].name, tw - 96), x + 32, y + 15, 12, TXT, al, { align = 'left' })
      G.txt(o.sold and '판매됨' or (o.price .. '골드'), x + tw - 12, y + 15, 12, o.sold and DIM or s.gold < o.price and BAD or GOLD, 1, { align = 'right' })
      UI.hit({ x = x, y = y, w = tw, h = 30, act = not o.sold and 'buyOffer' or nil, arg = i, key = key, tip = { 'i', o.id } })
    end
    for k, i in ipairs(cards) do
      local o = s.offers[i]
      local x, y = pos(k)
      local key = 'buyOffer:' .. i
      local al = o.sold and 0.4 or 1
      local rr = o.kind == 'aug' and A.AUG[o.id].rarity or (I.ITEM[o.id].from and 2 or 1)
      white(al)
      K.card(rr, x, y, not o.sold and UI.isHover(key) and RAR_C[rr], al)
      local name, desc = (o.kind == 'aug' and A.AUG[o.id] or I.ITEM[o.id]).name, (o.kind == 'aug' and A.AUG[o.id] or I.ITEM[o.id]).desc
      G.txt(o.kind == 'aug' and '증강체' or I.ITEM[o.id].from and '조합 아이템' or '아이템', x + CW / 2, y + 18, SM, DIM, al, { bold = false })
      white(al); Spr.icon(o.id, x + CW / 2, y + 56, 64)
      G.txt(G.fit(name, CW - 32), x + CW / 2, y + 98, 12, TXT, al)
      G.para(desc, x + 18, y + 110, CW - 36, SM, TXT, al, { align = 'center', lead = 10 })
      G.txt(o.sold and '판매됨' or (o.price .. '골드'), x + CW / 2, y + CH - 16, 12, o.sold and DIM or s.gold < o.price and BAD or GOLD, 1)
      UI.hit({ x = x, y = y, w = CW, h = CH, act = not o.sold and 'buyOffer' or nil, arg = i, key = key, tip = { o.kind == 'aug' and 'a' or 'i', o.id } })
    end
    UI.button('leaveShop', MW / 2 - 60, #tools > 0 and 312 or 290, 120, '나가기')
  elseif k == 'rest' then
    modalTitle('휴식처')
    local pos = cardRow(#R.REST, 76)
    for i, r in ipairs(R.REST) do
      local x, y = pos(i)
      local key = 'rest:' .. r.id
      local full = r.id == 'life' and s.lives >= s.maxLives
      local al = full and 0.45 or 1
      white(al)
      K.card(1, x, y, not full and UI.isHover(key) and RAR_C[1], al)
      white(al); Spr.icon(r.id == 'life' and 'heart' or r.id == 'train' and 'train' or 'xp', x + CW / 2, y + 56, 64)
      G.txt(r.name, x + CW / 2, y + 98, 12, GOLD, al)
      G.para(r.desc .. (full and ' (생명이 가득함)' or ''), x + 18, y + 110, CW - 36, SM, TXT, al, { align = 'center', lead = 10 })
      UI.hit({ x = x, y = y, w = CW, h = CH, act = 'rest', arg = r.id, key = key })
    end
  else
    local ev = EV.EVENT[s.room and s.room.event or '']
    if not ev then return end
    modalTitle(ev.name)
    local art = image('assets/art/ev_' .. ev.id .. '.png')
    local ax, ay = 14, 54
    if art then
      local k = 320 / art:getWidth()
      white(); lg.draw(art, ax, ay, 0, k); G.color('#8595a1', 0.6); lg.rectangle('line', ax - 0.5, ay - 0.5, 321, art:getHeight() * k + 1)
    end
    local th = G.paraH(ev.text, 258, SM, { lead = 10 })
    K.tooltip(344, ay, 282, th + 22)
    G.para(ev.text, 356, ay + 10, 258, SM, TXT, 1, { lead = 10 })
    for i, c in ipairs(ev.choices) do
      local no = R.eventCan(s, i)
      local y = 242 + (i - 1) * 30
      local key = 'eventPick:' .. i
      UI.button(key, 14, y, 160, c.label, { off = no ~= nil, act = 'eventPick', arg = i, red = not no and c.label ~= '지나친다' })
      local d = no or c.desc
      local two = G.paraH(d, 440, SM, { lead = 10 }) > 10
      G.para(d, 184, y + (two and 1 or 7), 440, SM, no and BAD or TXT, 1, { lead = 10 })
    end
  end
end

local COUNT = {
  arcburst = { 'arcburst', '마력 폭발' }, treasure = { 'gold', '보물 고블린 처치' }, escaped = { 'gold', '보물 고블린 도망' },
  rebirth = { 'flameblade', '불사조 부활' }, ring = { 'ring', '쌍둥이 반지' }, rune = { 'rune', '폭발 룬' }, undead = { 'undead', '망령 부활' },
  res_bomb = { 'res_bomb', '망자의 폭탄' },
}
local function summaryModal(s)
  local sm = s.last
  local sub = ('%s · %.1f초'):format(sm.label, sm.time) .. ((sm.win or s.sandbox) and '' or ' · 생명 -1 · 다음 증강체 등급 ↑, 골드 +2')
    .. ((sm.growth or 0) ~= 0 and (' · 성장 +%d%%'):format(floor(sm.growth * 100 + 0.5)) or '')
    .. ' · 최대 일격 ' .. Arena.fmt(sm.maxHit) -- 표 밖에 따로 두면 판 위에 떠서 안 읽힌다
  modalTitle(sm.win and '승리!' or '패배…', G.fit(sub, 600, SM, false))
  local top = 1
  for _, d in ipairs(sm.dmg) do top = max(top, d.v) end
  local x0, y0 = 120, 70
  K.tooltip(x0 - 12, y0 - 6, 424, min(8, #sm.dmg) * 21 + 10)
  for i, d in ipairs(sm.dmg) do
    if i > 8 then break end
    local y = y0 + (i - 1) * 21
    white(); Spr.draw(d.id, 0, x0 + 10, y + 20, sprSize(d.id) * 0.3, Spr.flipFor(d.id, 0)) -- 표 한 줄(21)에 들어가게 줄인다
    local nm = d.name .. (d.star > 0 and (' ' .. stars(d.star)) or '') .. (d.n > 1 and (' ×' .. d.n) or '')
    G.txt(G.fit(nm, 124), x0 + 26, y + 10, 12, i == 1 and sm.win and GOLD or TXT, 1, { align = 'left' })
    local bw = 180
    G.color('#30346d'); lg.rectangle('fill', x0 + 156, y + 5, bw, 10)
    G.color(i == 1 and sm.win and GOLD or SKY); lg.rectangle('fill', x0 + 156, y + 5, floor(bw * d.v / top + 0.5), 10)
    txt(Arena.fmt(d.v), x0 + 396, y + 10, TXT, { align = 'right' })
  end
  local y = y0 + min(8, #sm.dmg) * 21 + 10
  local list = {}
  for k, v in pairs(sm.counts) do if v > 0 and (k ~= 'manasurge') then list[#list + 1] = { k, v } end end
  table.sort(list, function(a, b) return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1]) end)
  local cx = 110
  for i, e in ipairs(list) do
    if i > 5 then break end
    local c = COUNT[e[1]] or (A.AUG[e[1]] and { e[1], A.AUG[e[1]].name }) or { nil, e[1] }
    local label = c[2] .. ' ×' .. e[2]
    if c[1] then white(); Spr.icon(c[1], cx + 8, y + 8, 16); cx = cx + 18 end
    cx = cx + ltxt(label, cx, y + 8, SKY) + 12
  end
  if sm.loot > 0 then ltxt('보물 고블린 +' .. sm.loot .. ' 골드', 110, #list > 0 and y + 26 or y + 8, GOLD) end
  UI.button('continue', MW / 2 - 70, 318, 140, s.sandbox and '다시 배치  Space' or '계속  Space')
end

local function endModal(s)
  local win = s.over == 'win'
  local art = image(win and 'assets/art/victory.png' or 'assets/art/defeat.png')
  if art then white(); lg.draw(art, 0, 0, 0, MW / art:getWidth(), MH / art:getHeight()) end -- 불투명하게 (반투명이면 밑의 준비 화면이 비친다)
  G.color('#140c1c', art and 0.65 or 0.55); lg.rectangle('fill', 0, 0, MW, MH)
  modalTitle(s.endless and '무한 원정 끝' or win and '원정 성공!' or '원정 실패')
  txt(s.endless and (s.round .. '라운드까지 버텼습니다 · 무한 원정 최고 ' .. meta.endless .. '라운드') or win and '심연의 군주가 쓰러졌습니다.' or (s.round .. '라운드에서 쓰러졌습니다.'), MW / 2, 66, TXT)
  local stat = ('승리 %d · 정예 %d · 최대 일격 %s'):format(s.stats.won, s.stats.elite, Arena.fmt(s.stats.bestHit))
  if s.cmd then stat = C.CMD[s.cmd].name .. ' · ' .. stat end
  G.txt(stat, MW / 2, 88, SM, DIM, 1, { bold = false })
  local list = {}
  for _, id in ipairs(s.augments) do list[#list + 1] = { id, { 'a', id } } end
  for _, r in ipairs(R.activeRes(s)) do list[#list + 1] = { r.id, { 'r', r.id } } end
  -- 가진 증강체·보물: 한 줄에 다 안 들어가면 작은 아이콘으로 줄을 바꿔 모두 보인다
  local big = #list <= 16
  local isz, step = big and 32 or 16, big and 36 or 22 -- 16px 그림은 틀 1.5배로 화소 3칸
  local per = big and 16 or 26
  local rows = math.max(1, math.ceil(#list / per))
  for i, e in ipairs(list) do
    local row, col = floor((i - 1) / per), (i - 1) % per
    local n = math.min(per, #list - row * per)
    local x = MW / 2 - n * step / 2 + col * step
    local y = 122 + row * step - (rows - 1) * (big and 0 or 6)
    white(); Spr.icon(e[1], x + step / 2, y, isz)
    UI.hit({ x = x + (step - isz) / 2, y = y - isz / 2, w = isz, h = isz, tip = e[2], key = 'endaug:' .. i })
  end
  local dy = (rows - 1) * step - (rows - 1) * (big and 0 or 6) -- 줄이 늘어난 만큼 아래를 민다
  if s.seed then G.txt('시드 ' .. R.seedCode(s.seed), MW / 2, 152 + dy, SM, DIM, 1, { bold = false }) end
  local heat = H.heatOf(s.heat)
  local st = '+' .. earned .. ' 별조각'
  local sx = MW / 2 - (32 + 6 + G.tw(st, true)) / 2 -- 아이콘 32 + 6 + 글을 한 묶음으로 가운데
  white(); Spr.icon('shard', sx + 16, 176 + dy, 32)
  ltxt(st, sx + 38, 176 + dy, GOLD)
  local rn = ''
  if rankUp then
    local RK = require 'core.data.ranks'
    local who, a, b = rankUp[1], rankUp[2], rankUp[3]
    local _, at = RK.levelOf(Meta.cmdOf(meta, who).xp)
    rn = (' · %s Lv %s'):format(require('core.data.scenes').WHO[who] or who, a < b and (a .. ' → ' .. b) or b)
      .. (b < RK.MAX_LV and (' (다음까지 %d)'):format(math.max(0, at + RK.need(b) - Meta.cmdOf(meta, who).xp)) or '')
  end
  G.txt((heat > 0 and ('위험도 %d ×%.1f · '):format(heat, H.shardMult(heat)) or '') .. '보유 ' .. meta.shards .. rn, MW / 2, 196 + dy, SM, rankUp and rankUp[2] < rankUp[3] and GOLD or DIM, 1, { bold = false })
  local y = 230 + dy
  if hallOut and hallOut.pts > 0 then -- 전당: 기록을 남겼고 점수가 올랐다
    local Hall = require 'core.hall'
    local _, rk = Hall.rank(meta)
    local hs = '전당에 기록을 남겼습니다 · 점수 +' .. hallOut.pts .. (hallOut.restored > 0 and (' (되찾은 기록 ' .. hallOut.restored .. ')') or '') .. ' · ' .. rk[2] .. (hallOut.up and ' 승급!' or '')
    G.txt(hs, MW / 2, 212 + dy, SM, hallOut.up and GOLD or SKY, 1, { bold = false })
    y = y + 6
  end
  if win and not s.endless and Story.feat(meta, 'endless') then
    UI.button('endless', MW / 2 - 90, y, 180, '무한 원정 계속', { red = true })
    G.para('이 빌드 그대로 16라운드부터. 적은 라운드마다 ×1.3 이상 강해지고 60초 안에 다 쓰러뜨려야 이깁니다.', MW / 2 - 200, y + 32, 400, SM, DIM, 1, { align = 'center', lead = 10 })
    y = y + 70
  end
  if s.daily then -- 일일 도전: 결과 글을 클립보드로 (친구와 견주기)
    UI.button('share', MW / 2 - 90, y, 180, '결과 복사')
    y = y + 36
  end
  UI.button('new', MW / 2 - 70, y, 140, '한 판 더!', { red = not win or s.endless ~= nil })
  if not P.noSave then -- 자동 진행은 타이틀·상점으로 나가지 않는다
    UI.button('store', MW / 2 - 70 - 112, y, 104, '상점', { off = not Story.feat(meta, 'store') })
    UI.button('title', MW / 2 + 78, y, 104, '타이틀')
  end
end

-- 공명 컷인: 두 증강체가 가운데서 부딪쳐 공명이 깨어난다
local function drawBondCut(c)
  local t, bd = c.t, c.bond
  local a = min(1, t / 0.15, ((c.dur or 3.4) - t) / 0.3)
  local y = VH / 2
  G.color('#140c1c', 0.6 * a); lg.rectangle('fill', 0, 0, VW, VH)
  G.gradRect(0, y - 80, VW, 160, true, { { 0, '#0b0614', 0 }, { 0.15, '#0b0614', a }, { 0.85, '#0b0614', a }, { 1, '#0b0614', 0 } })
  local e = 1 - (1 - min(1, t / 0.4)) ^ 3
  local n = #bd.units
  local cx = VW / 2 - 160
  -- 인연 유닛이 양쪽에서 모여든다
  for k, id in ipairs(bd.units) do
    local tx = cx + (k - (n + 1) / 2) * 62
    local sx = k <= n / 2 and -80 or VW + 80
    if n % 2 == 1 and k == (n + 1) / 2 then sx = tx end -- 셋이면 가운데는 제자리에서 나타난다
    white(a * (sx == tx and e or 1)); Spr.draw(id, frameOf(k), sx + (tx - sx) * e, y + 40, sprSize(id), Spr.flipFor(id, 0))
  end
  -- 대화: 한 줄씩 말한 유닛 머리 위 말풍선
  for k, l in ipairs(c.talk or {}) do
    local t0 = TALK0 + TALK * (k - 1)
    if t >= t0 and t < t0 + TALK then
      local ba = a * min(1, (t - t0) / 0.15, (t0 + TALK - t) / 0.15)
      local ui
      for i, id in ipairs(bd.units) do if id == l[1] then ui = i end end
      local ux = cx + ((ui or 1) - (n + 1) / 2) * 62
      local w = G.tw(l[2], false) + 20
      local bx = max(8, min(VW - 8 - w, ux - w / 2))
      local by = y - 74
      G.color('#deeed6', 0.95 * ba); lg.rectangle('fill', bx, by, w, 22)
      lg.polygon('fill', ux - 6, by + 22, ux + 6, by + 22, ux, by + 30)
      G.color('#442434', ba); lg.rectangle('line', bx + 0.5, by + 0.5, w - 1, 21)
      G.txt(l[2], bx + 10, by + 11, 12, '#442434', ba, { align = 'left', stroke = false, bold = false })
    end
  end
  if t > 0.4 then
    local p = min(1, (t - 0.4) / 0.25)
    lg.setBlendMode('add'); G.color(GOLD, (1 - p) * 0.8 * a); G.radial(G.glow, cx, y, 40 + 110 * p); lg.setBlendMode('alpha')
    local tx = cx + n * 31 + 30
    G.txt(c.isNew and '숨은 인연 발견' or '인연', tx, y - 40, 12, '#ff9d3c', a * p, { align = 'left', bold = false })
    G.txt(bd.name, tx, y - 16, 24, GOLD, a * p, { align = 'left' })
    G.para(bd.desc, tx, y + 6, 300, 12, TXT, a * p, { lead = 14 })
  end
end

-- 화면 찍기 시험용: 컷인을 t초 시점으로 (t가 nil이면 지운다)
function P.cutAt(t) if t then for _, c in ipairs(cuts) do c.t = t end else cuts = {} end end

local function drawCut(c)
  if c.zone then return require('ui.map').drawZoneCut(c, run, VW, VH) end
  if c.bond then return drawBondCut(c) end
  local t, r = c.t, c.r
  local a = min(1, t / 0.15, (3.4 - t) / 0.3)
  local y = VH / 2
  G.color('#140c1c', 0.6 * a); lg.rectangle('fill', 0, 0, VW, VH)
  G.gradRect(0, y - 70, VW, 140, true, { { 0, '#0b0614', 0 }, { 0.15, '#0b0614', a }, { 0.85, '#0b0614', a }, { 1, '#0b0614', 0 } })
  local meet = min(1, t / 0.35)
  local e = 1 - (1 - meet) ^ 3
  local cx = VW / 2 - 150
  local fade = a * max(0, 1 - max(0, t - 0.4) / 0.25)
  if fade > 0 then
    white(fade); Spr.icon(r.pair[1], -40 + (cx - 30 + 40) * e, y, 64)
    white(fade); Spr.icon(r.pair[2], VW + 40 - (VW + 40 - (cx + 30)) * e, y, 64)
  end
  if t > 0.35 then
    local p = min(1, (t - 0.35) / 0.25)
    lg.setBlendMode('add'); G.color(GOLD, (1 - p) * 0.9 * a); G.radial(G.glow, cx, y, 30 + 90 * p); lg.setBlendMode('alpha')
    white(a * p); Spr.icon(r.id, cx, y, 64)
    G.txt(c.isNew and '새 공명 발견' or '공명 발동', cx + 48, y - 40, 12, SKY, a * p, { align = 'left', bold = false })
    G.txt(r.name, cx + 48, y - 16, 24, GOLD, a * p, { align = 'left' })
    G.para(r.desc, cx + 48, y + 6, 300, 12, TXT, a * p, { lead = 14 })
  end
end

-- ───────────────────────── 전투 화면 위아래 띠
local function battleHud()
  local b, s = battle, run
  G.color('#140c1c', 0.92); lg.rectangle('fill', 0, 0, VW, FIELD.y)
  G.txt(('R%d · %s'):format(s.round, s.wave.label), 8, 6, 12, s.wave.kind == 'normal' and TXT or GOLD, 1, { align = 'left', valign = 'top' })
  local ot = b:overtime()
  local clockT = ('%.1f%s초'):format(b.t, b.limit ~= 0 and (' / ' .. b.limit) or '') .. (ot > 1 and (' · 격노 ×%.1f'):format(ot) or '')
  G.txt(clockT, VW - 8, 6, 12, (ot > 1 or (b.limit ~= 0 and b.limit - b.t < 10)) and BAD or DIM, 1, { align = 'right', valign = 'top', bold = false })
  if s.wave.hint then G.txt(G.fit(s.wave.hint, VW - 140, 12, false), 8, 22, 12, DIM, 1, { align = 'left', valign = 'top', bold = false }) end
  for _, f in ipairs(b.fighters) do
    if f.boss and f.alive then
      local bw, bx, by = 300, VW / 2 - 150, FIELD.y + 6
      G.color('#140c1c'); lg.rectangle('fill', bx - 2, by - 2, bw + 4, 12)
      G.color('#442434'); lg.rectangle('fill', bx, by, bw, 8)
      G.color(BAD); lg.rectangle('fill', bx, by, floor(bw * f.hp / f.maxHp + 0.5), 8)
      G.txt(f.name .. ' ' .. Arena.fmt(f.hp), VW / 2, by + 4, 12, TXT, 1)
      break
    end
  end
  local y = FIELD.y + FIELD.h
  G.color('#140c1c', 0.92); lg.rectangle('fill', 0, y, VW, VH - y)
  local x, cy = 8, y + (VH - y) / 2
  for _, sy in ipairs(battleSyn) do
    local d = T.TRAITS[sy.id]
    white(sy.tier > 0 and 1 or 0.4); Spr.icon(sy.id, x + 8, cy, 16)
    x = x + 18
    x = x + G.txt(tostring(sy.count), x, cy, 12, sy.tier > 0 and d.color or '#5a5a6a', 1, { align = 'left' }) + 8
  end
  x = x + 6
  for _, id in ipairs(s.augments) do white(); Spr.icon(id, x + 8, cy, 16); x = x + 18 end
  for i, v in ipairs({ 1, 2 }) do
    local on = curSpeed() == v
    local bx = VW - 236 + (i - 1) * 32
    local key = 'speed:' .. v
    local ok = canSpeed(v)
    G.color(on and GOLD or '#30346d', ok and 0.9 or 0.3); lg.rectangle('fill', bx, cy - 8, 30, 16)
    G.txt(v .. 'x', bx + 15, cy, 12, on and '#140c1c' or (UI.isHover(key) and TXT or DIM), ok and 1 or 0.35, { stroke = false })
    if ok then UI.hit({ x = bx, y = cy - 8, w = 30, h = 16, act = 'speed', arg = v, key = key }) end
  end
  if Story.feat(meta, 'skip') then UI.button('skip', VW - 136, y + 1, 130, '결과 바로 보기 S') end
end

-- ───────────────────────── 그리기
function P.draw()
  UI.begin()
  if not run then return end
  drawnModal, drawnBattle = modalKind(run) or 'none', battle ~= nil
  if battle then
    arena:draw()
    battleHud()
    if bubble and run.cmd then -- 전투 중: 왼쪽 위에 작은 초상과 말풍선
      local im = Tip.portrait(Tip.cmdArt(run.cmd))
      if im then white(); lg.draw(im, 8, FIELD.y + 6, 0, 24 / im:getWidth(), 24 / im:getHeight()) end
      drawBubble(10, FIELD.y + 40)
    end
  else
    local m = modalKind(run)
    backdrop(m and 0.5 or 0.35)
    if run.sandbox then
      sandTop(run)
      sandLeft(run)
      board(run)
      sandPalette(run)
    else
      topBar(run)
      leftColumn(run)
      board(run)
      itemColumn(run)
      benchRow(run)
      shopRow(run)
    end
    drawLate()
    fightBlock(run)
    drawGhosts()
    drawDrag()
    if not run.sandbox then drawBubble(50, TOP + 4, true) end -- 사령관 초상 오른쪽, 말하는 동안 이름 줄을 가린다 (아래 안내문을 덮지 않게)
    if not m then peek = false end
    if m and peek and m ~= 'end' and m ~= 'summary' then
      -- 선택지를 숨기고 판을 보는 중: 설명창은 보이고, 배치·구매는 막힌다(P.act)
      UI.button('peekOff', VW / 2 - 70, 30, 140, shopPeek(run) and '상인에게 돌아가기' or '선택지 보기', { red = true })
    elseif m then
      UI.block()
      G.color('#140c1c', m == 'end' and 0.85 or 0.82); lg.rectangle('fill', 0, 0, VW, VH)
      if m ~= 'end' and m ~= 'summary' then UI.button('peek', VW - 114, VH - 32, 108, (m == 'room' and run.room and run.room.kind == 'shop') and '가방·판 보기' or '선택지 숨기기') end
      UI.frame(MX, MY, MS); G.minK = 1 / MS
      if m == 'summary' then summaryModal(run)
      elseif m == 'end' then endModal(run)
      elseif m == 'cmd' then cmdModal(run)
      elseif m == 'path' then pathModal(run)
      elseif m == 'room' then roomModal(run)
      elseif m == 'aug' then augModal(run)
      elseif m == 'reward' then rewardModal(run) end
      UI.unframe(); G.minK = 1
    end
    if cuts[1] then UI.block(); drawCut(cuts[1]) end
  end
  -- 사건 창은 오른쪽에 읽을 글이 있어 토스트를 숨기고 (시간도 멈춘다) 닫힌 뒤 보인다
  -- 준비 화면은 판 위 가운데, 전투·창이 떠 있으면 오른쪽 위 (창 제목을 가리지 않게)
  if not eventOpen() and not cuts[1] then if battle or (modalKind(run) and not peek) then UI.drawToasts(VW - 4, battle and 44 or 34) else UI.drawToasts(VW / 2, peek and 100 or 34, 'center') end end -- 판을 보는 중에는 가방을 가리지 않게 가운데
  -- 처음 안내 (자동 진행에서는 끈다)
  if run and not run.sandbox and not battle and (not P.noSave or P.forceHints) and not peek and not recipeOpen and not Settings.open and #cuts == 0 and not picking then
    local on = false
    for _, y in ipairs(R.synergies(run)) do if y.tier > 0 then on = true end end
    Hints.draw({ s = run, m = modalKind(run), board = #R.boardOf(run), syn = on })
  end
  if recipeOpen and not battle then UI.frame(MX, MY, MS); G.minK = 1 / MS; recipeModal(); UI.unframe(); G.minK = 1 end
  if Settings.open then Settings.draw() end
  -- 설명창 (끄는 중이 아니고, 올린 영역에 설명이 있으면)
  local h = UI.hovered
  if h and (h.tip or h.rows) and not drag and not picking and not cuts[1] and (P.noSave or tipT >= TIP_DELAY) then -- 자동 진행은 올린 다음 프레임에 찍는다
    local rows = h.rows or Tip.rows(h.tip, run, meta)
    if rows then Tip.place(rows, h.x, h.y, h.w, h.h, VW, VH) end
  end
end

return P
