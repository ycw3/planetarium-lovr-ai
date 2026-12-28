local major, minor = lovr.getVersion()
assert(major == 0 and minor >= 19, 'This project needs LÖVR 0.19 or newer')

local background = require 'src.sky.background'
local bodies = require 'src.sky.bodies'
local clock = require 'src.clock'
local constellations = require 'src.sky.constellations'
local controls = require 'src.controls'
local deepsky = require 'src.sky.deepsky'
local ephemeris = require 'src.astro.ephemeris'
local labels = require 'src.sky.labels'
local panel = require 'src.panel'
local pointer = require 'src.pointer'
local settings = require 'src.settings'
local stars = require 'src.sky.stars'

local sky -- positions for the current instant

function lovr.load()
  lovr.system.setKeyRepeat(true)
  background.load()
  stars.load()
  bodies.load()
  constellations.load() -- after stars, which loads the catalog
  deepsky.load()
  pointer.load()
end

function lovr.update(dt)
  controls.update(dt)
  clock.update(dt)
  local place = settings.location()
  local list, matrix = ephemeris.bodies(clock.ut, place.latitude, place.longitude)
  sky = { bodies = list, matrix = matrix, years = clock.ut / 365.25 }
  pointer.update(sky)
  panel.update(dt)
end

function lovr.draw(pass)
  -- The sky is centred on the viewer, so it never gets closer when they move. It is drawn back
  -- to front without depth, with the ground covering whatever is below the horizon.
  local x, y, z = lovr.headset.getPosition('head')
  labels.update()
  pass:setDepthTest()
  pass:setDepthWrite(false)
  pass:push()
  pass:translate(x, y, z)
  pass:rotate(settings.heading, 0, 1, 0)
  background.drawSky(pass)
  deepsky.draw(pass, sky, pointer.described('deepsky'))
  constellations.draw(pass, sky, pointer.constellation, pointer.described('star'))
  stars.draw(pass, sky)
  bodies.draw(pass, sky, pointer.described('body'))
  background.drawGround(pass, y)
  background.drawCompass(pass)
  pointer.draw(pass)
  pass:pop()
  pointer.drawBeam(pass)
  panel.draw(pass)
end

function lovr.keypressed(key, _, isRepeat)
  controls.keypressed(key, isRepeat)
end
