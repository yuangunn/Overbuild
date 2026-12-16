local U = require 'core.data.units'
-- 원정 화면 찍기 (love love --uishot): 사령관 → 테마 선택 → 선택지 숨기기 → 끌어서 사기 → 아이템 조합 미리보기 → 조합표. 진짜 저장은 쓰지 않는다
local UI = require 'ui.ui'
local R = require 'core.run'
local I = require 'core.data.items'
local M = {}
M.__index = M

function M.new()
  local P = require 'ui.prep'
  P.noSave, P.forceHints = true, true
  local m = require('core.meta').default()
  m.gacha = false -- 뽑기 원정은 해금한 테마가 없으면 테마 선택을 건너뛴다
  require('ui.profile').use(m, true) -- 처음 하는 사람의 진행 데이터 (저장하지 않음)
  P.start(3, R.newRun(m, 3)) -- P.noSave면 P.start가 기본 데이터(뽑기 켬)로 원정을 만드니 미리 만들어 넘긴다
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
  [84] = function(s) s:shot('theme') end, -- 사령관 고르기 연출(0.43초)이 끝난 뒤
  [86] = function(s) local a = s.P.cur().augChoices[1]; s.P.act({ act = 'pickAug', arg = a, key = 'pickAug:' .. a }) end,
  [116] = function(s) s:shot('hint_buy') end,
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
    run.items[#run.items + 1] = I.REMOVER -- 뽑기 원정이 아니라 회수기를 따로 준다
    local k = #run.items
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
  [139] = function(s) local run = s.P.cur(); run.gold = 60; for _ = 1, 3 do assert(not R.inject(run, s.uid)) end; print('오버빌드:', R.overOf(R.unitById(run, s.uid)), '단계') end, -- 오버빌드 3단계
  [140] = function(s) s:shot('over') end,
  [141] = function(s) -- 숨은 인연: 삿갓 검객 + 검성을 판에 놓으면 컷인
    local run = s.P.cur()
    run.bonusSlots = (run.bonusSlots or 0) + 2
    R.addUnit(run, 'swordsman', 1); R.addUnit(run, 'swordsaint', 1)
    local n = #run.units
    s.P.act({ act = 'unit', arg = run.units[n - 1].id }); s.P.act({ act = 'cell', arg = 6 })
    s.P.act({ act = 'unit', arg = run.units[n].id }); s.P.act({ act = 'cell', arg = 7 })
    local b = R.activeBonds(run)
    print('켜진 인연:', b[1] and b[1].id, '이번 원정 기록:', table.concat(run.bondsSeen or {}, ','))
    s.P.cutAt(1.2)
  end,
  [143] = function(s) s:shot('bond') end,
  [145] = function(s) -- 4·5골드 카드 틀도 보이게
    s.P.cutAt(nil)
    local run = s.P.cur()
    if U.UNIT.judge then run.shop[3], run.shop[4] = 'judge', 'ancientdragon' end
  end,
  [146] = function(s) -- 찜: 상점 첫 칸과 둘째 칸 유닛을 찜하고 새로고침을 누르면 확인 창
    local run = s.P.cur()
    run.want = { run.shop[1], 'archer', 'golem' }
    s.P.mousemoved(4, 300)
    s.P.act({ act = 'reroll' })
  end,
  [149] = function(s) s:shot('want') end,
  [151] = function(s)
    local run = s.P.cur()
    local function key() local t = {}; for i, v in ipairs(run.shop) do t[i] = tostring(v) end return table.concat(t, ',') end
    local before = key()
    s.P.act({ act = 'rerollNo' })
    assert(key() == before, '취소했는데 상점이 바뀜')
    s.P.act({ act = 'reroll' }); s.P.act({ act = 'reroll' })
    print('찜 확인 뒤 새로고침:', key() ~= before)
    run.want = {}
  end,
  [152] = function(s) -- 사면 성급이 오르는 카드: 골렘 ★3(★2 둘 + ★1 둘), 명궁 ★2(★1 둘)
    local run = s.P.cur()
    for _, u in ipairs(R.benchOf(run)) do R.sell(run, u.id) end
    for _, st in ipairs({ 2, 2, 1, 1 }) do R.addUnit(run, 'golem', st) end
    for _ = 1, 2 do R.addUnit(run, 'archer', 1) end
    run.shop[1], run.shop[2], run.gold = 'golem', 'archer', 50
    s:shot('starup')
  end,
  [153] = function(s) -- 유닛에 낀 아이템: 조합 아이템 하나 + 기본 아이템 둘
    local run = s.P.cur()
    local u = R.benchOf(run)[1]
    u.items = { 'execblade', 'sword', 'crystal' }
    s.iu = u.id
    assert(not R.buy(run, 5)) -- 산 칸에는 카드 뒷면
  end,
  [154] = function(s) -- 낀 아이템 칸에 마우스를 올린다 (영역은 앞 프레임에 등록된 것)
    local UI = require 'ui.ui'
    for _, r in ipairs(UI.regions) do
      if r.key == 'uitem:' .. s.iu .. ':1' then s.P.mousemoved(r.x + r.w / 2, r.y + r.h / 2) end
    end
  end,
  [155] = function(s) assert(require('ui.ui').hoverKey == 'uitem:' .. s.iu .. ':1', '낀 아이템에 올렸는데 설명창 영역이 아님'); s:shot('itemtip_combo') end,
  [156] = function(s)
    local UI = require 'ui.ui'
    for _, r in ipairs(UI.regions) do
      if r.key == 'uitem:' .. s.iu .. ':2' then s.P.mousemoved(r.x + r.w / 2, r.y + r.h / 2) end
    end
  end,
  [157] = function(s) s:shot('itemtip_basic') end,
  [158] = function(s) s.P.mousemoved(4, 300); s.P.act({ act = 'recipe' }) end,
  [160] = function(s) s:shot('recipe') end,
  [162] = function(s) -- 떠돌이 상인 (물약 선반) — 갈림길에서 상인을 고른 것처럼
    s.P.act({ act = 'recipe' })
    local run = s.P.cur()
    run.queue, run.paths, run.after = { 'path' }, { { kind = 'shop' } }, true
    R.pickPath(run, 1)
    print('상인 물건:'); for _, o in ipairs(run.offers or {}) do print('', o.kind, o.id, o.price) end
  end,
  [180] = function(s) s:shot('merchant') end,
  [181] = function(s) -- 상인 창에서 '가방·판 보기': 소모품 겹치기, 기본 아이템 둘을 눌러 합치기
    local run = s.P.cur()
    run.items = { 'sword', 'crystal', 'p_hp', 'p_hp', 'remover', 'remover', 'remover', 'feather' }
    s.P.act({ act = 'peek' })
    s.P.mousemoved(4, 300) -- 설명창이 가리지 않게 마우스를 치운다
  end,
  [183] = function(s) s:shot('merchant_peek') end,
  [185] = function(s)
    local run = s.P.cur()
    s.P.act({ act = 'item', arg = 1 }); s.P.act({ act = 'item', arg = 2 })
    print('가방에서 조합:', table.concat(run.items, ','))
    assert(run.items[#run.items] == 'spellspear', '대검+마나 수정 → 마력의 창이 아님')
    s.P.act({ act = 'peekOff' })
  end,
  [186] = function(s) -- 물약을 사서 유닛에 쓰기
    local run = s.P.cur()
    local bought
    for i, o in ipairs(run.offers) do if o.kind == 'tool' and o.id ~= I.REMOVER then assert(not R.buyOffer(run, i)); bought = true; break end end
    if not bought then for id, it in pairs(I.ITEM) do if it.up then run.items[#run.items + 1] = id; break end end end -- 도구 선반은 뽑기 원정에만 있다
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
    -- 정예 전리품: 배치 칸 / 아이템 두 개 / 확장 유닛
    run.queue, run.room = { 'reward' }, nil
    run.last = { kind = 'elite' }
    run.rewardChoices = { { kind = 'slot' }, { kind = 'item', ids = { 'sword', 'crystal' } }, { kind = 'unit', tpl = U.UNIT.powderman and 'powderman' or 'archer', star = 1 } }
  end,
  [190] = function(s) s:shot('reward') end,
  [192] = function(s) -- 지역 지도: 5라운드를 마치고 폐허로 (이동 장면 → 지도, 문마다 적 전투력·예상 승률. 모의전은 프레임마다 한 판씩이라 기다린다)
    local run = s.P.cur()
    run.round, run.queue, run.room, run.wave.spawns = 5, {}, nil, {}
    R.leaveRoom(run)
    print('지도 갈림길:', run.queue[1], #run.paths)
  end,
  [250] = function(s) s:shot('zone_cut') end,
  [330] = function(s) s:shot('path_power') end,
  [332] = function(s) s.P.act({ act = 'pickPath', arg = 1, key = 'pickPath:1' }) end,
  [342] = function(s) s:shot('map_walk') end,
  [380] = function(s) s:shot('power') end, -- 지점에 들어가 준비 화면 윗줄의 전투력·승률
  [382] = function(s) local run = s.P.cur(); run.queue, run.room, run.over = {}, nil, 'lose'; s.P.settleRun() end, -- 실제 정산 (별조각·전당)
  [390] = function(s) s:shot('end') end,
  [405] = function(s) for _, f in ipairs(s.files) do print(f) end; love.event.quit(0) end,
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
