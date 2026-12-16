-- 사건 방: src/core/data/events.ts. 전투 사이의 선택지 사건 (무엇을 내주고 무엇을 받을지 고른다).
-- desc는 대가만 적는다(받는 것은 장면 대사가 말한다, core/data/evscenes.lua). apply가 c.out에 무작위 결과('hit'·'miss'·'win'·'lose')를 남기면 장면이 그에 맞게 갈린다
-- 상태 변경은 run.lua가 넘겨주는 c로만 한다:
-- c.s, c.addUnit(tpl, star), c.addItem(id?) → 이름, c.augment(rarity?), c.forge(kind), c.grantAug(id), c.topTpl(cost?), c.best(), c.rand()
local A = require 'core.data.augments'
local I = require 'core.data.items'
local floor = math.floor

local M = {}

local EAST_RELICS = { 'gourd', 'seal', 'talisman' }
local pass = { label = '지나친다', desc = '', apply = function() return '그냥 지나쳤다.' end }
local function gold(n) return function(c) if c.s.gold < n then return '골드가 ' .. n .. ' 필요합니다' end end end
local function lastLife(c) if c.s.lives <= 1 then return '생명이 하나뿐입니다' end end
local function hasBoard(c) if not c.best() then return '배치된 유닛이 없습니다' end end
local function has(list, x) for _, v in ipairs(list) do if v == x then return true end end return false end

