-- 원정 화면 찍기 (love love --uishot): 선택지 숨기기 → 끌어서 사기 → 아이템 조합 미리보기 → 조합표. 진짜 저장은 쓰지 않는다
local UI = require 'ui.ui'
local R = require 'core.run'
local I = require 'core.data.items'
local M = {}
M.__index = M

function M.new()
  local P = require 'ui.prep'
  P.noSave, P.forceHints = true, true
  require('ui.profile').use(require('core.meta').default(), true) -- 처음 하는 사람의 진행 데이터 (저장하지 않음)
  P.start(3)
  return setmetatable({ f = 0, files = {}, P = P }, M)
end

local function hit(pred)
  for i = #UI.prev, 1, -1 do if pred(UI.prev[i]) then return UI.prev[i] end end
end
local function mid(r) return r.x + r.w / 2, r.y + r.h / 2 end

local STEPS = {
  [30] = function(s) s:shot('cmd') end,
  [32] = function(s) s.P.act({ act = 'peek' }) end,
  [50] = function(s) s:shot('peek') end,
  [52] = function(s) s.P.act({ act = 'peekOff' }); local c = s.P.cur().cmdChoices[1]; s.P.act({ act = 'pickCmd', arg = c, key = 'pickCmd:' .. c }) end,
  [77] = function(s) Settings.open = true end,
  [80] = function(s) s:shot('settings') end,
  [82] = function(s) Settings.open = false end,
  [110] = function(s) s:shot('hint_buy') end,
  [120] = function(s) -- 상점 첫 카드를 판 칸으로 끌어 놓기
    local run = s.P.cur()
    run.gold = 50
    local card = hit(function(r) return r.drag and r.drag[1] == 'shop' end)
    local cell = hit(function(r) return r.drop == 'cell' end)
    assert(card and cell, '상점 카드나 칸을 못 찾음')
    s.tpl, s.cell = run.shop[card.drag[2]], cell.arg
    local x, y = mid(card)
    s.P.mousepressed(x, y, 1); s.P.mousemoved(x + 10, y - 10)
    x, y = mid(cell); s.P.mousemoved(x, y); s.P.mousereleased(x, y, 1)
    local placed
    for _, u in ipairs(run.units) do if u.tpl == s.tpl and u.pos == s.cell then placed = u end end
    print('끌어서 사기:', s.tpl, '→ 칸', s.cell, placed and '성공' or '실패')
    assert(placed, '끌어 놓은 칸에 유닛이 없음')
    s.uid = placed.id
    -- 조합 미리보기: 기본 아이템 하나를 끼우고 다른 하나를 그 유닛 위로 끌고 있는 상태
    local a, b = I.ITEMS[1].id, I.ITEMS[2].id
    run.items[#run.items + 1] = a
    assert(not R.equip(run, #run.items, placed.id))
    run.items[#run.items + 1] = b
    s.want = I.recipeOf(a, b).name
  end,
  [125] = function(s)
    local run = s.P.cur()
    local item = hit(function(r) return r.drag and r.drag[1] == 'item' and r.drag[2] == #run.items end)
    local unit = hit(function(r) return r.drop == 'unit' and r.arg == s.uid end)
    local x, y = mid(item)
    s.P.mousepressed(x, y, 1); s.P.mousemoved(x + 10, y + 10)
    s.ux, s.uy = mid(unit); s.P.mousemoved(s.ux, s.uy)
    print('조합 미리보기 기대:', s.want)
  end,
  [130] = function(s) s:shot('combine') end,
  [132] = function(s)
    local run = s.P.cur()
    s.P.mousereleased(s.ux, s.uy, 1)
    local u = R.unitById(run, s.uid)
    print('놓은 뒤 유닛 아이템:', table.concat(u.items, ','))
    -- 회수기를 그 유닛에
    local k
    for i, it in ipairs(run.items) do if it == I.REMOVER then k = i end end
    assert(k and not R.equip(run, k, s.uid))
    print('회수 뒤 유닛 아이템 수:', #u.items, '아이템 칸:', table.concat(run.items, ','))
    assert(#u.items == 0)
  end,
  [134] = function(s) -- 대기석 정렬: 섞어 넣고 정렬 단추
    local run = s.P.cur()
    for _, id in ipairs({ 'apprentice', 'shieldbearer', 'frostwitch', 'apprentice', 'monk' }) do R.addUnit(run, id, 1) end
    local function names() local t = {} for _, u in ipairs(R.benchOf(run)) do t[#t + 1] = u.tpl .. u.star end return table.concat(t, ' ') end
    print('정렬 전:', names())
    s.P.act({ act = 'sortBench', key = 'sortBench' })
    print('정렬 뒤:', names())
  end,
  [138] = function(s) s:shot('bench') end,
  [140] = function(s) s.P.act({ act = 'recipe' }) end,
  [160] = function(s) s:shot('recipe') end,
  [162] = function(s) -- 떠돌이 상인 (물약 선반) — 갈림길에서 상인을 고른 것처럼
    s.P.act({ act = 'recipe' })
    local run = s.P.cur()
    run.queue, run.paths, run.after = { 'path' }, { { kind = 'shop' } }, true
    R.pickPath(run, 1)
    print('상인 물건:'); for _, o in ipairs(run.offers or {}) do print('', o.kind, o.id, o.price) end
  end,
  [180] = function(s) s:shot('merchant') end,
  [182] = function(s) -- 물약을 사서 유닛에 쓰기
    local run = s.P.cur()
    for i, o in ipairs(run.offers) do if o.kind == 'tool' and o.id ~= I.REMOVER then assert(not R.buyOffer(run, i)); break end end
    local k = #run.items
    local p = I.ITEM[run.items[k]]
    assert(p.up, '물약이 아이템 칸에 없음')
    local u = R.unitById(run, s.uid)
    local before = #u.items
    assert(not R.equip(run, k, s.uid))
    print('물약 사용:', p.name, p.up, u.up[p.up], '유닛 아이템 칸 그대로:', #u.items == before)
    -- 전투에서 실제로 오르는지
    local b0 = R.buildBattle(run)
    if b0 then for _, f in ipairs(b0.fighters) do if f.owner == s.uid then print('전투 능력치:', f.maxHp, f.atk, f.asBonus) end end end
    -- 끝 화면: 증강체 25개
    local A = require 'core.data.augments'
    run.augments = {}
    for i = 1, 25 do run.augments[i] = A.AUGMENTS[i].id end
    run.queue, run.room, run.over = {}, nil, 'lose'
  end,
  [200] = function(s) s:shot('end') end,
  [215] = function(s) for _, f in ipairs(s.files) do print(f) end; love.event.quit(0) end,
}

function M:shot(tag) self.pending = tag end
function M:update(dt)
  self.f = self.f + 1
  self.P.update(1 / 60)
  local st = STEPS[self.f]
  if st then st(self) end
end
function M:draw() self.P.draw() end
function M:afterDraw()
  if self.pending then
    local file = 'uishot_' .. self.pending .. '.png'
    love.graphics.captureScreenshot(file)
    self.files[#self.files + 1] = love.filesystem.getSaveDirectory() .. '/' .. file
    self.pending = nil
  end
end

return M
