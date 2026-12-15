function love.conf(t)
  t.identity = 'overbuild'
  t.version = '11.5'
  t.window.title = '오버빌드'
  t.window.icon = 'assets/icons/app.png'
  t.window.width, t.window.height = 960, 540
  local mobile = love._os == 'Android' or love._os == 'iOS'
  t.window.resizable = not mobile -- 휴대폰에서 창 크기를 바꿀 수 있으면 SDL이 세로로도 돌린다
  t.window.fullscreen = mobile
  t.window.highdpi = true
  t.window.minwidth, t.window.minheight = 960, 540
  t.modules.joystick = false
  t.modules.physics = false
end
