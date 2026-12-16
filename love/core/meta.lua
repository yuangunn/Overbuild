-- 영구 성장: src/core/meta.ts의 규칙 부분. 저장·불러오기(love.filesystem JSON)는 5단계에서 붙인다 — 여기 함수는 표만 바꾼다.
local H = require 'core.data.heat'
local I = require 'core.data.items'
local G = require 'core.data.gacha'
local EXTRA = require('core.extra').on
local RK = EXTRA and require 'core.data.ranks' or nil
local RL = EXTRA and require 'core.data.relics' or nil
local min, max, floor = math.min, math.max, math.floor

local M = {}

-- 같은 날 기록끼리: 클리어가 먼저, 그다음 도달 라운드, 남은 생명
function M.dailyBetter(a, b)
  if a.win ~= b.win then return a.win end
  if a.round ~= b.round then return a.round > b.round end
  return a.lives > b.lives
end

-- gacha = true면 이 진행 데이터로 시작한 원정에서 뽑기 캐릭터(core/data/gacha.lua)가 해금 전까지 잠긴다.
-- tokens = 겹친 캐릭터가 바뀐 증표(교환소), pity = 맨 위 등급 없이 뽑은 횟수, gems = 유료 재화(결제는 아직 없음, 무료 별조각과 따로 센다)
function M.default()
  return { shards = G.FIRST_SHARDS, unlocked = {}, best = 0, runs = 0, wins = 0, found = {}, speed = 1, endless = 0, heat = {}, heatBest = 0, daily = nil, seen = {},
    gacha = true, tokens = 0, pity = 0, pulls = 0, gems = 0, chapter = EXTRA and 0 or nil,
    -- 확장 (docs/PROGRESSION.md): 사령관마다 { xp, picks = 스킬 단계별 1·2, relics = 끼운 유물 id }, 유물 보관함 { id = { star, shards } }
    cmds = EXTRA and {} or nil, relics = EXTRA and {} or nil, relicPity = EXTRA and 0 or nil, relicPulls = EXTRA and 0 or nil }
end

M.UNLOCKS = {
  { id = 'u_phoenix', emoji = '🔥', name = '불사조', desc = '유닛 · 비전/망령. 처음 쓰러지면 부활하며 폭발', cost = 10 },
  { id = 'u_dragonknight', emoji = '🐲', name = '용기사', desc = '유닛 · 수호/야수. 앞쪽 광역 브레스 + 보호막', cost = 10 },
  { id = 'u_shadowlord', emoji = '👤', name = '그림자 군주', desc = '유닛 · 그림자/망령. 분신 2기 소환', cost = 10 },
  { id = 'u_general', emoji = '🐉', name = '청룡도 장수', desc = '유닛 · 수호/동방. 광역 베기, 쓰러뜨릴 때마다 보호막, 체력 절반에서 분노', cost = 10 },
  { id = 'a_smite', emoji = '🌩️', name = '증강체: 천벌', desc = '10번째 공격마다 낙뢰. 광란과 공명', cost = 8 },
  { id = 'a_timewarp', emoji = '⏳', name = '증강체: 시간 정지', desc = '전투 시작 3.5초간 모든 적 정지', cost = 12 },
  { id = 'a_splitsoul', emoji = '🌗', name = '증강체: 영혼 분열', desc = '가장 강한 아군의 분신이 함께 싸움', cost = 12 },
  { id = 'gold', emoji = '💰', name = '전쟁 자금', desc = '시작 골드 +3', cost = 6 },
  { id = 'augroll', emoji = '🎲', name = '선견지명', desc = '증강체 새로고침 +1회', cost = 8 },
  { id = 'shop6', emoji = '🏪', name = '큰 상점', desc = '상점 칸 5 → 6', cost = 12 },
  { id = 'life', emoji = '❤️', name = '여분의 목숨', desc = '생명 3 → 4', cost = 15 },
  { id = 'startaug', emoji = '🚀', name = '선봉 증강', desc = '1라운드 전에 증강체를 하나 고르고 시작', cost = 18 },
}

local function includes(a, x) for _, v in ipairs(a) do if v == x then return true end end return false end

