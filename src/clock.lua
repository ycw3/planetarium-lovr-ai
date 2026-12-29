-- The simulated date and time. Functions that work in civil time take a `zone`: a location with
-- offset and dst (see time.lua).

local time = require 'src.astro.time'

local M = {
  ut = time.now(),
  live = true, -- following the system clock
  paused = false
}

-- Simulated seconds per real second. 'days' and '-days' instead jump by whole turns of the Earth,
-- which leaves the stars where they are and shows the Sun, Moon and planets moving among them.
local speeds = { '-days', -3600, -600, -60, -1, 1, 60, 600, 3600, 'days' }
local NORMAL = 6
local speed = NORMAL
local SIDEREAL_DAY = .99726957
local JUMPS_PER_SECOND = 10
local jump = 0 -- progress towards the next jump

-- The ephemeris is only good for a few thousand years around the present.
local MIN, MAX = time.fromCalendar(-1000, 1, 1), time.fromCalendar(4000, 1, 1)

local function set(ut)
  M.ut = math.max(MIN, math.min(MAX, ut))
  M.live = false
end

function M.update(dt)
  if M.live then
    M.ut = time.now()
  elseif not M.paused then
    local rate = speeds[speed]
    if type(rate) == 'number' then
      set(M.ut + dt * rate / 86400)
    else
      jump = jump + dt * JUMPS_PER_SECOND
      local whole = math.floor(jump)
      jump = jump - whole
      set(M.ut + whole * SIDEREAL_DAY * (rate == 'days' and 1 or -1))
    end
  end
end

function M.now()
  M.live, M.paused, speed = true, false, NORMAL
end

function M.shift(days)
  set(M.ut + days)
end

-- Civil date and time, as from time.toCalendar, and hours ahead of UTC
function M.civil(zone)
  local offset = time.offset(M.ut, zone)
  return time.toCalendar(M.ut + offset / 24), offset
end

local function setCivil(zone, year, month, day, hour, minute, second)
  local wall = time.fromCalendar(year, month, day, hour, minute, second)
  set(wall - time.offset(wall - zone.offset / 24, zone) / 24)
end

-- Change the 'year', 'month', 'day', 'hour' or 'minute' by an amount. The clock keeps showing the
-- same time of day when the date changes, even across a daylight saving change.
function M.adjust(field, amount, zone)
  if field == 'hour' then return M.shift(amount / 24) end
  if field == 'minute' then return M.shift(amount / 1440) end
  local c = M.civil(zone)
  if field == 'day' then
    c.day = c.day + amount
  else
    local months = c.year * 12 + c.month - 1 + amount * (field == 'year' and 12 or 1)
    c.year, c.month = math.floor(months / 12), months % 12 + 1
    c.day = math.min(c.day, time.daysInMonth(c.year, c.month)) -- a month after January 31 is February 28
  end
  setCivil(zone, c.year, c.month, c.day, c.hour, c.minute, c.second)
end

-- 9 PM today
function M.tonight(zone)
  M.now()
  M.ut = time.now()
  local c = M.civil(zone)
  setCivil(zone, c.year, c.month, c.day, 21)
end

function M.togglePause()
  M.paused = not M.paused
  M.live = false
end

function M.changeSpeed(direction)
  speed = math.max(1, math.min(#speeds, speed + direction))
  M.paused, M.live = false, false
end

-- Step through the forward speeds, for controllers with only one button to spare
function M.cycleSpeed()
  M.changeSpeed(speed < NORMAL and NORMAL - speed or speed == #speeds and NORMAL - #speeds or 1)
end

function M.describeSpeed()
  if M.live then return 'live' end
  if M.paused then return 'paused' end
  local s = speeds[speed]
  if s == 'days' then return JUMPS_PER_SECOND .. ' days per second' end
  if s == '-days' then return '-' .. JUMPS_PER_SECOND .. ' days per second' end
  local sign = s < 0 and '-' or ''
  s = math.abs(s)
  if s == 1 then return sign == '' and 'normal speed' or 'reverse' end
  return sign .. (s < 3600 and s / 60 .. ' min' or s / 3600 .. ' hr') .. ' per second'
end

return M
