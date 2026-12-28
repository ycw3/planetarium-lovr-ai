function lovr.conf(t)
  t.version = '0.19.1'
  t.identity = 'planetarium'
  t.modules.physics = false
  t.modules.audio = false -- until there are night sounds
  t.window.title = 'Planetarium'
  t.window.width = 1280
  t.window.height = 800
  t.window.resizable = true
end
