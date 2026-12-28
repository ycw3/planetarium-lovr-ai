-- Floating status panel with the date, place, surroundings and controls.

local clock = require 'src.clock'
local settings = require 'src.settings'
local time = require 'src.astro.time'

local M = {}

local DISTANCE, DROP = 1.3, .75 -- metres in front of and below the eyes
local WIDTH, HEIGHT = 1.15, .5

local desktopHelp = [[
space  pause      , .  speed      n  now
[ ]  hour      ; '  day      - =  star visibility
c  constellations      m  nebulae      t  names
z x  turn sky      l  location
g  see through ground      h  hide panel]]

local questHelp = [[
Right stick:  time, flick up/down for a day, click for speed
Left stick:  turn sky, up/down for star visibility, click for names
A  pause    B  now    X  constellations    Y  see through ground
Left trigger  nebulae    Left grip  location    Right grip  hide panel]]

local figures = { all = 'All constellations', pointed = 'Constellation you point at', off = 'No constellations' }

local days = { 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }
local months = { 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }

local angle, following = nil, false

-- Yaw of the head, 0 facing -z
local function headYaw()
  local x, _, z = lovr.headset.getDirection('head')
  return math.atan2(-x, -z)
end

-- Follow the head, but only once it has turned well away, so the panel can be looked at.
function M.update(dt)
  local target = headYaw()
  angle = angle or target
  local difference = (target - angle + math.pi) % (2 * math.pi) - math.pi
  if math.abs(difference) > math.rad(50) then following = true end
  if math.abs(difference) < math.rad(3) then following = false end
  if following then angle = angle + difference * (1 - math.exp(-5 * dt)) end
end

local function describeTime()
  local place = settings.location()
  local offset = time.offset(clock.ut, place)
  local c = time.toCalendar(clock.ut + offset / 24)
  local date = ('%s %s %d, %s'):format(days[c.weekday], months[c.month], c.day, c.year > 0 and c.year or (1 - c.year) .. ' BC')
  local hour = ('%d:%02d %s'):format((c.hour + 11) % 12 + 1, c.minute, c.hour < 12 and 'AM' or 'PM')
  return date, hour, ('UTC%+d'):format(offset)
end

function M.draw(pass)
  if not settings.panel or not angle then return end
  local x, y, z = lovr.headset.getPosition('head')
  local date, hour, zone = describeTime()

  pass:push()
  pass:translate(x, y, z)
  pass:rotate(angle, 0, 1, 0)
  pass:translate(0, -DROP, -DISTANCE)
  pass:rotate(-math.atan2(DROP, DISTANCE), 1, 0, 0)

  pass:setColor(.004, .005, .009, .97)
  pass:plane(0, 0, 0, WIDTH, HEIGHT)
  local left, top = -WIDTH / 2 + .05, HEIGHT / 2 - .04
  local wrap, right = 0, WIDTH / 2 - .05
  pass:setColor(.9, .9, .95)
  pass:text(hour .. '   ' .. date, left, top, .001, .062, 0, 0, 1, 0, wrap, 'left', 'top')
  pass:setColor(.45, .5, .6)
  pass:text(settings.location().name .. ', ' .. zone, left, top - .085, .001, .036, 0, 0, 1, 0, wrap, 'left', 'top')
  pass:text(clock.describeSpeed(), right, top - .085, .001, .036, 0, 0, 1, 0, wrap, 'right', 'top')
  pass:text(('Stars to magnitude %.1f, %s'):format(settings.limit, settings.surroundings()), left, top - .14, .001, .036, 0, 0, 1, 0, wrap, 'left', 'top')
  pass:text(figures[settings.figures], right, top - .14, .001, .036, 0, 0, 1, 0, wrap, 'right', 'top')
  pass:setColor(.40, .44, .52)
  pass:text(lovr.headset.isActive() and questHelp or desktopHelp, left, top - .215, .001, .03, 0, 0, 1, 0, wrap, 'left', 'top')
  pass:pop()
end

return M
