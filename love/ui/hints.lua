-- 처음 안내: 강제 튜토리얼 대신, 그 상황이 처음 올 때 해당 자리 옆에 짧은 글 하나.
-- 누르면 다음 안내로 넘어가고 '안내 끄기'로 모두 끈다. 본 안내는 진행 데이터 hintSeen에, 켜고 끄기는 설정(opt.hints)에.
local lg = love.graphics
local G = require 'ui.gfx'
local K = require 'ui.kit'
local UI = require 'ui.ui'
local I = require 'core.data.items'
local Profile = require 'ui.profile'

local H = {}
local TXT, DIM, GOLD = '#deeed6', '#8595a1', '#dad45e'

local function hasItem(s, pred)
  for _, id in ipairs(s.items) do if pred(I.ITEM[id]) then return true end end
  return false
end

-- c = { s = 원정, m = 열린 창 종류(nil이면 준비 화면), board = 판 위 유닛 수, syn = 켜진 시너지가 있나 }
-- x, y = 글상자 왼쪽 위 (가상 화면 960×540), w = 넓이. 준비 화면 안내는 누를 일이 없는 적 칸 아래쪽, 고르기 화면 안내는 왼쪽 아래에 둔다
H.LIST = {
  { id = 'buy', x = 606, y = 170, w = 240, when = function(c) return not c.m and c.s.round == 1 and c.board == 0 end,
    text = '아래 상점 카드를 판의 빈 칸으로 끌어 놓으면 사서 바로 배치합니다. 누르기만 해도 삽니다.' },
  { id = 'fight', x = 606, y = 170, w = 240, when = function(c) return not c.m and c.board > 0 and c.s.round == 1 end,
    text = "준비가 끝나면 '전투 시작'. 싸움은 자동으로 진행됩니다." },
  { id = 'synergy', x = 606, y = 170, w = 240, when = function(c) return not c.m and c.syn end,
    text = '같은 특성 유닛을 모으면 왼쪽 시너지가 켜집니다. 아이콘에 마우스를 올리면 효과가 보입니다.' },
  { id = 'path', x = 8, y = 462, w = 300, when = function(c) return c.m == 'path' end,
    text = '갈림길: 다음에 갈 곳을 고릅니다. 상인·휴식처·사건은 전투 대신 들르는 곳입니다.' },
  { id = 'theme', x = 8, y = 462, w = 340, when = function(c) return c.m == 'aug' and c.s.queue[1] == 'theme' end,
    text = "고른 테마의 유닛과 카드 아래 출신 넷의 유닛이 이번 원정 상점에 나옵니다. 원정 중에는 바뀌지 않습니다." },
  { id = 'aug', x = 8, y = 462, w = 340, when = function(c) return c.m == 'aug' and c.s.queue[1] ~= 'theme' end,
    text = "증강체는 이번 원정 내내 남습니다. 둘이 맞물리면 숨은 '공명'이 켜집니다. '선택지 숨기기'로 판을 보며 고를 수 있습니다." },
  { id = 'merge', x = 606, y = 170, w = 240, when = function(c) return not c.m and c.s.round >= 2 end,
    text = "같은 유닛 3개가 모이면 ★2로 합쳐집니다. 대기석의 '정렬'로 같은 유닛끼리 모아 볼 수 있습니다." },
  { id = 'item', x = 606, y = 170, w = 240, when = function(c) return not c.m and hasItem(c.s, function(it) return not it.tool end) end,
    text = "아이템은 유닛 위로 끌어 끼웁니다(유닛당 3개). 기본 아이템 둘을 한 유닛에 끼우면 조합됩니다. 오른쪽 '조합표' 참고." },
  { id = 'potion', x = 606, y = 170, w = 240, when = function(c) return not c.m and hasItem(c.s, function(it) return it.up end) end,
    text = '물약은 유닛에 끌어 놓으면 그 유닛 능력치가 영구히 오릅니다. 아이템 칸을 쓰지 않습니다.' },
  { id = 'over', x = 606, y = 170, w = 240, when = function(c) return require('core.extra').on and not c.m and c.s.round >= 2 and c.s.gold >= 4 and c.board > 0 end,
    text = '오른쪽 위 오버빌드 아이콘을 유닛에 끌어 놓으면 골드를 내고 그 유닛을 한 단계 더 쌓습니다. 강해지는 만큼 전투 중 폭주할 확률이 오릅니다.' },
  { id = 'xp', x = 606, y = 170, w = 240, when = function(c) return not c.m and c.s.round >= 3 end,
    text = '경험치를 사서 지휘 레벨을 올리면 판에 놓을 수 있는 유닛 수가 늘어납니다.' },
  { id = 'gold', x = 606, y = 170, w = 240, when = function(c) return not c.m and c.s.round >= 4 end,
    text = '라운드가 끝나면 5골드 이상을 받습니다(지면 1골드 더). 남은 골드는 다음 라운드로 넘어갑니다.' },
}

local function seen(m)
  m.hintSeen = type(m.hintSeen) == 'table' and m.hintSeen or {}
  return m.hintSeen
end

function H.current(c)
  local m = Profile.get()
  if type(m.opt) == 'table' and m.opt.hints == false then return nil end
  local done = {}
  for _, id in ipairs(seen(m)) do done[id] = true end
  for _, h in ipairs(H.LIST) do
    if not done[h.id] and h.when(c) then return h end
  end
end

function H.draw(c)
  local h = H.current(c)
  if not h then return end
  local ph = G.paraH(h.text, h.w - 20, 12)
  local bh = ph + 30
  local x, y = math.max(2, math.min(960 - h.w - 2, h.x)), math.max(28, math.min(540 - bh - 2, h.y))
  G.color('#140c1c', 0.5); lg.rectangle('fill', x + 3, y + 3, h.w, bh)
  K.nine('tooltip', x, y, h.w, bh, 12, 6)
  G.color(GOLD); lg.rectangle('line', x + 0.5, y + 0.5, h.w - 1, bh - 1)
  G.para(h.text, x + 10, y + 8, h.w - 20, 12, TXT, 1)
  UI.hit({ x = x, y = y, w = h.w, h = bh, act = 'hintOk', arg = h.id, key = 'hint' })
  G.txt('눌러서 닫기', x + 10, y + bh - 11, 12, DIM, 1, { align = 'left', bold = false })
  local off = UI.isHover('hintOff')
  G.txt('안내 끄기', x + h.w - 10, y + bh - 11, 12, off and GOLD or DIM, 1, { align = 'right', bold = false })
  local ow = G.tw('안내 끄기')
  UI.hit({ x = x + h.w - 14 - ow, y = y + bh - 20, w = ow + 8, h = 18, act = 'hintOff', key = 'hintOff' })
end

function H.act(r)
  local m = Profile.get()
  if r.act == 'hintOff' then
    m.opt = m.opt or {}
    m.opt.hints = false
  else
    local list = seen(m)
    list[#list + 1] = r.arg
  end
  Profile.save()
end

return H
