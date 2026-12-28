-- The simulated date and time.

local time = require 'src.astro.time'

local M = {
  ut = time.now(),
  live = true, -- following the system clock
  paused = false
}

-- Simulated seconds per real second
local speeds = { -3600, -600, -60, -1, 1, 60, 600, 3600 }
local NORMAL = 5
local speed = NORMAL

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
    set(M.ut + dt * speeds[speed] / 86400)
  end
end

function M.now()
  M.live, M.paused, speed = true, false, NORMAL
end

function M.shift(days)
  set(M.ut + days)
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
  local sign = s < 0 and '-' or ''
  s = math.abs(s)
  if s == 1 then return sign == '' and 'normal speed' or 'reverse' end
  return sign .. (s < 3600 and s / 60 .. ' min' or s / 3600 .. ' hr') .. ' per second'
end

return M
