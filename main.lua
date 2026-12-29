local major, minor = lovr.getVersion()
assert(major == 0 and minor >= 19, 'This project needs LÖVR 0.19 or newer')

local art = require 'src.sky.art'
local background = require 'src.sky.background'
local bodies = require 'src.sky.bodies'
local card = require 'src.sky.card'
local clock = require 'src.clock'
local constellations = require 'src.sky.constellations'
local controls = require 'src.controls'
local deepsky = require 'src.sky.deepsky'
local ephemeris = require 'src.astro.ephemeris'
local labels = require 'src.sky.labels'
local light = require 'src.light'
local panel = require 'src.panel'
local pointer = require 'src.pointer'
local quiz = require 'src.quiz'
local quizview = require 'src.quizview'
local settings = require 'src.settings'
local sounds = require 'src.sounds'
local stars = require 'src.sky.stars'
local trees = require 'src.trees'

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
  art.load()
  card.load()
  trees.load()
  sounds.load()
end

-- Dragging the mouse turns the view in the desktop simulator, except when it presses the panel
local simulate = lovr.simulate
function lovr.simulate(dt)
  if not (controls.isSelecting() and panel.takesPress()) then simulate(dt) end
end

function lovr.update(dt)
  ray = pointer.ray()
  local hand = ray and ray.hand
  local gripped, push = controls.getGrip()
  panel.updateGrip(dt, hand == 'hand/right' and ray or nil, gripped, push)
  controls.update(dt, hand, panel.isGrabbed())
  panel.update(dt, ray, controls.isSelecting(hand))
  clock.update(dt)
  local place = settings.location()
  local list, matrix = ephemeris.bodies(clock.ut, place.latitude, place.longitude)
  sky = { bodies = list, matrix = matrix, years = clock.ut / 365.25 }
  sky.light = settings.daylight and light.compute(list.sun.altitude, settings.limit)
    or { limit = settings.limit, day = 0, dusk = 0 }

  -- What to show on the sky: the user's choice, unless that would give away a quiz answer
  sky.show = quiz.active and quiz.show() or
    { figures = settings.figures, labels = settings.labels, deepsky = settings.deepsky, art = settings.art }
  sky.show.keepFigures = quiz.active or settings.figures ~= 'off'

  local skyRay = not panel.isHovered() and ray or nil
  pointer.update(sky, skyRay)
  quizview.update(sky, skyRay)
  if controls.clicked(dt, hand) and skyRay then quizview.click(sky) end
  if not quiz.active then sky.show.constellation = pointer.constellation end

  art.update(dt, sky.show.art, sky.show.constellation)
  sounds.update(dt, sky)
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
  -- The quiz has its own cards in place of the pointer's
  local described = quiz.active and function() end or pointer.described
  deepsky.draw(pass, sky, described('deepsky'))
  art.draw(pass, sky)
  constellations.draw(pass, sky, sky.show.constellation, described('star'))
  stars.draw(pass, sky)
  bodies.draw(pass, sky, described('body'))
  background.drawGround(pass, sky)
  background.drawCompass(pass, y)
  pass:pop()

  pass:push()
  pass:rotate(settings.heading, 0, 1, 0)
  trees.draw(pass, sky)
  pass:pop()

  pass:push()
  pass:translate(x, y, z)
  pass:rotate(settings.heading, 0, 1, 0)
  if quiz.active then quizview.draw(pass) else pointer.draw(pass) end
  pass:pop()
  panel.draw(pass)
  pointer.drawBeam(pass, ray, panel.getDistance() or .6)
end

function lovr.keypressed(key, _, isRepeat)
  controls.keypressed(key, isRepeat)
end
