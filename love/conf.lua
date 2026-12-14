function love.conf(t)
  t.identity = 'overbuild'
  t.version = '11.5'
  t.window.title = '오버빌드'
  t.window.icon = 'assets/icons/app.png'
  t.window.width, t.window.height = 960, 540
  t.window.resizable = true
  t.window.highdpi = true
  t.window.minwidth, t.window.minheight = 960, 540
  t.modules.joystick = false
  t.modules.physics = false
end