-- 상점 '해금' 탭: 유닛 해금(u_)은 뽑기로 옮겼으므로 뺀다 (UNLOCKS는 TS판과 같은 표로 둔다 — parity가 전체 해금으로 쓴다)
M.SHOP_UNLOCKS = {}
-- 확장: 상시 강화 5종은 사령관 스킬 트리로 옮겼다 (산 저장분은 값을 돌려준다, cleanProgress). 증강체 해금 셋만 남는다
M.MOVED = { gold = true, augroll = true, shop6 = true, life = true, startaug = true }
for _, u in ipairs(M.UNLOCKS) do if u.id:sub(1, 2) ~= 'u_' and not (EXTRA and M.MOVED[u.id]) then M.SHOP_UNLOCKS[#M.SHOP_UNLOCKS + 1] = u end end

function M.owns(m, id) return includes(m.unlocked, 'u_' .. id) end

-- 뽑기 n회(1 또는 10): 별조각을 쓰고 결과 { { id, rarity, new, tokens } } 를 돌려준다. rnd() = 0~1 난수
-- 10연차는 앞 9칸에 G.FLOOR10 등급 이상이 없으면 마지막 칸을 그 등급 이상으로. 겹치면 등급만큼 증표
function M.draw(m, n, rnd)
  local cost = n == 10 and G.COST10 or G.COST1 * n
  if m.shards < cost then return nil, '별조각이 부족합니다' end
  m.shards = m.shards - cost
  local out, rare = {}, false
  for i = 1, n do
    local id, r = G.roll(rnd, m.pity, (n == 10 and i == n and not rare) and G.FLOOR10 or nil)
    if r >= G.FLOOR10 then rare = true end
    m.pity = r == #G.RARITY and 0 or m.pity + 1
    local new = not M.owns(m, id)
    local tk = new and 0 or G.RARITY[r].token
    if new then m.unlocked[#m.unlocked + 1] = 'u_' .. id else m.tokens = m.tokens + tk end
    out[#out + 1] = { id = id, rarity = r, new = new, tokens = tk }
  end
  m.pulls = m.pulls + n
  return out
end

-- 교환소: 증표로 원하는 뽑기 캐릭터를 해금
function M.exchange(m, id)
  if not G.SET[id] then return '교환할 수 없는 캐릭터입니다' end
  if M.owns(m, id) then return '이미 해금했습니다' end
  local price = G.RARITY[G.rarity(id)].price
  if m.tokens < price then return '증표가 부족합니다' end
  m.tokens = m.tokens - price
  m.unlocked[#m.unlocked + 1] = 'u_' .. id
  return nil
end

-- 불러온 저장분 정리: 빠진 값은 기본값, 숨은 아이템·위험도는 있는 id·범위로 다시 맞춘다
function M.clean(m)
  local d = M.default()
  for k, v in pairs(m or {}) do d[k] = v end
  local seen = {}
  for _, id in ipairs(type(d.seen) == 'table' and d.seen or {}) do if I.ITEM[id] and I.ITEM[id].tier then seen[#seen + 1] = id end end
  d.seen = seen
  local heat = {}
  for k, v in pairs(type(d.heat) == 'table' and d.heat or {}) do
    local r = H.HEAT_RULE[k]
    if r and type(v) == 'number' and v == floor(v) and v > 0 then heat[k] = min(r.max, v) end
  end
  d.heat = heat
  for _, k in ipairs({ 'tokens', 'pity', 'pulls', 'gems', 'shards' }) do if type(d[k]) ~= 'number' or d[k] < 0 then d[k] = 0 end end
  d.gacha = d.gacha ~= false
  if require('core.extra').on then -- 끝낸 장 수 (이야기, core/story.lua). 없던 저장은 서장부터
    d.chapter = (type(d.chapter) == 'number' and d.chapter >= 0) and floor(d.chapter) or 0
  end
  if d.decks ~= nil then -- 사령관별 덱 (LÖVE판 확장). 없으면 만들지 않는다. 덱이 규칙에 어긋나면 원정 때 처음 덱을 쓴다(core/deck.lua)
    local dk = {}
    for k, v in pairs(type(d.decks) == 'table' and d.decks or {}) do
      if type(k) == 'string' and type(v) == 'table' then
        local l = {}
        for _, id in ipairs(v) do if type(id) == 'string' then l[#l + 1] = id end end
        dk[k] = l
      end
    end
    d.decks = dk
  end
  if d.hall ~= nil then -- 전당 기록 (LÖVE판 확장, core/hall.lua). 없으면 만들지 않는다
    d.hall = require('core.hall').cleanAll(d.hall)
    d.hallPts = (type(d.hallPts) == 'number' and d.hallPts >= 0) and floor(d.hallPts) or 0
    if type(d.cardBack) ~= 'number' then d.cardBack = nil end
  end
  if d.bonds ~= nil then -- 찾은 숨은 인연 (LÖVE판 확장). 없으면 만들지 않는다 (웹판과 같은 표)
    local b = {}
    for _, id in ipairs(type(d.bonds) == 'table' and d.bonds or {}) do if type(id) == 'string' then b[#b + 1] = id end end
    d.bonds = b
  end
  if EXTRA then M.cleanProgress(d) end
  return d
end

-- ── 사령관 성장·유물 (LÖVE판 확장, core/data/ranks.lua·relics.lua)
function M.cmdOf(m, id)
  m.cmds[id] = m.cmds[id] or { xp = 0, picks = { 0, 0, 0, 0 }, relics = {} } -- picks: 단계마다 0 없음 · 1 왼쪽 · 2 오른쪽 (JSON 배열에 빈칸이 없게)
  return m.cmds[id]
end
function M.cmdLevel(m, id) return (RK.levelOf(M.cmdOf(m, id).xp)) end
function M.earn(m, n, cmd) if m.cmds and cmd and RK.TITLES[cmd] then local c = M.cmdOf(m, cmd); c.xp = c.xp + n end end

function M.cleanProgress(d)
  local cmds = {}
  for id, c in pairs(type(d.cmds) == 'table' and d.cmds or {}) do
    if RK.TITLES[id] and type(c) == 'table' then
      local x = { xp = (type(c.xp) == 'number' and c.xp >= 0) and floor(c.xp) or 0, picks = {}, relics = {} }
      local open = RK.skillTiers(RK.levelOf(x.xp))
      for t = 1, #RK.SKILL_LV do local v = type(c.picks) == 'table' and c.picks[t]; x.picks[t] = (t <= open and (v == 1 or v == 2)) and v or 0 end
      cmds[id] = x
      x.relics = type(c.relics) == 'table' and c.relics or {}
    end
  end
  d.cmds = cmds
  local rel = {}
  for id, r in pairs(type(d.relics) == 'table' and d.relics or {}) do
    if RL.RELIC[id] and type(r) == 'table' then
      rel[id] = { star = min(RL.MAX_STAR, max(1, floor(tonumber(r.star) or 1))), shards = max(0, floor(tonumber(r.shards) or 0)) }
    end
  end
  d.relics = rel
  for _, c in pairs(cmds) do -- 끼운 유물: 가진 것만, 겹치지 않게, 칸 수만큼
    local eq, n = {}, RK.relicSlots(RK.levelOf(c.xp))
    for _, id in ipairs(c.relics) do if #eq < n and rel[id] and not includes(eq, id) then eq[#eq + 1] = id end end
    c.relics = eq
  end
  d.relicPity = (type(d.relicPity) == 'number' and d.relicPity >= 0) and floor(d.relicPity) or 0
  d.relicPulls = (type(d.relicPulls) == 'number' and d.relicPulls >= 0) and floor(d.relicPulls) or 0
  if not d.refunded then -- 예전 상시 강화 5종을 산 값을 돌려준다 (스킬 트리로 옮김)
    for _, u in ipairs(M.UNLOCKS) do if M.MOVED[u.id] and includes(d.unlocked, u.id) then d.shards = d.shards + u.cost end end
    d.refunded = true
  end
  d.earned, d.renown, d.orders, d.loadout = nil, nil, nil, nil -- 군령·명성 시험판의 흔적
end

-- 스킬 단계 t에서 side(1 왼쪽, 2 오른쪽)를 고른다. 같은 걸 다시 누르면 비운다
function M.pickSkill(m, cmd, t, side)
  local c = M.cmdOf(m, cmd)
  if t > RK.skillTiers(RK.levelOf(c.xp)) then return RK.SKILL_LV[t] .. '레벨에 열림' end
  c.picks[t] = c.picks[t] ~= side and side or 0
  return nil
end

-- 유물 끼우기·빼기 (사령관마다)
function M.toggleRelic(m, cmd, id)
  local c = M.cmdOf(m, cmd)
  for i, v in ipairs(c.relics) do if v == id then table.remove(c.relics, i); return nil end end
  if not m.relics[id] then return nil end
  if #c.relics >= RK.relicSlots(RK.levelOf(c.xp)) then return '유물 칸이 가득 찼습니다' end
  c.relics[#c.relics + 1] = id
  return nil
end

-- 유물 상자 n번(1 또는 10). 결과 { { id, rarity, new, star, up } }
function M.drawRelic(m, n, rnd)
  local cost = n == 10 and RL.COST10 or RL.COST1 * n
  if m.shards < cost then return nil, '별조각이 부족합니다' end
  m.shards = m.shards - cost
  local out = {}
  for _ = 1, n do
    local id, rar = RL.roll(rnd, m.relicPity)
    m.relicPity = rar == 3 and 0 or m.relicPity + 1
    m.relicPulls = m.relicPulls + 1
    local r = m.relics[id]
    local res = { id = id, rarity = rar, new = r == nil }
    if not r then m.relics[id] = { star = 1, shards = 0 }
    elseif r.star < RL.MAX_STAR then
      r.shards = r.shards + 1
      if r.shards >= RL.UP[r.star] then r.shards = r.shards - RL.UP[r.star]; r.star = r.star + 1; res.up = true end
    else res.max = true end
    res.star = m.relics[id].star
    out[#out + 1] = res
  end
  return out
end

-- 사령관 하나의 효과 표: 고른 스킬 + 끼운 유물 (일일 도전은 run.lua가 쓰지 않는다)
function M.perks(m, cmd)
  local p = {}
  local c = m.cmds and m.cmds[cmd]
  if not c then return p end
  local tree = RK.TREE[cmd]
  for t, side in ipairs(c.picks) do
    local sk = tree and tree[t] and tree[t][side]
    if sk then for k, v in pairs(sk.p) do p[k] = (p[k] or 0) + v end end
  end
  for _, id in ipairs(c.relics) do
    local r, own = RL.RELIC[id], m.relics[id]
    if r and own then RL.addPerk(p, r, own.star) end
  end
  p.relicN = #c.relics
  return p
end

function M.buyUnlock(m, id)
  local u
  for _, x in ipairs(M.UNLOCKS) do if x.id == id then u = x end end
  if not u or includes(m.unlocked, id) then return nil end
  if m.shards < u.cost then return '별조각이 부족합니다' end
  m.shards = m.shards - u.cost
  m.unlocked[#m.unlocked + 1] = id
  return nil
end

local function round(x) return floor(x + 0.5) end

-- 런 종료 정산: 이긴 전투 1 + 정예 2 + 클리어 10 + 처음 찾은 공명 2, 위험도 1마다 +10%
-- 무한 원정은 15R 클리어 때 한 번 정산했으니 그 뒤 몫만 더하고 최고 라운드를 남긴다
function M.settle(m, s)
  local e = s.endless
  local heat = H.heatOf(s.heat)
  local x = H.shardMult(heat)
  if e then
    local shards = round((s.stats.won - e.won + (s.stats.elite - e.elite) * 2 + (s.stats.fresh - e.fresh) * 2) * x)
    m.shards = m.shards + shards
    if EXTRA then M.earn(m, shards, s.cmd) end
    m.endless = max(m.endless, s.round)
    return shards
  end
  if s.daily then
    local cur = { round = s.round, win = s.over == 'win', lives = s.lives }
    local d = (m.daily and m.daily.date == s.daily) and m.daily or { date = s.daily, round = 0, win = false, lives = 0, tries = 0 }
    local nd = {}
    for k, v in pairs(d) do nd[k] = v end
    if M.dailyBetter(cur, d) then for k, v in pairs(cur) do nd[k] = v end end
    nd.tries = d.tries + 1
    m.daily = nd
  end
  local shards = round((s.stats.won + s.stats.elite * 2 + (s.over == 'win' and 10 or 0) + s.stats.fresh * 2) * x)
  m.shards = m.shards + shards
  if EXTRA then M.earn(m, shards, s.cmd) end
  m.runs = m.runs + 1
  if s.over == 'win' then m.wins = m.wins + 1; m.heatBest = max(m.heatBest, heat) end
  m.best = max(m.best, s.round)
  return shards
end

return M
