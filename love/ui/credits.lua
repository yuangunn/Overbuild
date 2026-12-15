-- 크레딧: 엔진·글꼴·그림·소리의 출처와 라이선스 표기 (CC BY 4.0·OFL·MIT·Stability AI Community License가 표기를 요구한다).
-- 전문은 배포 폴더의 license.txt(LÖVE)·OFL.txt·PIXELFX_LICENSE.txt·CREDITS.txt
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local Sound = require 'ui.sound'
local Page = require 'ui.page'

local M = {}
local VERSION = require 'version'

local ROWS = {
  { '엔진', 'LÖVE 11.5 (zlib License) · love2d.org. 함께 들어 있는 LuaJIT·SDL2·OpenAL Soft·FreeType 등의 라이선스 전문은 게임 폴더의 license.txt에 있습니다. OpenAL Soft와 libmpg123은 LGPL 2.1이며 소스는 openal-soft.org, mpg123.de에서 받을 수 있습니다.' },
  { '글꼴', '갈무리(Galmuri) © 2019–2025 Lee Minseo · SIL Open Font License 1.1 (OFL.txt)' },
  { '음악·효과음', 'Stable Audio 3 Medium으로 만들었습니다. Powered by Stability AI. 레트로 효과음은 직접 합성했습니다.' },
  { '그림·동작', '유닛·아이콘·배경·카드 그림은 Z-Image Turbo(Tongyi-MAI, Apache 2.0)로, 공격 동작은 Wan 2.2(Wan-AI, Apache 2.0)로 만든 뒤 도트로 줄이고 다듬었습니다.' },
  { '도트', 'DawnLike by DragonDePlatino · CC BY 4.0 (creativecommons.org/licenses/by/4.0) · 크기를 바꿔 씁니다. 팔레트 DawnBringer. 동방 도트 Ninja Adventure by Pixel-Boy (CC0).', dawn = true },
  { '효과', 'PixelFX © 2026 Patch, Hugo Duprez · MIT License (PIXELFX_LICENSE.txt)' },
}

local platino, quad, clicks -- DawnLike 작가의 요청: Platino 그림을 게임 안에 숨겨 둔다 (도트 줄을 다섯 번 누르면 나온다)

function M.enter(back)
  M.back = back
  clicks = 0
  if platino == nil then
    local p = 'sprites/dawnlike/Reptile0.png'
    platino = love.filesystem.getInfo(p) and lg.newImage(p) or false
    if platino then platino:setFilter('nearest', 'nearest'); quad = lg.newQuad(48, 192, 16, 16, platino:getDimensions()) end
  end
end

function M.act(r)
  if r.act == 'back' then
    Sound.sfx('click')
    Game = M.back or require 'ui.title'
    Game.enter()
  elseif r.act == 'dawn' then clicks = clicks + 1 end
end

function M.update(dt) UI.updateToasts(dt); Sound.update(dt) end

function M.draw()
  UI.begin()
  Page.backdrop()
  Page.header('크레딧', { { 'v' .. VERSION, Page.DIM } })
  local y = 76
  for _, r in ipairs(ROWS) do
    G.txt(r[1], 48, y + 7, 12, Page.GOLD, 1, { align = 'left' })
    local h = G.para(r[2], 160, y, 720, 12, Page.TXT, 1, { bold = false, lead = 14 })
    if r.dawn then
      UI.hit({ x = 160, y = y, w = 720, h = h, act = 'dawn', key = 'dawn' })
      if clicks >= 5 and platino then
        lg.setColor(1, 1, 1)
        lg.draw(platino, quad, 888, y - 4, 0, 2, 2)
      end
    end
    y = y + math.max(h, 14) + 18
  end
  G.txt('오버빌드 v' .. VERSION, Page.VW / 2, Page.VH - 24, 12, Page.DIM, 1, { bold = false })
  UI.drawToasts(Page.VW - 4, 64)
end

Page.input(M)

return M
