-- What is in a given direction of the sky. Pure logic: no LÖVR dependency.

local catalog = require 'src.catalog'
local ephemeris = require 'src.astro.ephemeris'
local light = require 'src.light'

local M = {}

local REACH = 2.5 -- degrees from the pointer to the furthest object it can pick
-- Brighter objects are easier to pick: each magnitude counts for this many degrees. Stars without
-- a name are only picked when nothing better is near.
local BRIGHTNESS_WEIGHT = .2
local UNNAMED_PENALTY = .6

local sqrt, deg, asin, max, min, floor = math.sqrt, math.deg, math.asin, math.max, math.min, math.floor

local SPEED_OF_LIGHT = 299792.458 -- km/s

local function capitalize(s) return (s:gsub('^%l', string.upper)) end

local function lightTime(au)
  local seconds = au * ephemeris.KM_PER_AU / SPEED_OF_LIGHT
  if seconds < 60 then return ('%.1f light seconds away'):format(seconds) end
  if seconds < 5400 then return ('%.0f light minutes away'):format(seconds / 60) end
  return ('%.1f light hours away'):format(seconds / 3600)
end

local function commas(n)
  local s = ('%d'):format(n)
  repeat
    local k
    s, k = s:gsub('^(%d+)(%d%d%d)', '%1,%2')
  until k == 0
  return s
end

local function lightYears(n)
  return (n < 20 and ('%.1f'):format(n) or commas(floor(n + .5))) .. ' light years away'
end

local function describeSize(arcminutes)
  if arcminutes >= 60 then return ('%.1f° across'):format(arcminutes / 60) end
  if arcminutes >= 1 then return ('%.0f\' across'):format(arcminutes) end
  return ('%.0f" across'):format(arcminutes * 60)
end

local function howToSee(magnitude)
  if magnitude <= 4.5 then return 'visible to the naked eye' end
  if magnitude <= 8 then return 'best with binoculars' end
  return 'needs a telescope'
end

-- The Moon's phase from its position relative to the Sun, both in the horizon frame.
local function moonPhase(sky)
  local sun, moon = sky.bodies.sun, sky.bodies.moon
  local lit = (1 + math.cos(math.rad(moon.phase))) / 2
  -- Waxing while the Moon is east of the Sun, turning about the ecliptic pole
  local px, py, pz = ephemeris.apply(sky.matrix, 0, -.397777, .917482)
  local waxing = px * (sun.y * moon.z - sun.z * moon.y) + py * (sun.z * moon.x - sun.x * moon.z) + pz * (sun.x * moon.y - sun.y * moon.x) > 0
  local name
  if lit < .02 then name = 'New Moon'
  elseif lit > .98 then name = 'Full Moon'
  elseif lit > .45 and lit < .55 then name = waxing and 'First quarter' or 'Last quarter'
  else name = (waxing and 'Waxing ' or 'Waning ') .. (lit < .5 and 'crescent' or 'gibbous') end
  return ('%s, %.0f%% lit'):format(name, lit * 100)
end

local function describeBody(body, constellation, sky)
  local place = ' in ' .. constellation.name
  local result = { kind = 'body', key = body.name, title = capitalize(body.name) }
  if body.name == 'moon' then
    result.lines = { moonPhase(sky), 'The Moon is' .. place, lightTime(body.distance) }
  elseif body.name == 'sun' then
    result.lines = { 'Our star,' .. place, lightTime(body.distance) }
  else
    result.lines = { 'Planet' .. place, ('Magnitude %.1f'):format(body.magnitude), lightTime(body.distance) }
  end
  return result
end

local function describeStar(i, constellation)
  local magnitude = ('Magnitude %.1f'):format(catalog.magnitude[i])
  local info = catalog.names[i]
  if not info then
    return { kind = 'star', key = i, title = 'Unnamed star', lines = { 'In ' .. constellation.name, magnitude } }
  end
  local name, designation, distance = info[1], info[2], info[3]
  local lines = { (name and designation and designation .. ', star' or 'Star') .. ' in ' .. constellation.name, magnitude }
  if distance then lines[3] = lightYears(distance) end
  return { kind = 'star', key = i, title = name or designation, lines = lines }
end

