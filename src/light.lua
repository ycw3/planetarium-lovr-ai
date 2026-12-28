-- How daylight and air affect what can be seen. Pure logic: no LÖVR dependency.

local M = {}

-- Magnitude of the faintest star visible in a dark place, by the Sun's altitude in degrees
local twilight = {
  { -18, 7 }, { -15, 6 }, { -12, 4.7 }, { -9, 3 }, { -6, 1 }, { -3, -1 }, { 0, -2.5 }, { 5, -4 }, { 90, -4.5 }
}

local function smoothstep(a, b, x)
  local t = math.max(0, math.min(1, (x - a) / (b - a)))
  return t * t * (3 - 2 * t)
end

-- `limit` is the faintest magnitude the surroundings allow at night. Returns
--   limit  the same, with daylight taken into account
--   day    0 at night to 1 in full daylight
--   dusk   strength of the colours around the Sun at sunrise and sunset, 0 to 1
function M.compute(sunAltitude, limit)
  local visible = twilight[1][2]
  for i = 2, #twilight do
    local a, b = twilight[i - 1], twilight[i]
    if sunAltitude >= a[1] then
      local t = math.min(1, (sunAltitude - a[1]) / (b[1] - a[1]))
      visible = a[2] + (b[2] - a[2]) * t
    end
  end
  return {
    limit = math.min(limit, visible),
    day = smoothstep(-15, 8, sunAltitude) ^ 2,
    dusk = smoothstep(-15, -3, sunAltitude) * (1 - smoothstep(2, 14, sunAltitude))
  }
end

-- How many times more air there is to look through than straight up, from the sine of the
-- altitude (Rozenberg 1966). Mirrored below the horizon, for looking through the ground.
-- common.lua has a copy of this and the next function for shaders: keep them in sync.
function M.airmass(sine)
  local s = math.abs(sine)
  return 1 / (s + .025 * math.exp(-11 * s))
end

-- Magnitudes of light lost to the air, compared with looking straight up
function M.extinction(sine)
  return .2 * (M.airmass(sine) - 1)
end

return M
