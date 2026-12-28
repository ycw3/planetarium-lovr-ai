local major, minor = lovr.getVersion()
assert(major == 0 and minor >= 19, 'This project needs LÖVR 0.19 or newer')

local background = require 'src.sky.background'
local bodies = require 'src.sky.bodies'
local clock = require 'src.clock'
local controls = require 'src.controls'
local ephemeris = require 'src.astro.ephemeris'
local panel = require 'src.panel'
local settings = require 'src.settings'
local stars = require 'src.sky.stars'

local sky -- positions for the current instant

function lovr.load()
  lovr.system.setKeyRepeat(true)
  background.load()
  stars.load()
  bodies.load()
end

function lovr.update(dt)
  controls.update(dt)
  clock.update(dt)
  local place = settings.location()
  local list, matrix = ephemeris.bodies(clock.ut, place.latitude, place.longitude)
  sky = { bodies = list, matrix = matrix, years = clock.ut / 365.25 }
  panel.update(dt)
end

function lovr.draw(pass)
  -- The sky is centred on the viewer, so it never gets closer when they move. It is drawn back
  -- to front without depth, with the ground covering whatever is below the horizon.
  local x, y, z = lovr.headset.getPosition('head')
  pass:setDepthTest()
  pass:setDepthWrite(false)
  pass:push()
  pass:translate(x, y, z)
  pass:rotate(settings.heading, 0, 1, 0)
  background.drawSky(pass)
  stars.draw(pass, sky)
  bodies.draw(pass, sky)
  background.drawGround(pass, y)
  background.drawCompass(pass)
  pass:pop()
  panel.draw(pass)
end

function lovr.keypressed(key, _, isRepeat)
  controls.keypressed(key, isRepeat)
end
