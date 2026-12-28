-- Night sounds: wind, crickets, now and then an owl, and a hum in the city.

local settings = require 'src.settings'

local M = {}

local wind, city, owl
local crickets = {}
local untilOwl = 25 -- seconds
local level = 0     -- fades in at the start and when the volume changes

local places = { { -6, .2, -9 }, { 11, .2, -3 }, { 2, .2, 13 }, { -13, .2, 6 } }

local function loop(name, spatial)
  local source = lovr.audio.newSource('data/sounds/' .. name .. '.ogg', { decode = true, spatial = spatial })
  if spatial then source:setSpatialization(1) end -- off by default
  source:setLooping(true)
  source:setVolume(0)
  source:play()
  return source
end

function M.load()
  if not lovr.audio then return end
  wind = loop('wind', false)
  city = loop('city', false)
  for i, place in ipairs(places) do
    crickets[i] = loop('cricket' .. (i - 1) % 3 + 1, true)
    crickets[i]:setPosition(unpack(place))
    crickets[i]:setPitch(({ 1, 1, 1, .94 })[i])
    crickets[i]:seek(i * 1.7) -- so that they do not chirp together
  end
  owl = lovr.audio.newSource('data/sounds/owl.ogg', { decode = true, spatial = true })
  owl:setSpatialization(1)
end

function M.update(dt, sky)
  if not wind then return end
  lovr.audio.setPose(lovr.headset.getPose('head'))
  level = level + (settings.volume - level) * (1 - math.exp(-3 * dt))
  local night, glow = 1 - math.min(1, sky.light.day * 4), settings.glow()

  wind:setVolume(level * .45)
  city:setVolume(level * glow * .45)
  for i, cricket in ipairs(crickets) do
    cricket:setVolume(level * night * (1 - .8 * glow) * ({ .30, .22, .16, .12 })[i])
  end

  untilOwl = untilOwl - dt
  if untilOwl < 0 then
    untilOwl = 50 + 80 * lovr.math.random()
    local a = lovr.math.random() * 2 * math.pi
    owl:setPosition(math.cos(a) * 30, 7, math.sin(a) * 30)
    owl:setVolume(settings.volume * night * (1 - glow) * .35)
    owl:play()
  end
end

return M
