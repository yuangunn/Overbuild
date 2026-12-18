-- 설명창: 키({ 종류, 값 })마다 내용 줄을 만들고 그린다. src/ui/app.ts tipHTML과 같은 내용.
-- 종류: u 내 유닛 · t 상점 유닛 · e 이번 적 · x 정예 예고 · a 증강체 · r 공명 · s 특성 · c 사령관 · h 위험도 · l 지휘 레벨 · i 아이템 · z 시드
local lg = love.graphics
local G = require 'ui.gfx'
local K = require 'ui.kit'
local Spr = require 'ui.sprites'
local R = require 'core.run'
local B = require 'core.battle'
local U = require 'core.data.units'
local A = require 'core.data.augments'
local I = require 'core.data.items'
local T = require 'core.data.traits'
local EN = require 'core.data.enemies'
local C = require 'core.data.commanders'
local H = require 'core.data.heat'
local EVOS = require 'core.data.evolutions'
local fmt = require('ui.arena').fmt
local floor, min, max = math.floor, math.min, math.max

local M = {}
M.W = 212
local PAD = 10
local DIM, GOLD, GOOD, BAD, TXT = '#8595a1', '#dad45e', '#6daa2c', '#d04648', '#deeed6'
M.RARITY = { '실버', '골드', '프리즘' }
M.RAR_C = { '#cbdbfc', '#dad45e', '#d77bba' }
M.TIER_NAME = { combo = '조합', radiant = '찬란한 아이템', relic = '보물' }
local stars = function(n) return ('★'):rep(n) end
M.stars = stars

local function resOf(id) for _, r in ipairs(A.RESONANCES) do if r.id == id then return r end end end
M.resOf = resOf
local function other(r, id) return r.pair[1] == id and r.pair[2] or r.pair[1] end

