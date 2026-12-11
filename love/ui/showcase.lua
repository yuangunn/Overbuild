-- UI 부품 시험 화면 (love love --ui [1|2]): 실제 데이터로 그린다. 3단계(준비 화면)의 밑그림.
--  1 = 증강체 고르기 창 (카드 세 장·버튼), 2 = 준비 화면 (시너지·상점·버튼 상태·툴팁·토스트)
local lg = love.graphics
local G = require 'ui.gfx'
local K = require 'ui.kit'
local Spr = require 'ui.sprites'
local U = require 'core.data.units'
local A = require 'core.data.augments'
local T = require 'core.data.traits'
local I = require 'core.data.items'

local M = { screen = 1 }
local RAR_C = { '#cbdbfc', '#dad45e', '#d77bba' }
local CW, CH = K.CARD_W, K.CARD_H

local bg
function M.load(screen)
  M.screen = screen or 1
  if love.filesystem.getInfo('assets/bg/zone0.png') then bg = lg.newImage('assets/bg/zone0.png') end
end

local function backdrop(VW, VH, dim)
  lg.setColor(1, 1, 1)
  if bg then lg.draw(bg, VW / 2 - bg:getWidth() / 2, VH / 2 - bg:getHeight() / 2) end
  G.color('#140c1c', dim); lg.rectangle('fill', 0, 0, VW, VH)
end

local function augCard(id, x, y, hover)
  -- 등급은 틀(실버·골드·프리즘)로 보인다. 잘 맞는 특성은 위 두 모서리, 설명은 7줄(12px)까지
  local a = A.AUG[id]
  K.card(a.rarity, x, y, hover and RAR_C[a.rarity])
  for i, t in ipairs(a.fit or {}) do
    lg.setColor(1, 1, 1)
    Spr.icon(t, i == 1 and x + 22 or x + CW - 22, y + 20, 16)
  end
  lg.setColor(1, 1, 1)
  Spr.icon(id, x + CW / 2, y + 48, 48)
  G.txt(a.name, x + CW / 2, y + 84, 12, RAR_C[a.rarity], 1)
  G.para(a.desc, x + 14, y + 96, CW - 28, 12, '#deeed6', 1, { align = 'center', lead = 12 })
end

local function shopCard(id, x, y, own)
  local t = U.UNIT[id]
  K.shopCard(t.cost, x, y)
  lg.setColor(1, 1, 1)
  Spr.draw(id, 0, x + 36, y + 60, Spr.cell(id), false)
  G.txt(t.name, x + 36, y + 68, 12, '#deeed6', 1)
  for i, tr in ipairs(t.traits) do lg.setColor(1, 1, 1); Spr.icon(tr, x + 36 + (i - 1.5) * 18, y + 82, 16) end
  lg.setColor(1, 1, 1)
  Spr.icon('coin', x + 11, y + 11, 16)
  G.txt(tostring(t.cost), x + 21, y + 11, 12, '#dad45e', 1, { align = 'left' })
  if own then G.txt(own, x + 64, y + 11, 12, '#6daa2c', 1, { align = 'right' }) end
end

local function augScreen(VW, VH)
  backdrop(VW, VH, 0.6)
  K.banner('증강체를 고르세요', VW / 2, 4, 320)
  local ids = { 'vamp', 'chain', 'echo' }
  local x0 = VW / 2 - (3 * CW + 2 * 12) / 2
  for i, id in ipairs(ids) do augCard(id, x0 + (i - 1) * (CW + 12), 52, i == 2) end
  K.button(VW / 2 - 116, 254, 108, '새로고침 1')
  K.button(VW / 2 + 8, 254, 108, '건너뛰기', { state = 'off' })
  K.toast('공명 짝: 과부하 → ？？？', VW / 2, 296, 1)
end

local function prepScreen(VW, VH)
  backdrop(VW, VH, 0.35)
  -- 위: 라운드·골드·생명·레벨
  K.nine('tooltip', 4, 4, VW - 8, 28, 12, 6)
  G.txt('R3 · 고블린 숲 · 고블린 약탈대', 16, 18, 12, '#deeed6', 1, { align = 'left' })
  lg.setColor(1, 1, 1)
  Spr.icon('coin', 420, 18, 16); G.txt('12', 431, 18, 12, '#dad45e', 1, { align = 'left' })
  for i = 1, 3 do lg.setColor(1, 1, 1); Spr.icon(i < 3 and 'heart' or 'heart0', 466 + (i - 1) * 17, 18, 16) end
  lg.setColor(1, 1, 1); Spr.icon('xp', 536, 18, 16); G.txt('Lv4 · 2/6', 547, 18, 12, '#6dc2ca', 1, { align = 'left' })

  -- 왼쪽: 시너지
  K.panel(4, 36, 136, 150)
  G.txt('시너지', 72, 52, 12, '#dad45e', 1)
  local syn = { { 'guard', 4, 2 }, { 'east', 3, 1 }, { 'hunter', 2, 1 }, { 'arcane', 1, 0 }, { 'undead', 1, 0 } }
  for i, s in ipairs(syn) do
    local y = 62 + (i - 1) * 22
    lg.setColor(1, 1, 1, s[3] > 0 and 1 or 0.45)
    Spr.icon(s[1], 26, y + 9, 16)
    G.txt(T.TRAITS[s[1]].name, 38, y + 9, 12, s[3] > 0 and T.TRAITS[s[1]].color or '#5a5a6a', 1, { align = 'left' })
    G.txt(s[2] .. '/' .. T.TRAITS[s[1]].tiers[math.min(2, s[3] + 1)], 124, y + 9, 12, '#deeed6', s[3] > 0 and 1 or 0.5, { align = 'right' })
  end

  -- 오른쪽: 툴팁
  local it = I.ITEM.flameblade
  K.tooltip(VW - 208, 36, 204, 126)
  K.slot(VW - 198, 46)
  lg.setColor(1, 1, 1)
  Spr.icon('flameblade', VW - 180, 64, 32)
  G.txt(it.name, VW - 154, 56, 12, '#dad45e', 1, { align = 'left' })
  G.txt('조합 아이템', VW - 154, 72, 12, '#8595a1', 1, { align = 'left', bold = false })
  G.para(it.desc, VW - 198, 88, 184, 12, '#deeed6', 1, { lead = 13 })
  K.toast('★ 방패병 ★2 승급!', VW - 106, 168, 1)
  K.toast('조합! 불꽃 대검', VW - 106, 200, 0.6)

  -- 아래: 상점
  K.panel(4, 244, VW - 8, 112, true)
  local shop = { 'shieldbearer', 'ranger', 'monk', 'stormcaller', 'general' }
  for i, id in ipairs(shop) do shopCard(id, 14 + (i - 1) * 76, 254, i == 1 and '★2!' or i == 3 and '1/3' or nil) end
  K.button(400, 256, 112, '새로고침 1')
  K.button(400, 290, 112, '경험치 4', { state = 'hover' })
  K.button(518, 256, 112, '전투 시작', { red = true })
  K.button(518, 290, 112, '판매', { state = 'down' })
  K.button(400, 324, 230, '사령관: 징병 (1골드)', { state = 'off' })
end

function M.draw(VW, VH)
  if M.screen == 2 then prepScreen(VW, VH) else augScreen(VW, VH) end
end

return M
