-- 이야기 진행 (확장, docs/CAMPAIGN.md): 끝낸 장 수(meta.chapter)만 저장하고, 열린 기능·합류한 동료·가진 기본 유닛은 거기서 계산한다.
-- meta.chapter가 없으면(웹판·검사·예전 흐름) 모든 것이 열린 것으로 본다
local U = require 'core.data.units'

local M = {}
M.HERO = 'rian'

-- 장: 목표(끝난 원정 s로 판정) · 끝내면 합류하는 동료(사령관) · 여는 기능 · 적 강도 배율(테마 없이 시작하는 초반을 낮춘다)
M.CHAPTERS = {
  { name = '서장', goal = '첫 원정을 끝낸다', done = function() return true end, feats = { 'speed2', 'hall' }, easy = 0.8 },
  { name = '1장', goal = '5라운드 정예를 쓰러뜨린다', done = function(s) return s.round > 5 or s.over == 'win' end, cmd = 'smith', feats = { 'augment' }, easy = 0.85 },
  { name = '2장', goal = '10라운드에 이른다', done = function(s) return s.round >= 10 end, cmd = 'merchant', feats = { 'skip', 'shoproom' }, easy = 0.9 },
  { name = '3장', goal = '10라운드 정예를 쓰러뜨린다', done = function(s) return s.round > 10 or s.over == 'win' end, cmd = 'seer', feats = { 'store', 'theme' }, theme = 'east', easy = 0.95 }, -- 셀렌이 첫 테마(동방)를 열어 준다. 나머지 테마는 뽑기로
  { name = '4장', goal = '15라운드에 이른다', done = function(s) return s.round >= 15 end, cmd = 'drill', feats = { 'deck' } },
  { name = '5장', goal = '심연의 군주를 쓰러뜨린다', done = function(s) return s.over == 'win' end, cmd = 'twin', feats = { 'pact', 'speed4', 'echo' } }, -- 심연의 군주를 쓰러뜨린 뒤부터 전당 기록이 심연에 물들어 정예 자리에 나온다
  { name = '6장', goal = '위험도 2 이상으로 원정을 끝까지 마친다', done = function(s, heat) return s.over == 'win' and heat >= 2 end, cmd = 'lord', feats = { 'daily', 'endless' } },
  { name = '7장', goal = '테마를 더한 원정을 끝까지 마친다', done = function(s) return s.over == 'win' and s.theme ~= nil end, cmd = 'recruiter', feats = { 'sandbox' } },
  { name = '8장', goal = '위험도 4 이상으로 원정을 끝까지 마친다', done = function(s, heat) return s.over == 'win' and heat >= 4 end, cmd = 'resonator', feats = { 'heroes' } },
}
M.LAST = #M.CHAPTERS -- 이만큼 끝내면 결말

local FEAT_AT = {} -- 기능 → 그 기능을 여는 장 번호(끝내야 하는 장 수)
for i, c in ipairs(M.CHAPTERS) do for _, f in ipairs(c.feats) do FEAT_AT[f] = i end end
M.FEAT_NAME = { speed2 = '2배속', augment = '증강체', skip = '결과 바로 보기', shoproom = '떠돌이 상인 방', store = '상점·뽑기', theme = '테마',
  deck = '덱 편집', hall = '전당', echo = '심연에 물든 기록', pact = '위험도 계약', speed4 = '4배속', daily = '일일 도전', endless = '무한 원정', sandbox = '샌드박스', heroes = '나만의 영웅' }

function M.on(meta) return meta and meta.chapter ~= nil end
function M.feat(meta, f) return not M.on(meta) or meta.chapter >= (FEAT_AT[f] or 0) end
function M.featAt(f) return FEAT_AT[f] end
function M.current(meta) return M.on(meta) and M.CHAPTERS[meta.chapter + 1] or nil end

