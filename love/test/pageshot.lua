-- 첫 화면에서 들어가는 화면 찍기 (love love --pageshot): 시험용 진행 데이터. 타이틀 → 위험도 계약 → 도감 네 탭을 pageshot_*.png로
local Meta = require 'core.meta'
local Profile = require 'ui.profile'
local A = require 'core.data.augments'
local I = require 'core.data.items'

local M = {}
M.__index = M

function M.new()
  local m = Meta.default()
  m.shards, m.tokens, m.best, m.runs, m.wins = 300, 50, 15, 12, 4
  m.heat = { tough = 2, lives = 1 }
  m.found = { A.RESONANCES[1].id, A.RESONANCES[3].id, A.RESONANCES[6].id }
  m.seen = { I.RELICS[1].id, I.RELICS[2].id, I.RADIANTS[1].id, I.RADIANTS[5].id }
  m.daily = { date = os.date('%Y-%m-%d'), round = 11, win = false, lives = 0, tries = 1 }
  Profile.use(m, true)
  local self = setmetatable({ f = 0, files = {} }, M)
  self.cur = require 'ui.title'
  self.cur.enter()
  return self
end

local function go(s, name) s.cur = require('ui.' .. name); s.cur.enter() end
local STEPS = {
  [30] = function(s) s:shot('title') end,
  [32] = function(s) go(s, 'pact'); s.cur.act({ act = 'field' }); s.cur.textinput('3f7k-q2m') end,
  [60] = function(s) s:shot('pact') end,
  [62] = function(s) go(s, 'codex') end,
  [90] = function(s) s:shot('codex_res') end,
  [92] = function(s) s.cur.act({ act = 'tab', arg = 'evo' }) end,
  [120] = function(s) s:shot('codex_evo') end,
  [122] = function(s) s.cur.act({ act = 'tab', arg = 'recipe' }) end,
  [124] = function(s) -- 조합표 칸 하나에 올린다 (줄 밝히기 + 오른쪽 결과 칸)
    for _, r in ipairs(require('ui.ui').regions) do if r.key == 'rx:2:5' then s.cur.mousemoved(r.x + r.w / 2, r.y + r.h / 2) end end
  end,
  [150] = function(s) s:shot('codex_recipe') end,
  [151] = function(s) s.cur.mousemoved(4, 530) end,
  [152] = function(s) s.cur.act({ act = 'tab', arg = 'items' }) end,
  [180] = function(s) s:shot('codex_items') end,
  [181] = function(s) -- 인연 탭: 셋을 찾은 것처럼 (저장하지 않는 진행 데이터)
    require('ui.profile').get().bonds = { 'b_master', 'b_frost', 'b_gods' }
    s.cur.act({ act = 'tab', arg = 'bond' })
  end,
  [196] = function(s) s:shot('codex_bond') end,
  [197] = function(s) s.cur.act({ act = 'tab', arg = 'units' }); s.cur.act({ act = 'unit', arg = 'dwarfguard' }); s:shot('codex_units') end,
  [198] = function(s)
    s.cur = require 'ui.prep'; s.cur.startSandbox() -- 진행 데이터는 Profile.use(…, true)라 저장되지 않는다
    local P = s.cur
    P.act({ act = 'sWave' })
    for i, id in ipairs({ 'swordsaint', 'drunkard', 'poisoner', 'spearman', 'strategist' }) do
      P.act({ act = 'sBrush', arg = { 'unit', id } }); P.act({ act = 'cell', arg = ({ 8, 9, 4, 10, 1 })[i] })
    end
    P.act({ act = 'sBrush', arg = { 'item', 'sword' } }); P.act({ act = 'cell', arg = 8 })
    P.act({ act = 'sAug', arg = 'giant' }); P.act({ act = 'sAug', arg = 'gate_wulin' })
    P.act({ act = 'sBrush', arg = { 'unit', 'cavalry' } })
  end,
  [215] = function(s) s:shot('sandbox') end,
  [217] = function(s) s.cur.act({ act = 'sTab', arg = 'foe' }); s.cur.act({ act = 'sBrush', arg = { 'unit', 'orc' } }) end,
  [240] = function(s) s:shot('sandbox_foe') end,
  [242] = function(s) s.cur.act({ act = 'fight' }) end,
  [420] = function(s) s:shot('sandbox_fight') end,
  [442] = function(s)
    go(s, 'heroes'); local H = s.cur
    H.act({ act = 'hNew' }); H.act({ act = 'field' }); H.keypressed('backspace'); H.keypressed('backspace'); H.keypressed('backspace'); H.keypressed('backspace')
    H.textinput('철혈 검객'); H.act({ act = 'hTrait', arg = 'wulin' }); H.act({ act = 'hSkill', arg = 3 }); H.act({ act = 'hPassive', arg = 2 })
    H.act({ act = 'hSheet', arg = 'Undead' }); H.act({ act = 'hSpr', arg = { 2, 1 } })
    -- 공유 코드 왕복 (클립보드는 실제 클립보드를 덮으니 쓰지 않고 함수로)
    local Hero = require 'core.heroes'
    local h = require('ui.profile').get().heroes[#require('ui.profile').get().heroes]
    local code = Hero.shareCode(h, function(x) return love.data.encode('string', 'base64', x) end)
    local n = assert(Hero.fromCode(code, function(x) return love.data.decode('string', 'base64', x) end), '코드를 읽지 못함')
    for k, v in pairs(h) do if k ~= 'id' and k ~= 'spr' and k ~= 'traits' then assert(n[k] == v, '코드 왕복 다름: ' .. k) end end
    assert(table.concat(n.spr, ',') == table.concat(h.spr, ',') and table.concat(n.traits, ',') == table.concat(h.traits, ','), '코드 왕복 다름: 외형·특성')
    assert(n.id ~= h.id and not Hero.fromCode('OBH1.@@@', function(x) return love.data.decode('string', 'base64', x) end), '새 id·잘못된 코드')
    print('영웅 코드', #code .. '자', code)
  end,
  [470] = function(s) s:shot('heroes') end,
  [472] = function(s) s.cur.act({ act = 'hUse' }); s.cur = require 'ui.prep'; s.cur.act({ act = 'cell', arg = 5 }); s.cur.act({ act = 'sTab', arg = 'hero' }) end,
  [500] = function(s) s:shot('sandbox_hero') end,
  [522] = function(s) -- 일일 도전은 6장을 끝내야 열린다. 이어하던 원정이 있으면 두 번 눌러야 시작
    local m = Profile.get()
    local ch = m.chapter
    m.chapter = math.max(ch, require('core.story').featAt('daily'))
    go(s, 'title'); s.cur.act({ act = 'daily' }); s.cur.act({ act = 'daily' })
    m.chapter = ch
    assert(Game == require 'ui.prep' and Game.cur().daily, '일일 도전이 시작되지 않음')
    s.cur = Game
  end,
  [550] = function(s) s:shot('daily') end,
  [552] = function(s) s.cur = require 'ui.credits'; s.cur.enter(); for _ = 1, 5 do s.cur.act({ act = 'dawn' }) end end, -- 숨은 Platino까지
  [570] = function(s) s:shot('credits') end,
  [572] = function(s) require('ui.profile').get().chapter = 0; go(s, 'muster') end, -- 출정 준비: 서장 (주인공만, 덱 편집·테마 잠김)
  [585] = function(s) s:shot('muster0') end,
  [587] = function(s) -- 모두 열림 · 사령관 레벨과 유물이 있는 진행 데이터 (확장)
    local m = require('ui.profile').get()
    m.chapter = 9
    if m.cmds then
      m.cmds.smith = { xp = 260, picks = { 1, 2, 0, 0 }, relics = { 'r_purse', 'r_abacus' } }
      m.cmds.lord = { xp = 900, picks = { 1, 1, 2, 1 }, relics = {} }
      m.relics = { r_purse = { star = 3, shards = 1 }, r_flag = { star = 2, shards = 0 }, r_abacus = { star = 2, shards = 0 }, r_drum = { star = 1, shards = 0 }, r_eye = { star = 1, shards = 0 } }
    end
    go(s, 'muster'); s.cur.act({ act = 'cmd', arg = 'smith' })
  end,
  [600] = function(s) s:shot('muster') end,
  [601] = function(s) if require('core.extra').on then s.cur.act({ act = 'growth' }); s.cur = require 'ui.growth' end end,
  [612] = function(s) if require('core.extra').on then s:shot('growth') end end,
  [613] = function(s) if require('core.extra').on then s.cur.act({ act = 'cmd', arg = 'lord' }) end end,
  [620] = function(s) if require('core.extra').on then s:shot('growth_lord') end end,
  [622] = function(s) if require('core.extra').on then s.cur.act({ act = 'back' }); s.cur = require 'ui.muster' end end,
  [624] = function(s) s.cur.act({ act = 'edit' }); s.cur = require 'ui.deckedit'; s.cur.act({ act = 'tab', arg = 2 }); s.cur.act({ act = 'card', arg = s.cur and require('core.deck').owned(require('ui.profile').get())[14].id }) end,
  [634] = function(s) s:shot('deckedit') end,
  [636] = function(s) s.cur.act({ act = 'done' }); s.cur = require 'ui.muster'; s.cur.act({ act = 'go' }); s.cur = require 'ui.prep' end,
  [640] = function(s) s:shot('muster_go') end,
  [642] = function(s) local Sc = require 'ui.scene'; Sc.play('ch1'); s.cur = Sc; for _ = 1, 5 do Sc.act({ act = 'next' }) end end, -- 이야기 장면 (1장: 브론가)
  [700] = function(s) s:shot('scene_ch1') end,
  [702] = function(s) local Sc = require 'ui.scene'; Sc.play('prologue'); s.cur = Sc; for _ = 1, 6 do Sc.act({ act = 'next' }) end end, -- 서장: 바르도의 말
  [760] = function(s) s:shot('scene_prologue') end,
  [762] = function(s) -- 실제 흐름: 서장에서 '원정 시작' → 서장 장면 → 건너뛰면 출정 준비
    local m = require('ui.profile').get()
    m.chapter, m.storySeen = 0, {}
    require('ui.prep').start()
    assert(Game == require 'ui.scene', '서장 장면이 나오지 않음')
    Game.act({ act = 'skipScene' })
    assert(Game == require 'ui.muster', '장면 뒤에 출정 준비로 가지 않음')
    assert(#m.storySeen == 1 and m.storySeen[1] == 'prologue', '본 장면이 기록되지 않음')
    require('ui.prep').start()
    assert(Game == require 'ui.muster', '두 번째에는 장면 없이 출정 준비')
    print('이야기 흐름: 서장 장면 → 출정 준비, 두 번째는 바로 출정 준비')
  end,
  [772] = function(s) local Sc = require 'ui.scene'; Sc.play('ch4'); s.cur = Sc; for _ = 1, 3 do Sc.act({ act = 'next' }) end end, -- 4장: 하스크 (정면 초상, 뒤집지 않음)
  [830] = function(s) s:shot('scene_ch4') end,
  [832] = function(s) -- 전당: 봇 원정 셋을 남기고 하나는 올리고, 친구 코드 하나
    local Hall, R, Bot, Deck = require 'core.hall', require 'core.run', require 'test.bot', require 'core.deck'
    local m = Profile.get()
    m.chapter = 8
    for seed = 1, 3 do Hall.settle(m, Bot.play(R.newRun(m, seed, { cmd = ({ 'rian', 'smith', 'lord' })[seed], deck = Deck.default(m) }), true), '2026-12-1' .. seed) end
    Hall.keep(m, m.hall[2].id)
    local b64 = function(x) return love.data.encode('string', 'base64', x) end
    local f = assert(Hall.fromCode(Hall.code(m.hall[3], b64), function(x) return love.data.decode('string', 'base64', x) end, 'f1'))
    f.keep, f.name = true, '친구의 빌드'
    table.insert(m.hall, 1, f)
    go(s, 'hall'); s.cur.act({ act = 'pick', arg = m.hall[2].id })
  end,
  [850] = function(s) s:shot('hall') end,
  [852] = function(s) s.cur.act({ act = 'tab', arg = 'recent' }); s.cur.act({ act = 'pick', arg = Profile.get().hall[3].id }); s.cur.act({ act = 'del', arg = nil }) end,
  [870] = function(s) s:shot('hall_recent') end,
  [871] = function(s) Profile.get().hallPts = 20; s.cur.act({ act = 'tab', arg = 'backs' }); s:shot('hall_backs') end, -- 카드 뒷면: 셋째 칭호까지 열림
  [872] = function(s) -- 심연에 물든 기록: 10라운드 정예 자리에 기록 편성
    local Hall, R, Deck, EN = require 'core.hall', require 'core.run', require 'core.deck', require 'core.data.enemies'
    local m = Profile.get()
    local rec = m.hall[2]
    local r = R.newRun(m, 7, { cmd = 'rian', deck = Deck.default(m), echoes = { rec } })
    r.round = 10
    r.wave = Hall.echoWave(rec, EN.makeWave(10, r.wrng, r.elites), R.tplOf)
    for _, u in ipairs({ 'shieldbearer', 'archer', 'spearman' }) do R.addUnit(r, u, 2) end
    for i, u in ipairs(r.units) do R.move(r, u.id, ({ 9, 5, 10 })[i]) end
    s.cur = require 'ui.prep'; s.cur.start(nil, r)
    s.echoRun = r
  end,
  [890] = function(s) s:shot('echo_prep') end, -- 승률은 세 단계 말
  [891] = function(s) s.echoRun.perks = s.echoRun.perks or {}; s.echoRun.perks.odds = 1; s:shot('echo_prep_odds') end, -- 군사의 주판: 숫자 승률
  [892] = function(s) s.cur.act({ act = 'fight' }) end,
  [990] = function(s) s:shot('echo_fight') end,
  [992] = function(s) -- 마지막 장: 위험도 4 클리어로 8장을 끝내면 8장 장면 → 결말 → 타이틀
    local m = Profile.get()
    m.chapter = 8 -- 끝낸 장 수 8 = 8장 진행 중
    local R, Deck = require 'core.run', require 'core.deck'
    local r = R.newRun(m, 11, { cmd = 'rian', deck = Deck.default(m) })
    r.over, r.round, r.heat, r.queue = 'win', 15, { tough = 3, income = 1 }, {}
    local P = require 'ui.prep'
    Game = P; P.start(nil, r); P.settleRun()
    assert(m.chapter == require('core.story').LAST, '8장이 끝나지 않음: ' .. m.chapter)
    P.act({ act = 'title' })
    assert(Game == require 'ui.scene', '8장 장면이 나오지 않음')
    s.cur = Game
  end,
  [994] = function(s) s:shot('scene_ch8') end,
  [996] = function(s) Game.act({ act = 'skipScene' }); assert(Game == require 'ui.scene', '결말이 이어지지 않음'); s.cur = Game end,
  [1010] = function(s) s:shot('scene_ending') end,
  [1012] = function(s)
    Game.act({ act = 'skipScene' })
    assert(Game == require 'ui.title', '결말 뒤 타이틀로 가지 않음')
    s.cur = Game
    print('결말 흐름: 8장 클리어 → 8장 장면 → 결말 → 타이틀')
  end,
  [1014] = function(s) -- 사건 결과 컷씬: 사건 그림 배경 + 사건 인물 큰 초상 + 지금 호칭 단계의 사령관 (에드릭 Lv 19)
    local ES, Sc = require 'core.data.evscenes', require 'ui.scene'
    Sc.play(ES.build({ cmd = 'lord', round = 3 }, { id = 'knight', label = '6골드로 치료한다' }, require('core.data.events').EVENT.knight), function() end)
    Sc.act({ act = 'next' })
    s.cur = Sc
  end,
  [1040] = function(s) s:shot('scene_event') end,
  [1050] = function(s)
    love.keyboard.setTextInput(false)
    for _, f in ipairs(s.files) do print(f) end
    love.event.quit(0)
  end,
}

function M:shot(tag) self.pending = tag end
function M:update(dt)
  self.f = self.f + 1
  self.cur.update(1 / 60)
  local st = STEPS[self.f]
  if st then st(self) end
end
function M:draw() self.cur.draw() end
function M:afterDraw()
  if self.pending then
    local file = 'pageshot_' .. self.pending .. '.png'
    love.graphics.captureScreenshot(file)
    self.files[#self.files + 1] = love.filesystem.getSaveDirectory() .. '/' .. file
    self.pending = nil
  end
end

return M
