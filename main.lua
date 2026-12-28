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
local light = require 'src.light'
local panel = require 'src.panel'
local pointer = require 'src.pointer'
local settings = require 'src.settings'
local stars = require 'src.sky.stars'

local sky -- positions for the current instant
local ray -- where the viewer points

function lovr.load()
  settings.load()
  lovr.system.setKeyRepeat(true)
  background.load()
  stars.load()
  bodies.load()
  constellations.load() -- after stars, which loads the catalog
  deepsky.load()
  pointer.load()
end

-- Dragging the mouse turns the view in the desktop simulator, except when it presses the panel
local simulate = lovr.simulate
function lovr.simulate(dt)
  if not (controls.isSelecting() and panel.takesPress()) then simulate(dt) end
end

function lovr.update(dt)
  ray = pointer.ray()
  local hand = ray and ray.hand
  controls.update(dt, hand)
  panel.update(dt, ray, controls.isSelecting(hand))
  clock.update(dt)
  local place = settings.location()
  local list, matrix = ephemeris.bodies(clock.ut, place.latitude, place.longitude)
  sky = { bodies = list, matrix = matrix, years = clock.ut / 365.25 }
  sky.light = settings.daylight and light.compute(list.sun.altitude, settings.limit)
    or { limit = settings.limit, day = 0, dusk = 0 }
  pointer.update(sky, not panel.isHovered() and ray or nil)
  settings.autosave(dt)
end

function lovr.quit()
  settings.save()
end

function lovr.draw(pass)
  -- The sky is centred on the viewer, so it never gets closer when they move. It is drawn back
  -- to front without depth, with the ground covering whatever is below the horizon.
  local x, y, z = lovr.headset.getPosition('head')
  labels.update(sky)
  pass:setDepthTest()
  pass:setDepthWrite(false)
  pass:push()
  pass:translate(x, y, z)
  pass:rotate(settings.heading, 0, 1, 0)
  background.drawSky(pass, sky)
  deepsky.draw(pass, sky, pointer.described('deepsky'))
  constellations.draw(pass, sky, pointer.constellation, pointer.described('star'))
  stars.draw(pass, sky)
  bodies.draw(pass, sky, pointer.described('body'))
  background.drawGround(pass, sky, y)
  background.drawCompass(pass)
  pointer.draw(pass)
  pass:pop()
  panel.draw(pass)
  pointer.drawBeam(pass, ray, panel.getDistance() or .6)
end

function lovr.keypressed(key, _, isRepeat)
  controls.keypressed(key, isRepeat)
end