-- 사령관: 주인공 + 끝낸 장의 동료
function M.cmds(meta, all)
  local out = { M.HERO }
  for i, c in ipairs(M.CHAPTERS) do if c.cmd and (not M.on(meta) or meta.chapter >= i) then out[#out + 1] = c.cmd end end
  return out
end

-- 기본 유닛: 처음 34명(덱 최소치, 특성이 고르게) + 나머지는 장마다 그 동료와 어울리는 특성 순으로
local LIKES = { -- 장 번호 → 좋아하는 특성 (앞일수록 우선)
  { 'dwarf', 'guard' }, { 'hunter', 'gunner' }, { 'elf', 'arcane' }, { 'beast', 'brawler' },
  { 'summoner', 'arcane' }, { 'celestial', 'healer' }, { 'shadow', 'gunner' }, { 'undead', 'dragon' },
}
local MINS = { 8, 8, 8, 6, 4 }
M.CARD_AT = {} -- 유닛 id → 열리는 장 번호 (0 = 처음부터)
do
  local base = {}
  for _, t in ipairs(U.UNITS) do if not t.theme and not t.custom then base[#base + 1] = t end end
  local seen, starters = {}, {}
  for cost = 1, 5 do
    local pool = {}
    for _, t in ipairs(base) do if t.cost == cost and not t.locked then pool[#pool + 1] = t end end
    for _ = 1, math.min(MINS[cost], #pool) do
      local best, bs
      for i, t in ipairs(pool) do
        local sc = 0
        for _, tr in ipairs(t.traits) do sc = sc + (seen[tr] or 0) end
        if not bs or sc < bs then best, bs = i, sc end
      end
      local t = table.remove(pool, best)
      for _, tr in ipairs(t.traits) do seen[tr] = (seen[tr] or 0) + 1 end
      starters[t.id] = true
      M.CARD_AT[t.id] = 0
    end
  end
  local rest = {}
  for _, t in ipairs(base) do if not starters[t.id] then rest[#rest + 1] = t end end
  local cap = math.ceil(#rest / #LIKES)
  local count = {}
  for _, t in ipairs(rest) do -- 특성이 가장 잘 맞고 아직 덜 찬 장으로
    local best, bs
    for ch, likes in ipairs(LIKES) do
      if (count[ch] or 0) < cap then
        local sc = 0
        for k, tr in ipairs(likes) do for _, x in ipairs(t.traits) do if x == tr then sc = sc + (3 - k) end end end
        if not bs or sc > bs then best, bs = ch, sc end
      end
    end
    M.CARD_AT[t.id] = best
    count[best] = (count[best] or 0) + 1
  end
end
function M.owns(meta, id) return not M.on(meta) or (M.CARD_AT[id] ~= nil and meta.chapter >= M.CARD_AT[id]) end

-- 원정이 끝났을 때: 지금 장의 목표를 이뤘으면 장을 넘긴다. 돌려주는 값 = 끝낸 장(없으면 nil)
function M.advance(meta, s, heat)
  local c = M.current(meta)
  if not c or s.sandbox or s.endless then return nil end
  if not c.done(s, heat or 0) then return nil end
  meta.chapter = meta.chapter + 1
  if c.theme then -- 그 테마 유닛을 모두 준다 (뽑기 해금과 같은 표시)
    meta.unlocked = meta.unlocked or {}
    for _, t in ipairs(U.UNITS) do
      if t.theme == c.theme then
        local key, got = 'u_' .. t.id, false
        for _, x in ipairs(meta.unlocked) do if x == key then got = true end end
        if not got then meta.unlocked[#meta.unlocked + 1] = key end
      end
    end
  end
  return c, meta.chapter
end

-- 그 장을 끝내고 새로 열린 것 (알림 글)
function M.unlockText(i)
  local c = M.CHAPTERS[i]
  local parts = {}
  if c.cmd then parts[#parts + 1] = '동료 합류' end
  for _, f in ipairs(c.feats) do parts[#parts + 1] = M.FEAT_NAME[f] end
  if c.theme then parts[#parts + 1] = require('core.data.traits').TRAITS[c.theme].name .. ' 테마' end
  local n = 0
  for _, at in pairs(M.CARD_AT) do if at == i then n = n + 1 end end
  if n > 0 then parts[#parts + 1] = '유닛 ' .. n .. '명' end
  return table.concat(parts, ' · ')
end

return M
