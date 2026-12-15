-- 사건 방: src/core/data/events.ts. 전투 사이의 선택지 사건 (무엇을 내주고 무엇을 받을지 고른다).
-- 상태 변경은 run.lua가 넘겨주는 c로만 한다:
-- c.s, c.addUnit(tpl, star), c.addItem(id?) → 이름, c.augment(rarity?), c.forge(kind), c.grantAug(id), c.topTpl(cost?), c.best(), c.rand()
local A = require 'core.data.augments'
local I = require 'core.data.items'
local floor = math.floor

local M = {}

local EAST_RELICS = { 'gourd', 'seal', 'talisman' }
local pass = { label = '지나친다', desc = '아무것도 하지 않는다.', apply = function() return '그냥 지나쳤다.' end }
local function gold(n) return function(c) if c.s.gold < n then return '골드가 ' .. n .. ' 필요합니다' end end end
local function lastLife(c) if c.s.lives <= 1 then return '생명이 하나뿐입니다' end end
local function hasBoard(c) if not c.best() then return '배치된 유닛이 없습니다' end end
local function has(list, x) for _, v in ipairs(list) do if v == x then return true end end return false end

M.EVENTS = {
  {
    id = 'peddler', name = '수상한 상인', text = '두건 쓴 상인이 빛나는 상자를 내민다. "값은 목숨 하나면 돼."',
    choices = {
      { label = '생명 1을 낸다', desc = '프리즘 증강체 셋 중 하나를 고른다.', can = lastLife, apply = function(c) c.s.lives = c.s.lives - 1; c.augment(3); return '상자가 열렸다.' end },
      pass,
    },
  },
  {
    id = 'well', name = '저주받은 우물', text = '우물 바닥에서 무언가 반짝인다. 동전을 던지면 무엇이 올라올까.',
    choices = {
      { label = '10골드를 던진다', desc = '절반 확률로 아이템 2개. 아니면 아무것도 없다.', can = gold(10), apply = function(c)
        c.s.gold = c.s.gold - 10
        if c.rand() < 0.5 then c.addItem(); c.addItem(); return '아이템 두 개가 떠올랐다!' end
        return '물소리만 들린다…'
      end },
      pass,
    },
  },
  {
    id = 'merc', name = '떠돌이 용병', text = '갈 곳 없는 용병이 일자리를 찾는다.',
    choices = {
      { label = '고용한다', desc = '주력 특성에 맞는 2골드 유닛 ★2가 합류한다.', apply = function(c) local t = c.topTpl(2); c.addUnit(t, 2); return '용병이 합류했다.' end },
      { label = '돈을 쥐여 보낸다', desc = '골드 +8.', apply = function(c) c.s.gold = c.s.gold + 8; return '용병이 고맙다며 떠났다. 골드 +8' end },
    },
  },
  {
    id = 'mirror', name = '거울의 방', text = '거울 속 병사가 손을 내민다. 거울 밖으로 나오고 싶은 모양이다.',
    choices = {
      { label = '손을 잡는다', desc = '가장 강한 배치 유닛의 복제(★ 한 단계 낮게, 최소 ★1)를 얻는다.', can = hasBoard, apply = function(c)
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
      { label = '증강체를 건다', desc = '가진 증강체 중 가장 낮은 등급 하나를 잃고, 프리즘 증강체 셋 중 하나를 고른다.',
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
      { label = '6골드로 교관을 부른다', desc = '배치된 유닛 전원 영구 +12%.', can = gold(6), apply = function(c)
        c.s.gold = c.s.gold - 6
        for _, u in ipairs(c.s.units) do if u.pos ~= nil then u.bonus = u.bonus + 0.12 end end
        return '전원 +12%'
      end },
      require('core.extra').on and { label = '혼자 훈련한다', desc = '훈련 교본을 얻는다. 원하는 유닛에게 끌어다 쓰면 영구 +30%.', apply = function(c)
        c.addItem('drillbook')
        return '훈련 교본을 얻었다. 강하게 만들 유닛에게 끌어다 놓으세요'
      end } or { label = '혼자 훈련한다', desc = '가장 강한 배치 유닛 하나 영구 +30%.', can = hasBoard, apply = function(c)
        local u = c.best()
        u.bonus = u.bonus + 0.3
        return '한 명이 크게 강해졌다. +30%'
      end },
    },
  },
  {
    id = 'barracks', name = '버려진 병영', text = '빈 침상이 많다. 병사를 더 데려갈 수 있겠지만, 냄새를 맡은 적이 몰려온다.',
    choices = {
      { label = '병영을 차지한다', desc = '배치 칸 +1 (영구). 대신 다음 전투의 적 전원이 거대 접두사.', apply = function(c)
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
      { label = '아이템 둘을 바친다', desc = '가방의 기본 아이템 두 개를 무작위 조합 아이템 하나로.',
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
      { label = '샘물을 마신다', desc = '증강체 새로고침 +2.', apply = function(c) c.s.augRerolls = c.s.augRerolls + 2; return '증강체 새로고침 +2' end },
      { label = '동전을 건진다', desc = '골드 +6.', apply = function(c) c.s.gold = c.s.gold + 6; return '골드 +6' end },
    },
  },
  {
    id = 'forge', name = '고대의 대장간', text = '꺼지지 않는 화로 곁에 주인 없는 모루가 놓여 있다. 무엇을 바치느냐에 따라 다른 것이 만들어진다.',
    choices = {
      { label = '20골드를 바친다', desc = '유물 셋 중 하나를 고른다. 유물은 다른 아이템과 합쳐지지 않는 고유 아이템이다.', can = gold(20), apply = function(c)
        c.s.gold = c.s.gold - 20
        c.forge('relic')
        return '모루 위에 낯선 물건이 놓였다.'
      end },
      { label = '생명 1을 바친다', desc = '찬란한 아이템 셋 중 하나를 고른다. 조합 아이템의 효과가 모두 두 배다.', can = lastLife, apply = function(c)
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
      { label = '10골드로 길을 묻는다', desc = '프리즘 증강체 동방의 부름을 얻는다: 동방 유닛이 상점에 나오고(첫 칸 고정), 동방 특성 +1, 체력·공격력 +50%, 지금 동방 유닛 ★2 하나가 합류.',
        can = function(c) if has(c.s.augments, 'gate_east') then return '이미 동방의 부름이 있습니다' end; return gold(10)(c) end,
        apply = function(c) c.s.gold = c.s.gold - 10; c.grantAug('gate_east'); return '상인이 동쪽으로 가는 길을 일러 주었다. 동방의 부름!' end },
      { label = '12골드로 보물을 산다', desc = '동방 유물 하나 (취권 호리병·전국 옥새·봉인 부적 중 무작위). 유물은 다른 아이템과 합쳐지지 않는다.', can = gold(12), apply = function(c)
        local id = EAST_RELICS[floor(c.rand() * #EAST_RELICS) + 1]
        c.s.gold = c.s.gold - 12
        return c.addItem(id) .. '을(를) 손에 넣었다.'
      end },
      pass,
    },
  },
}
M.EVENT = {}
for _, e in ipairs(M.EVENTS) do M.EVENT[e.id] = e end
-- 확장: 테마는 원정 처음에 하나만 고르므로 동방 상인은 문을 팔지 않는다
if require('core.extra').on then table.remove(M.EVENT.eastern.choices, 1) end

return M