local function describeDeepSky(i, constellation)
  local o = catalog.deepsky[i]
  local lines = { (o.name and o.code .. ', ' .. o.kind or capitalize(o.kind)) .. ' in ' .. constellation.name }
  if o.magnitude then
    lines[2] = ('Magnitude %.1f, %s'):format(o.magnitude, howToSee(o.magnitude))
  elseif o.kind == 'dark nebula' then
    lines[2] = 'A dust cloud, dark against the stars behind it'
  end
  lines[#lines + 1] = describeSize(o.major)
  return { kind = 'deepsky', key = i, title = o.name or o.code, lines = lines }
end

-- Find what the pointer is on.
--   sky         bodies, matrix and years for this instant (see main.lua)
--   px, py, pz  apparent direction, unit vector in the horizon frame
--   options     limit: faintest visible magnitude
--               figures: whether stars in constellation figures are always visible
--               deepsky: whether deep-sky objects are shown
-- Returns the constellation there, and the closest object if there is one in reach:
--   { kind = 'body' | 'star' | 'deepsky', key, title, lines, x, y, z }
-- where x, y, z is its apparent direction in the horizon frame.
function M.find(sky, px, py, pz, options)
  local bestScore, bestKind, bestKey, bx, by, bz = math.huge, nil, nil, nil, nil, nil

  -- Undo refraction to compare with catalog positions
  local altitude = deg(asin(max(-1, min(1, py))))
  local lowered = math.rad(altitude - ephemeris.refraction(altitude))
  local flat = max(sqrt(px * px + pz * pz), 1e-9)
  local k = math.cos(lowered) / flat
  local ex, ey, ez = ephemeris.applyInverse(sky.matrix, px * k, math.sin(lowered), pz * k)

  -- Angle in degrees between the pointer and a direction, from the length of the chord between them
  local function consider(kind, key, chord2, magnitude, radius, x, y, z)
    local angle = deg(2 * asin(min(1, sqrt(chord2) / 2)))
    if angle > REACH + radius then return end
    local score = max(0, angle - radius) + BRIGHTNESS_WEIGHT * magnitude
    if score < bestScore then bestScore, bestKind, bestKey, bx, by, bz = score, kind, key, x, y, z end
  end

  for _, body in ipairs(sky.bodies) do
    local dx, dy, dz = body.x - px, body.y - py, body.z - pz
    consider('body', body.name, dx * dx + dy * dy + dz * dz, max(-3, min(1, body.magnitude)), .25, body.x, body.y, body.z)
  end

  if options.deepsky then
    for i, o in ipairs(catalog.deepsky) do
      local p = o.position
      local dx, dy, dz = p[1] - ex, p[2] - ey, p[3] - ez
      -- Inside a large object counts as on it, but leaves room to pick the stars around its edge
      consider('deepsky', i, dx * dx + dy * dy + dz * dz, 3, o.minor / 120 * .7, p[1], p[2], p[3])
    end
  end

  -- The pointer's surroundings are close enough to all have about the same air in front of them
  local limit = options.limit - light.extinction(py)
  local years, reach2 = sky.years, (2 * math.sin(math.rad(REACH) / 2)) ^ 2
  for i = 1, catalog.count do
    local magnitude = catalog.magnitude[i]
    if magnitude <= limit or options.figures and catalog.figure[i] then
      local x, y, z = catalog.position(i, years)
      local dx, dy, dz = x - ex, y - ey, z - ez
      local chord2 = dx * dx + dy * dy + dz * dz
      if chord2 < reach2 then
        consider('star', i, chord2, magnitude + (catalog.names[i] and 0 or UNNAMED_PENALTY / BRIGHTNESS_WEIGHT), 0, x, y, z)
      end
    end
  end

  if not bestKind then return catalog.constellationAt(ex, ey, ez) end

  -- Name the constellation the object is in, which near a border may not be where the pointer is
  local constellation, found
  if bestKind == 'body' then
    -- Bodies have apparent positions: close enough to look up without undoing refraction exactly
    local a = deg(asin(max(-1, min(1, by))))
    local l = math.rad(a - ephemeris.refraction(a))
    local s = math.cos(l) / max(sqrt(bx * bx + bz * bz), 1e-9)
    constellation = catalog.constellationAt(ephemeris.applyInverse(sky.matrix, bx * s, math.sin(l), bz * s))
    found = describeBody(sky.bodies[bestKey], constellation, sky)
  else
    constellation = catalog.constellationAt(bx, by, bz)
    found = (bestKind == 'star' and describeStar or describeDeepSky)(bestKey, constellation)
    local n = sqrt(bx * bx + by * by + bz * bz)
    bx, by, bz = ephemeris.refract(ephemeris.apply(sky.matrix, bx / n, by / n, bz / n))
  end
  found.x, found.y, found.z = bx, by, bz
  return constellation, found
end

return M