M.EVENTS = {
  {
    id = 'peddler', name = '수상한 상인', text = '두건 쓴 상인이 빛나는 상자를 내민다. "값은 목숨 하나면 돼."',
    choices = {
      { label = '생명 1을 낸다', desc = '생명 -1', can = lastLife, apply = function(c) c.s.lives = c.s.lives - 1; c.augment(3); return '상자가 열렸다.' end },
      pass,
    },
  },
  {
    id = 'well', name = '저주받은 우물', text = '우물 바닥에서 무언가 반짝인다. 동전을 던지면 무엇이 올라올까.',
    choices = {
      { label = '10골드를 던진다', desc = '골드 -10', can = gold(10), apply = function(c)
        c.s.gold = c.s.gold - 10
        if c.rand() < 0.5 then c.addItem(); c.addItem(); c.out = 'hit'; return '아이템 두 개가 떠올랐다!' end
        c.out = 'miss'
        return '물소리만 들린다…'
      end },
      pass,
    },
  },
  {
    id = 'merc', name = '떠돌이 용병', text = '갈 곳 없는 용병이 일자리를 찾는다.',
    choices = {
      { label = '고용한다', desc = '', apply = function(c) local t = c.topTpl(2); c.addUnit(t, 2); return '용병이 합류했다.' end },
      { label = '돈을 쥐여 보낸다', desc = '', apply = function(c) c.s.gold = c.s.gold + 8; return '용병이 고맙다며 떠났다. 골드 +8' end },
    },
  },
  {
    id = 'mirror', name = '거울의 방', text = '거울 속 병사가 손을 내민다. 거울 밖으로 나오고 싶은 모양이다.',
    choices = {
      { label = '손을 잡는다', desc = '', can = hasBoard, apply = function(c)
        local u = c.best()
        c.addUnit(u.tpl, math.max(1, u.star - 1))
        return '거울 속 병사가 걸어 나왔다!'
      end },
      pass,
    },
  },
  {
    id = 'gambler', name = '도박꾼의 탁자', text = '"가진 증강체 하나를 걸어 보시지. 이기면 훨씬 좋은 걸 주지."',
    choices = {
      { label = '증강체를 건다', desc = '가장 낮은 등급 증강체 하나',
        can = function(c) if #c.s.augments == 0 then return '건 증강체가 없습니다' end end,
        apply = function(c)
          local augs = c.s.augments
          local lo = augs[1]
          for i = 2, #augs do if A.AUG[augs[i]].rarity < A.AUG[lo].rarity then lo = augs[i] end end
          for i, x in ipairs(augs) do if x == lo then table.remove(augs, i); break end end
          c.augment(3)
          return A.AUG[lo].name .. '을(를) 잃고 패를 뒤집었다…'
        end },
      pass,
    },
  },
  {
    id = 'drill', name = '훈련장', text = '버려진 훈련장에 허수아비가 줄지어 서 있다.',
    choices = {
      { label = '6골드로 교관을 부른다', desc = '골드 -6', can = gold(6), apply = function(c)
        c.s.gold = c.s.gold - 6
        for _, u in ipairs(c.s.units) do if u.pos ~= nil then u.bonus = u.bonus + 0.12 end end
        return '전원 +12%'
      end },
      require('core.extra').on and { label = '혼자 훈련한다', desc = '', apply = function(c)
        c.addItem('drillbook')
        return '훈련 교본을 얻었다.'
      end } or { label = '혼자 훈련한다', desc = '', can = hasBoard, apply = function(c)
        local u = c.best()
        u.bonus = u.bonus + 0.3
        return '한 명이 크게 강해졌다. +30%'
      end },
    },
  },
  {
    id = 'barracks', name = '버려진 병영', text = '빈 침상이 많다. 병사를 더 데려갈 수 있겠지만, 냄새를 맡은 적이 몰려온다.',
    choices = {
      { label = '병영을 차지한다', desc = '다음 전투 적 전원 거대', apply = function(c)
        c.s.bonusSlots = c.s.bonusSlots + 1
        c.s.curse = 'giant'
        return '배치 칸 +1. 땅이 울린다…'
      end },
      pass,
    },
  },
  {
    id = 'altar', name = '연금술 제단', text = '제단에 두 개의 홈이 파여 있다. 무엇을 올리든 하나로 녹아든다.',
    choices = {
      { label = '아이템 둘을 바친다', desc = '가방의 기본 아이템 2개',
        can = function(c)
          local k = 0
          for _, id in ipairs(c.s.items) do if I.isBase(id) then k = k + 1 end end
          if k < 2 then return '가방에 기본 아이템이 두 개 있어야 합니다' end
        end,
        apply = function(c)
          for _ = 1, 2 do
            for i, id in ipairs(c.s.items) do if I.isBase(id) then table.remove(c.s.items, i); break end end
          end
          return c.addItem('combo') .. '이(가) 만들어졌다!'
        end },
      pass,
    },
  },
  {
    id = 'spring', name = '마나의 샘', text = '푸른 샘물이 조용히 빛난다.',
    choices = {
      { label = '샘물을 마신다', desc = '', apply = function(c) c.s.augRerolls = c.s.augRerolls + 2; return '증강체 새로고침 +2' end },
      { label = '동전을 건진다', desc = '', apply = function(c) c.s.gold = c.s.gold + 6; return '골드 +6' end },
    },
  },
  {
    id = 'forge', name = '고대의 대장간', text = '꺼지지 않는 화로 곁에 주인 없는 모루가 놓여 있다. 무엇을 바치느냐에 따라 다른 것이 만들어진다.',
    choices = {
      { label = '20골드를 바친다', desc = '골드 -20', can = gold(20), apply = function(c)
        c.s.gold = c.s.gold - 20
        c.forge('relic')
        return '모루 위에 낯선 물건이 놓였다.'
      end },
      { label = '생명 1을 바친다', desc = '생명 -1', can = lastLife, apply = function(c)
        c.s.lives = c.s.lives - 1
        c.forge('radiant')
        return '화로가 눈부시게 타올랐다.'
      end },
      pass,
    },
  },
  {
    id = 'eastern', name = '동방에서 온 상인', text = '낯선 옷차림의 상인이 비단 보따리를 푼다. "먼 동쪽 땅의 물건이오. 함께 건너온 무인도 있소."',
    choices = {
      { label = '10골드로 길을 묻는다', desc = '골드 -10',
        can = function(c) if has(c.s.augments, 'gate_east') then return '이미 동방의 부름이 있습니다' end; return gold(10)(c) end,
        apply = function(c) c.s.gold = c.s.gold - 10; c.grantAug('gate_east'); return '상인이 동쪽으로 가는 길을 일러 주었다. 동방의 부름!' end },
      { label = '12골드로 보물을 산다', desc = '골드 -12', can = gold(12), apply = function(c)
        local id = EAST_RELICS[floor(c.rand() * #EAST_RELICS) + 1]
        c.s.gold = c.s.gold - 12
        return c.addItem(id) .. '을(를) 손에 넣었다.'
      end },
      pass,
    },
  },
}
-- ── 확장 사건 (docs/EXPANSION.md '사건 (확장)'). 고르기는 run.lua pickEvent:
--  cond(s, r) = 이 사건이 r라운드 문에 나올 수 있는지(없으면 늘), follow = 연쇄 후속(나올 수 있으면 사건 문이 잘 나오고, 그 문은 후속이 먼저), 그림은 assets/art/ev_<id>.png.
--  연쇄 표시는 s.flags[이름] = 후속이 나올 수 있는 라운드. 후속을 고르면 지운다.
if require('core.extra').on then
  local U = require 'core.data.units'
  local UNIT = U.UNIT
  local function board(s) local o = {}; for _, u in ipairs(s.units) do if u.pos ~= nil then o[#o + 1] = u end end return o end
  local function flag(c, k, n) c.s.flags = c.s.flags or {}; c.s.flags[k] = c.s.round + n end
  local function ready(k) return function(s, r) local f = s.flags and s.flags[k]; return f ~= nil and r >= f end end
  -- 연쇄 시작 사건: 후속이 15라운드(문 없음) 전에 나올 수 있을 때만. 무한 원정은 늘
  local function before(n) return function(s, r) return s.endless ~= nil or r + n < 15 end end
  local function clear(c, k) if c.s.flags then c.s.flags[k] = nil end end
  -- 원정 상점 후보 중 ok에 맞는 2~3골드 유닛 하나. 없으면 전체 유닛에서 (알에서 나온 용처럼 덱 밖 유닛도 합류한다)
  local function unitOf(c, ok)
    local list = {}
    for _, t in ipairs(c.pool()) do if t.cost >= 2 and t.cost <= 3 and ok(t) then list[#list + 1] = t end end
    if #list == 0 then for _, t in ipairs(U.UNITS) do if t.cost >= 2 and t.cost <= 3 and ok(t) then list[#list + 1] = t end end end
    if #list == 0 then for _, t in ipairs(U.UNITS) do if t.cost >= 1 and ok(t) then list[#list + 1] = t end end end
    return list[floor(c.rand() * #list) + 1].id -- 부르는 쪽의 ok는 늘 맞는 유닛이 있다 (용족·테마·배치 유닛의 특성)
  end
  -- 배치 유닛이 가장 많이 가진 특성(고유 특성 uq_ 제외)과 그 수
  local function topTrait(s)
    local n, best, bn = {}, nil, 0
    for _, u in ipairs(board(s)) do
      for _, t in ipairs(UNIT[u.tpl].traits) do
        if t:sub(1, 3) ~= 'uq_' then
          n[t] = (n[t] or 0) + 1
          if n[t] > bn then best, bn = t, n[t] end
        end
      end
    end
    return best, bn
  end
  local function holds(s, id)
    if has(s.items, id) then return true end
    for _, u in ipairs(s.units) do if has(u.items, id) then return true end end
    return false
  end
  local function notHeld(id) return function(c) if holds(c.s, id) then return '이미 ' .. I.ITEM[id].name .. '이(가) 있습니다' end end end
  -- 가진 보물(아이템 tier 'relic') 하나를 뺀다 (가방 먼저, 없으면 유닛에서). 뺀 보물 이름
  local function takeRelic(s)
    for i, id in ipairs(s.items) do if I.ITEM[id].tier == 'relic' then table.remove(s.items, i); return I.ITEM[id].name end end
    for _, u in ipairs(s.units) do
      for i, id in ipairs(u.items) do if I.ITEM[id].tier == 'relic' then table.remove(u.items, i); return I.ITEM[id].name end end
    end
  end
  local function hasRelic(s)
    for _, id in ipairs(s.items) do if I.ITEM[id].tier == 'relic' then return true end end
    for _, u in ipairs(s.units) do for _, id in ipairs(u.items) do if I.ITEM[id].tier == 'relic' then return true end end end
    return false
  end
  local function bench2(s) -- 대기석의 ★2 이상 유닛 중 가장 싼 것 (아끼는 ★3을 모르고 잃지 않게)
    local b
    for _, u in ipairs(s.units) do
      if u.pos == nil and u.star >= 2 and (not b or UNIT[u.tpl].cost * 3 ^ u.star < UNIT[b.tpl].cost * 3 ^ b.star) then b = u end
    end
    return b
  end
  -- 원정의 테마: 덱 원정은 s.theme, 처음 테마 고르기는 테마 문 증강체(gate_<테마>)
  local function themeOf(s)
    if s.theme then return s.theme end
    for _, id in ipairs(s.augments) do if id:sub(1, 5) == 'gate_' then return id:sub(6) end end
  end
  local function buff(list, x) for _, u in ipairs(list) do u.bonus = u.bonus + x end end

  local X = {
    -- 연쇄: 기사
    { id = 'knight', name = '쓰러진 기사', cond = before(3), text = '무너진 성의 옥좌 아래, 갑옷 입은 기사가 피를 흘리며 쓰러져 있다.',
      choices = {
        { label = '6골드로 치료한다', desc = '골드 -6', can = gold(6), apply = function(c)
          c.s.gold = c.s.gold - 6; flag(c, 'knight', 3); return '기사가 고개를 숙였다. "이 빚은 꼭 갚겠소."'
        end },
        { label = '갑옷을 벗겨 판다', desc = '', apply = function(c) c.s.gold = c.s.gold + 5; return '골드 +5' end },
      } },
    { id = 'knight_reward', name = '기사의 보답', follow = true, cond = ready('knight'), text = '치료해 준 기사가 되찾은 성으로 불러 문장을 새긴 상자를 내민다.',
      choices = {
        { label = '상자를 연다', desc = '', apply = function(c) clear(c, 'knight'); c.forge('relic'); return '상자 안에 낯선 물건이 들어 있었다.' end },
        { label = '검술을 배운다', desc = '', apply = function(c) clear(c, 'knight'); buff(board(c.s), 0.1); return '전원 +10%' end },
      } },
    -- 연쇄: 보물 지도
    { id = 'mapseller', name = '지도 장수', cond = before(2), text = '찢어진 보물 지도 반쪽을 판다. 표시된 곳에 가면 나머지를 찾을 수 있다고 한다.',
      choices = {
        { label = '8골드로 산다', desc = '골드 -8', can = gold(8), apply = function(c)
          c.s.gold = c.s.gold - 8; flag(c, 'map', 2); return '지도를 손에 넣었다.'
        end },
        pass,
      } },
    { id = 'buried', name = '묻힌 보물', follow = true, cond = ready('map'), text = '지도의 표시 자리를 파자 오래된 금고 문이 드러났다.',
      choices = {
        { label = '상자를 연다', desc = '', apply = function(c)
          clear(c, 'map'); c.s.gold = c.s.gold + 15; return '골드 +15, ' .. c.addItem('combo')
        end },
      } },
    -- 연쇄: 용의 알
    { id = 'egg', name = '버려진 알', cond = before(4), text = '버려진 수레 짐칸에 따뜻한 알이 실려 있다. 주인은 보이지 않는다.',
      choices = {
        { label = '품고 간다', desc = '알을 품는다', apply = function(c) flag(c, 'egg', 4); return '알을 천으로 감쌌다.' end },
        { label = '알을 판다', desc = '', apply = function(c) c.s.gold = c.s.gold + 6; return '골드 +6' end },
      } },
    { id = 'hatch', name = '알이 깨어났다', follow = true, cond = ready('egg'), text = '알껍데기가 갈라지고 작은 용이 고개를 내민다.',
      choices = {
        { label = '데려간다', desc = '', apply = function(c)
          clear(c, 'egg')
          local t = unitOf(c, function(t) return has(t.traits, 'dragon') end)
          c.addUnit(t, 2)
          return UNIT[t].name .. ' ★2가 합류했다.'
        end },
      } },
    -- 연쇄 + 조건: 금고지기 (골드 25 이상)
    { id = 'treasury', name = '고리대금업자', cond = function(s, r) return s.gold >= 20 and before(3)(s, r) end, text = '노점 뒤의 고리대금업자가 맡긴 돈을 불려 주겠다고 한다.',
      choices = {
        { label = '20골드를 맡긴다', desc = '골드 -20', can = gold(20), apply = function(c)
          c.s.gold = c.s.gold - 20; flag(c, 'vault', 3); return '고리대금업자가 영수증을 써 주었다.'
        end },
        pass,
      } },
    { id = 'treasury_pay', name = '이자 정산', follow = true, cond = ready('vault'), text = '고리대금업자가 약속한 금화 자루를 내민다.',
      choices = { { label = '받는다', desc = '', apply = function(c) clear(c, 'vault'); c.s.gold = c.s.gold + 32; return '골드 +32' end } } },
    -- 조건부
    { id = 'lastlight', name = '순례자의 등불', cond = function(s) return s.lives <= 1 end, text = '등불이 켜진 탑 아래, 생명이 하나 남은 원정대를 순례자가 불러 세운다.',
      choices = {
        { label = '함께 기도한다', desc = '', apply = function(c) c.s.lives = math.min(c.s.maxLives, c.s.lives + 1); return '생명 +1' end },
        { label = '등불을 받는다', desc = '', can = notHeld('lantern'), apply = function(c) return c.addItem('lantern') .. '을(를) 손에 넣었다.' end },
      } },
    { id = 'rally', name = '집결의 나팔', cond = function(s) local _, n = topTrait(s); return n >= 3 end,
      text = '같은 깃발 아래 모인 병사들을 보고 흩어졌던 동료들이 나팔 소리를 따라 모여든다.',
      choices = {
        { label = '동료를 부른다', desc = '', apply = function(c)
          local tr = topTrait(c.s)
          local t = unitOf(c, function(t) return has(t.traits, tr) end)
          c.addUnit(t, 2)
          return UNIT[t].name .. ' ★2가 합류했다.'
        end },
        { label = '사기를 올린다', desc = '', apply = function(c)
          local tr = topTrait(c.s)
          local list = {}
          for _, u in ipairs(board(c.s)) do if has(UNIT[u.tpl].traits, tr) then list[#list + 1] = u end end
          buff(list, 0.15)
          return #list .. '명 +15%'
        end },
      } },
    { id = 'legend', name = '명장의 공방', cond = function(s) for _, u in ipairs(s.units) do if u.star >= 3 then return true end end return false end,
      text = '★3 유닛을 알아본 명장이 작업대를 내준다.',
      choices = {
        { label = '10골드를 낸다', desc = '골드 -10', can = gold(10), apply = function(c)
          c.s.gold = c.s.gold - 10; c.forge('radiant'); return '명장이 망치를 들었다.'
        end },
        { label = '무기를 손봐 달라고 한다', desc = '', apply = function(c)
          local b
          for _, u in ipairs(c.s.units) do if u.star >= 3 and (not b or (b.pos == nil and u.pos ~= nil)) then b = u end end -- 배치된 ★3 먼저
          b.bonus = b.bonus + 0.25
          return UNIT[b.tpl].name .. ' +25%'
        end },
      } },
    { id = 'collector', name = '보물 수집가', cond = hasRelic, text = '수집가가 원정대가 가진 보물을 알아보고 눈을 빛낸다.',
      choices = {
        { label = '보물을 판다', desc = '보물 하나 (가방 먼저)', apply = function(c) local n = takeRelic(c.s); c.s.gold = c.s.gold + 25; return n .. '을(를) 팔았다. 골드 +25' end },
        { label = '보물을 바꾼다', desc = '보물 하나 (가방 먼저)', apply = function(c)
          local n = takeRelic(c.s); c.forge('relic'); return n .. '을(를) 내주었다.'
        end },
        pass,
      } },
    { id = 'lateforge', name = '금지된 서고', cond = function(s, r) return r >= 8 end, text = '마법진이 빛나는 서고. 대가를 올리면 봉인된 물건을 불러낸다.',
      choices = {
        { label = '생명 1을 바친다', desc = '생명 -1', can = lastLife, apply = function(c)
          c.s.lives = c.s.lives - 1; c.s.gold = c.s.gold + 10; c.forge('relic'); return '골드 +10'
        end },
        { label = '대기석 ★2를 바친다', desc = '대기석 ★2 이상 유닛 하나 (가장 싼 것)',
          can = function(c) if not bench2(c.s) then return '대기석에 ★2 이상 유닛이 없습니다' end end,
          apply = function(c)
            local u = bench2(c.s)
            for i, x in ipairs(c.s.units) do if x == u then table.remove(c.s.units, i); break end end
            c.forge('radiant')
            return UNIT[u.tpl].name .. ' ★' .. u.star .. '이(가) 마법진 속으로 사라졌다.'
          end },
        pass,
      } },
    { id = 'blackblade', name = '검은 칼날', cond = function(s, r) return r >= 5 end, text = '버려진 옥좌에 검은 칼날이 꽂혀 피 냄새를 풍긴다.',
      choices = {
        { label = '칼날을 뽑는다', desc = '다음 전투 적 전원 화염', can = notHeld('cursed'), apply = function(c)
          c.s.curse = 'fire'; return c.addItem('cursed') .. '을(를) 얻었다.'
        end },
        { label = '칼자루 보석만 뗀다', desc = '', apply = function(c) c.s.gold = c.s.gold + 8; return '골드 +8' end },
      } },
    { id = 'guardian', name = '문의 수호자', cond = function(s) return themeOf(s) ~= nil end, text = '사슬에 묶인 문 앞에서, 처음 고른 테마 문의 수호자가 시험을 내겠다고 한다.',
      choices = {
        { label = '시험을 받는다', desc = '', apply = function(c)
          local th = themeOf(c.s)
          local t = unitOf(c, function(t) return t.theme == th end)
          c.addUnit(t, 2)
          return UNIT[t].name .. ' ★2가 합류했다.'
        end },
        { label = '길을 묻는다', desc = '', apply = function(c) c.s.xp = c.s.xp + 6; return '지휘 경험치 +6' end },
      } },
    -- 늘 나올 수 있는 것
    { id = 'oracle', name = '점성술사의 탑', text = '망원경이 달린 탑의 점성술사가 별의 배치를 읽어 주겠다고 한다.',
      choices = {
        { label = '8골드를 낸다', desc = '골드 -8', can = gold(8), apply = function(c) c.s.gold = c.s.gold - 8; c.augment(2); return '별이 길을 가리켰다.' end },
        { label = '별만 본다', desc = '', apply = function(c) c.s.augRerolls = c.s.augRerolls + 1; return '증강체 새로고침 +1' end },
      } },
    { id = 'tavern', name = '용병들의 모닥불', text = '모닥불 곁에서 용병들이 술잔을 기울이며 지난 전투 이야기를 늘어놓는다.',
      choices = {
        { label = '5골드로 한 잔 산다', desc = '골드 -5', can = gold(5), apply = function(c) c.s.gold = c.s.gold - 5; c.s.xp = c.s.xp + 6; return '지휘 경험치 +6' end },
        { label = '팔씨름에 5골드를 건다', desc = '골드 -5', can = gold(5), apply = function(c)
          c.s.gold = c.s.gold - 5
          if c.rand() < 0.5 then c.s.gold = c.s.gold + 15; c.out = 'win'; return '이겼다! 골드 +15' end
          c.out = 'lose'
          return '팔이 넘어갔다. 골드 -5'
        end },
        pass,
      } },
  }
  for _, e in ipairs(X) do M.EVENTS[#M.EVENTS + 1] = e end
end

M.EVENT = {}
for _, e in ipairs(M.EVENTS) do M.EVENT[e.id] = e end
-- 확장: 테마는 원정 처음에 하나만 고르므로 동방 상인은 문을 팔지 않는다
if require('core.extra').on then table.remove(M.EVENT.eastern.choices, 1) end

return M