local function unitRows(t, star, extra, evolved)
  local m = B.STAR_MULT[star]
  local e = EVOS[t.id]
  local rows = {
    { t = 'head', spr = t.id, side = 0, title = t.name, tc = TXT, tag = stars(star) .. '  ' .. (t.custom and '나만의 영웅' or t.cost .. '골드'), tagc = GOLD },
    { t = 'traits', ids = t.traits },
    { t = 'p', s = ('체력 %s · 공격 %s\n공속 %s/초 · 사거리 %d'):format(fmt(t.hp * m), fmt(t.atk * m), t.as, t.range), c = DIM },
  }
  if evolved and e then
    rows[#rows + 1] = { t = 'p', s = e.name .. ' (진화) · 마나 ' .. t.mana, c = GOLD, bold = true }
    rows[#rows + 1] = { t = 'p', s = e.desc }
  else
    rows[#rows + 1] = { t = 'p', s = t.skillName .. ' · 마나 ' .. t.mana, c = '#6dc2ca', bold = true }
    rows[#rows + 1] = { t = 'p', s = t.skillDesc }
    if e then rows[#rows + 1] = { t = 'p', s = '진화: ★3 + ' .. I.ITEM[e.item].name .. ' → ' .. e.name, c = DIM, icon = e.item } end
  end
  for _, r in ipairs(extra or {}) do rows[#rows + 1] = r end
  return rows
end
M.unitRows = unitRows -- 출정 준비·덱 편집의 유닛 설명창

function M.rows(key, run, meta)
  local k, v = key[1], key[2]
  if k == 'u' and run then
    local u = R.unitById(run, v)
    if not u then return nil end
    local extra = {}
    if u.bonus ~= 0 then extra[#extra + 1] = { t = 'p', s = ('성장 +%d%%'):format(floor(u.bonus * 100 + 0.5)), c = GOOD } end
    local ov = R.overOf(u)
    if ov > 0 then extra[#extra + 1] = { t = 'p', s = ('오버빌드 %d단계 · 전투마다 폭주 확률 %d%%'):format(ov, floor(R.overRisk(run, ov) * 100 + 0.5)), c = BAD } end
    if u.up then -- 물약
      local ps = {}
      for _, p in ipairs(I.POTIONS) do
        local v = u.up[p.up]
        if v and v > 0 then ps[#ps + 1] = ('%s +%d%%'):format(p.stat, floor(v * 100 + 0.5)) end
      end
      if #ps > 0 then extra[#extra + 1] = { t = 'p', s = '물약: ' .. table.concat(ps, ' · '), c = GOOD } end
    end
    -- 낀 아이템은 이름만 (설명까지 쓰면 셋이면 창이 화면을 넘는다 — 자세한 건 아이템 칸에 올려서)
    for _, it in ipairs(u.items) do extra[#extra + 1] = { t = 'p', s = I.ITEM[it].name, icon = it, c = '#dad45e' } end
    extra[#extra + 1] = { t = 'p', s = ('판매 %d골드'):format(R.sellValue(u)), c = DIM }
    return unitRows(U.UNIT[u.tpl], u.star, extra, R.evoOf(u) ~= nil)
  end
  if k == 'n' then -- 샌드박스 팔레트: 아군·적 틀
    local t = R.tplOf(v)
    if not t then return nil end
    if U.UNIT[v] then return unitRows(t, 1, {}) end
    local rows = { { t = 'head', spr = t.id, side = 1, title = t.name, tc = TXT, tag = t.boss and '보스' or '적', tagc = BAD },
      { t = 'p', s = ('체력 %s · 공격 %s\n공속 %s/초 · 사거리 %d'):format(fmt(t.hp), fmt(t.atk), t.as, t.range), c = DIM } }
    if t.skillName and t.skillName ~= '' then rows[#rows + 1] = { t = 'p', s = t.skillName .. ' — ' .. (t.skillDesc or ''), c = '#6dc2ca' } end
    return rows
  end
  if k == 'b' then -- 숨은 인연 (확장)
    local bd = require('core.data.bonds').BOND[v]
    if not bd then return nil end
    local names = {}
    for _, id in ipairs(bd.units) do names[#names + 1] = U.UNIT[id].name end
    local ic = love.filesystem.getInfo('assets/icons/' .. bd.id .. '.png') and bd.id or 'charm'
    return { { t = 'head', icon = ic, title = bd.name, tc = GOLD, tag = '숨은 인연', tagc = '#ff9d3c' },
      { t = 'p', s = table.concat(names, ' + '), c = DIM }, { t = 'p', s = bd.desc } }
  end
  if k == 't' then
    local rows
    if key[3] then rows = unitRows(U.UNIT[v], key[3], {}) -- 전리품 영입 카드: { 't', 틀, 성급 }
    else
      local full = run and not R.canAdd(run, v)
      rows = unitRows(U.UNIT[v], 1, full and { { t = 'p', s = '자리 없음', c = BAD } } or {})
    end
    if Spr.card(v, true) then table.insert(rows, 1, { t = 'art', id = v }) end -- 상점·영입: 맨 위에 카드 일러스트 배너
    return rows
  end
  if k == 'x' and run then
    local id = (run.elites or {})[v]
    local t = id and EN.ENEMIES[id]
    if not t then return nil end
    return {
      { t = 'head', spr = t.id, side = 1, title = v .. '라운드 · ' .. t.name, tc = TXT },
      { t = 'p', s = t.skillName, c = '#6dc2ca', bold = true }, { t = 'p', s = t.skillDesc },
      { t = 'p', s = '원정 시작 때 정해짐', c = DIM },
    }
  end
  if k == 'e' and run then
    local sp = run.wave.spawns[v]
    local t = sp and R.tplOf(sp.tpl)
    if not t then return nil end
    local a = sp.aff and EN.AFFIX[sp.aff]
    local m = sp.mult * B.STAR_MULT[sp.star or 1] * R.heatMult(run)
    local rows = {
      { t = 'head', spr = t.id, side = 1, title = (a and a.name .. ' ' or '') .. t.name, tc = a and a.color or TXT, tag = (sp.star or 1) > 1 and stars(sp.star) or nil, tagc = GOLD },
      { t = 'p', s = ('체력 %s · 공격 %s · 사거리 %d%s'):format(fmt(t.hp * m), fmt(t.atk * m), t.range, (sp.armor or 0) ~= 0 and ' · 방어 +' .. sp.armor or ''), c = DIM },
    }
    if t.skillName then rows[#rows + 1] = { t = 'p', s = t.skillName, c = '#6dc2ca', bold = true }; rows[#rows + 1] = { t = 'p', s = t.skillDesc } end
    if a then rows[#rows + 1] = { t = 'p', s = a.name .. ' — ' .. a.desc, c = a.color } end
    return rows
  end
  if k == 'a' then
    local a = A.AUG[v]
    local rows = { { t = 'head', icon = v, title = a.name, tc = M.RAR_C[a.rarity], tag = M.RARITY[a.rarity], tagc = M.RAR_C[a.rarity] }, { t = 'p', s = a.desc } }
    if run and run.origins and v:sub(1, 5) == 'gate_' and R.includes(run.augments, v) then -- 테마 고르기에서 함께 정한 출신 넷
      local ns = {}
      for _, o in ipairs(run.origins) do ns[#ns + 1] = T.TRAITS[o].name end
      rows[#rows + 1] = { t = 'p', s = '이번 원정 출신: ' .. table.concat(ns, ' · '), c = GOLD }
    end
    for _, r in ipairs(A.RESONANCES) do
      if r.pair[1] == v or r.pair[2] == v then rows[#rows + 1] = { t = 'p', s = '공명 짝: ' .. A.AUG[other(r, v)].name, c = DIM, icon = other(r, v) } end
    end
    return rows
  end
  if k == 'r' then
    local r = resOf(v)
    return { { t = 'head', icon = v, title = r.name, tc = GOLD, tag = '공명', tagc = GOLD }, { t = 'p', s = r.desc },
      { t = 'p', s = A.AUG[r.pair[1]].name .. ' + ' .. A.AUG[r.pair[2]].name, c = DIM } }
  end
  if k == 's' then
    local d = T.TRAITS[v]
    local sy
    for _, x in ipairs(run and R.synergies(run) or {}) do if x.id == v then sy = x end end
    local rows = { { t = 'head', icon = v, title = d.name, tc = d.color, tag = sy and sy.crest and '문장: 효과 2배' or nil, tagc = GOLD } }
    for i, n in ipairs(d.tiers) do rows[#rows + 1] = { t = 'p', s = ('(%d) %s'):format(n, d.desc[i]), c = sy and sy.tier >= i and GOOD or DIM } end
    local who = {}
    for _, t in ipairs(U.UNITS) do
      if not t.custom and (not t.locked or (run and R.includes(run.unlocked, 'u_' .. t.id))) and R.includes(t.traits, v) then who[#who + 1] = (t.name:gsub(' ', '\194\160')) end -- 이름 안 띄어쓰기에서는 줄을 바꾸지 않는다
    end
    rows[#rows + 1] = { t = 'p', s = table.concat(who, ' · '), c = TXT }
    return rows
  end
  if k == 'c' and run and run.cmd then
    local c = C.CMD[run.cmd]
    local rows = { { t = 'head', portrait = M.cmdArt(c.id), title = c.name, tc = TXT, tag = '사령관 · ' .. (c.active and '능력' or '패시브'), tagc = DIM }, { t = 'p', s = c.desc } }
    if run.deck and M.originRow(c) then rows[#rows + 1] = M.originRow(c) end
    if c.active and run.cmdUsed then rows[#rows + 1] = { t = 'p', s = '이번 라운드 사용함', c = DIM } end
    return rows
  end
  if k == 'h' and run then
    local heat = H.heatOf(run.heat)
    local rows = { { t = 'head', icon = 'elite', title = '위험도 ' .. heat, tc = BAD, tag = ('별조각 ×%.1f'):format(H.shardMult(heat)), tagc = GOLD } }
    for _, h in ipairs(H.HEAT) do
      local n = R.heatRank(run, h.id)
      if n ~= 0 then rows[#rows + 1] = { t = 'p', s = h.name .. ' — ' .. h.desc(n) } end
    end
    return rows
  end
  if k == 'l' and run then
    local L = R.levelOf(run.xp)
    return {
      { t = 'head', icon = 'slot', title = '지휘 레벨 ' .. L.lv, tc = TXT, tag = '경험치 ' .. run.xp, tagc = DIM },
      { t = 'p', s = ('라운드마다 경험치 +%d. %d골드로 경험치 %d를 더 사면 배치 칸이 늘고 비싼 유닛이 잘 나옵니다. 아래는 레벨별 상점 확률(%%)입니다.'):format(R.XP_PER_ROUND, R.BUY_XP, R.BUY_XP) },
      { t = 'odds', lv = L.lv },
    }
  end
  if k == 'i' then
    local it = I.ITEM[v]
    local tier = it.tier or (it.from and 'combo')
    local rows = { { t = 'head', icon = v, title = it.name, tc = TXT, tag = M.TIER_NAME[tier or ''], tagc = GOLD }, { t = 'p', s = it.desc } }
    if it.tier == 'relic' then rows[#rows + 1] = { t = 'p', s = '다른 아이템과 합쳐지지 않는 고유 아이템', c = DIM }
    elseif it.tier == 'radiant' then rows[#rows + 1] = { t = 'p', s = I.ITEM[it.base].name .. '의 강화판 · 합쳐지지 않음', c = DIM }
    elseif it.from then rows[#rows + 1] = { t = 'from', ids = it.from }
    else rows[#rows + 1] = { t = 'recipes', id = v } end
    if key[3] == 'unseen' then rows[#rows + 1] = { t = 'p', s = '아직 얻지 못함', c = DIM } end
    return rows
  end
  if k == 'pw' then -- 전투력·예상 승률 (core/power.lua)
    return { { t = 'head', title = '전투력 · 예상 승률', tc = GOLD },
      { t = 'p', s = '전투력: 유닛마다 √(초당 피해 × 버틸 체력)을 더한 값. 시너지·증강체·아이템·군령이 붙은 시작 상태로 잰다. 왼쪽이 아군, 오른쪽이 적.', c = TXT },
      { t = 'p', s = '우세·접전·열세: 지금 판으로 같은 적과 12번 모의전을 해서 이긴 비율로 가른다. 스킬·시너지가 터지는 것까지 들어가 전투력 숫자보다 정확하다.', c = TXT },
      { t = 'p', s = '70% 이상 우세 · 40% 미만 열세 · 그 사이 접전', c = DIM } }
  end
  if k == 'z' and run then
    return { { t = 'head', title = run.daily and '일일 도전 ' .. run.daily or '원정', tc = TXT },
      { t = 'p', s = '시드 ' .. (run.seed and R.seedCode(run.seed) or '없음'), c = GOLD } }
  end
  return nil
end

-- ── 그리기
local function headH(r) return (r.spr or r.portrait) and 48 or r.icon and 32 or 16 end
local function traitsH(ids, w)
  local x, h = 0, 16
  for _, id in ipairs(ids) do
    local cw = 20 + G.tw(T.TRAITS[id].name) + 6
    if x + cw > w and x > 0 then x, h = 0, h + 18 end
    x = x + cw
  end
  return h
end
local function recipeList(id)
  local out = {}
  for _, c in ipairs(I.COMBOS) do
    if c.from[1] == id or c.from[2] == id then out[#out + 1] = { with = c.from[1] == id and c.from[2] or c.from[1], id = c.id } end
  end
  return out
end
local function rowH(r, w)
  if r.t == 'art' then return 96 end
  if r.t == 'head' then return headH(r) end
  if r.t == 'traits' then return #r.ids > 0 and traitsH(r.ids, w) or 0 end
  if r.t == 'odds' then return 14 * (R.MAX_LV + 1) end
  if r.t == 'recipes' then return 14 + 22 * #recipeList(r.id) end
  if r.t == 'from' then return 14 + 22 * 2 end
  return G.paraH(r.s, w - (r.icon and 18 or 0), 12, { bold = r.bold, lead = 14 })
end
function M.size(rows)
  local h = PAD * 2 - 4
  for _, r in ipairs(rows) do h = h + rowH(r, M.W - PAD * 2) + 4 end
  return M.W, h
end

local portraits = {}
-- '이름 · 호칭' (확장: 사령관 레벨의 호칭, 없으면 직책)
-- 덱 원정의 고정 출신 줄 (없으면 nil)
function M.originRow(c)
  if not c.origins then return nil end
  local n = {}
  for _, o in ipairs(c.origins) do n[#n + 1] = T.TRAITS[o].name end
  return { t = 'p', s = '고정 출신 ' .. table.concat(n, '·') .. ' + 판마다 무작위 둘', c = GOLD }
end

function M.cmdLabel(id, meta)
  local C = require 'core.data.commanders'
  if meta and meta.cmds then
    local RK = require 'core.data.ranks'
    local t = RK.TITLES[id] and RK.title(id, RK.levelOf((meta.cmds[id] or {}).xp or 0))
    local c = C.CMD[id]
    if t then return (c.person or require('core.data.scenes').WHO[id] or c.name) .. ' · ' .. t end
  end
  return C.label(id)
end
-- 사령관 호칭 단계 그림 id: cmd_<id>_t<단계> 그림이 있으면 그것, 없으면 기본 초상 (docs/PROGRESSION.md 2절). 단계를 안 주면 지금 진행 데이터의 단계
function M.cmdArt(cmd, tier)
  if not tier then
    local m = require('ui.profile').get()
    tier = m and m.cmds and require('core.data.ranks').tier(require('core.meta').cmdLevel(m, cmd)) or 1
  end
  local id = ('cmd_%s_t%d'):format(cmd, tier or 1)
  if love.filesystem.getInfo('assets/portraits/' .. id .. '.png') then return id end
  return 'cmd_' .. cmd
end
function M.portrait(id)
  if portraits[id] == nil then
    local p = 'assets/portraits/' .. id .. '.png'
    portraits[id] = love.filesystem.getInfo(p) and lg.newImage(p) or false
  end
  return portraits[id] or nil
end

function M.draw(rows, x, y)
  local w, h = M.size(rows)
  K.tooltip(x, y, w, h)
  local cx, cy, cw = x + PAD, y + PAD - 2, w - PAD * 2
  for _, r in ipairs(rows) do
    local rh = rowH(r, cw)
    if r.t == 'art' then
      local im = Spr.card(r.id, true)
      lg.setColor(1, 1, 1)
      if im then lg.draw(im, cx, cy) end
    elseif r.t == 'head' then
      local tx = cx
      lg.setColor(1, 1, 1)
      if r.spr then
        local c = Spr.cell(r.spr)
        lg.setScissor(cx, cy - 2, 48, 50) -- 72px 그림을 줄이지 않고 머리·상반신만
        Spr.draw(r.spr, 0, cx + 24, cy - 2 + (c > 48 and c - (c - 60) / 2 or 48), c, Spr.flipFor(r.spr, r.side or 0))
        lg.setScissor()
        tx = cx + 52
      elseif r.portrait then
        local im = M.portrait(r.portrait)
        if im then lg.draw(im, cx, cy, 0, 48 / im:getWidth()) end
        tx = cx + 52
      elseif r.icon then
        Spr.icon(r.icon, cx + 16, cy + 16, 32)
        tx = cx + 38
      end
      local ty = cy + (rh >= 32 and rh / 2 - (r.tag and 8 or 0) or 8)
      G.txt(G.fit(r.title, cx + cw - tx), tx, ty, 12, r.tc or TXT, 1, { align = 'left' })
      if r.tag then G.txt(r.tag, tx, ty + 15, 12, r.tagc or DIM, 1, { align = 'left', bold = false }) end
    elseif r.t == 'traits' then
      local xx, yy = cx, cy
      for _, id in ipairs(r.ids) do
        local d = T.TRAITS[id]
        local tw = 20 + G.tw(d.name) + 6
        if xx + tw > cx + cw and xx > cx then xx, yy = cx, yy + 18 end
        lg.setColor(1, 1, 1); Spr.icon(id, xx + 8, yy + 8, 16)
        G.txt(d.name, xx + 18, yy + 8, 12, d.color, 1, { align = 'left' })
        xx = xx + tw
      end
    elseif r.t == 'odds' then
      -- 레벨 · 배치 칸 · 골드별 확률 (확장이면 1~5골드)
      local nc = #R.ODDS[1]
      -- 열은 오른쪽 끝(x0 + j·step)에 맞춘다. '%'를 붙이면 다섯 열이 폭 188에 들어가지 않아 숫자끼리 붙는다
      local x0, step = 56, nc > 3 and 26 or 40
      G.txt('배치', cx + 28, cy, 12, DIM, 1, { align = 'left', valign = 'top', bold = false })
      for j = 1, nc do G.txt(j .. (nc > 3 and '골' or '골드'), cx + x0 + j * step, cy, 12, DIM, 1, { align = 'right', valign = 'top', bold = false }) end
      for l = 1, R.MAX_LV do
        local c = l == r.lv and GOOD or DIM
        local yy = cy + 14 * l
        G.txt('Lv' .. l, cx, yy, 12, c, 1, { align = 'left', valign = 'top', bold = l == r.lv })
        G.txt((l + 2) .. '칸', cx + 28, yy, 12, c, 1, { align = 'left', valign = 'top', bold = l == r.lv })
        for j = 1, nc do G.txt(tostring(R.ODDS[l][j]), cx + x0 + j * step, yy, 12, c, 1, { align = 'right', valign = 'top', bold = l == r.lv }) end
      end
    elseif r.t == 'recipes' then -- 기본 아이템: 무엇과 합치면 무엇이 되는지 (TFT처럼 아이콘)
      G.txt('조합', cx, cy, 12, DIM, 1, { align = 'left', valign = 'top', bold = false })
      for i, e in ipairs(recipeList(r.id)) do
        local yy = cy + 14 + (i - 1) * 22
        G.txt('+', cx + 4, yy + 10, 12, DIM, 1, { bold = false })
        lg.setColor(1, 1, 1); Spr.icon(e.with, cx + 22, yy + 10, 20)
        G.txt('→', cx + 40, yy + 10, 12, DIM, 1, { bold = false })
        lg.setColor(1, 1, 1); Spr.icon(e.id, cx + 58, yy + 10, 20)
        G.txt(G.fit(I.ITEM[e.id].name, cw - 72), cx + 72, yy + 10, 12, TXT, 1, { align = 'left', bold = false })
      end
    elseif r.t == 'from' then -- 조합 아이템: 재료 둘
      G.txt('재료', cx, cy, 12, DIM, 1, { align = 'left', valign = 'top', bold = false })
      for i, id in ipairs(r.ids) do
        local yy = cy + 14 + (i - 1) * 22
        if i == 2 then G.txt('+', cx + 4, yy + 10, 12, DIM, 1, { bold = false }) end
        lg.setColor(1, 1, 1); Spr.icon(id, cx + 22, yy + 10, 20)
        G.txt(I.ITEM[id].name, cx + 36, yy + 10, 12, TXT, 1, { align = 'left', bold = false })
      end
    else
      local ox = 0
      if r.icon then lg.setColor(1, 1, 1); Spr.icon(r.icon, cx + 8, cy + 7, 16); ox = 18 end
      G.para(r.s, cx + ox, cy, cw - ox, 12, r.c or TXT, 1, { bold = r.bold, lead = 14 })
    end
    cy = cy + rh + 4
  end
end

-- 영역 (ax, ay, aw, ah) 위에 (자리가 없으면 아래에) 화면 안으로
function M.place(rows, ax, ay, aw, ah, VW, VH)
  local w, h = M.size(rows)
  local x = max(2, min(VW - w - 2, ax + aw / 2 - w / 2))
  local y = ay - h - 4
  if y < 2 then y = ay + ah + 4 end
  y = max(2, min(VH - h - 2, y))
  M.draw(rows, floor(x), floor(y))
end

return M
