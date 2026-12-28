-- Astronomy tests. Run from the project root with LuaJIT or Lua 5.1:
--   luajit tests/run.lua

package.path = './?.lua;' .. package.path

local ephemeris = require 'src.astro.ephemeris'
local time = require 'src.astro.time'
local reference = require 'tests.reference'

local failures = 0
local function check(ok, label, detail)
  print((ok and 'ok    ' or 'FAIL  ') .. label .. (detail and '  (' .. detail .. ')' or ''))
  if not ok then failures = failures + 1 end
end

-- Angle in arcminutes between two altitude/azimuth directions in degrees. Stays accurate for tiny angles.
local function separation(alt1, az1, alt2, az2)
  local r = math.rad
  local a = math.sin(r(alt2 - alt1) / 2) ^ 2 + math.cos(r(alt1)) * math.cos(r(alt2)) * math.sin(r(az2 - az1) / 2) ^ 2
  return math.deg(2 * math.asin(math.min(1, math.sqrt(a)))) * 60
end

local function altAz(x, y, z)
  return math.deg(math.asin(y)), math.deg(math.atan2(x, -z)) % 360
end

-- Undo refraction, for comparing with airless reference positions.
local function airless(alt)
  local guess = alt
  for _ = 1, 20 do guess = guess - (guess + ephemeris.refraction(guess) - alt) end
  return guess
end

-- Against the library the code was ported from: should match to rounding error.
do
  local angle, magnitude, phase, distance = 0, 0, 0, 0
  for _, r in ipairs(reference.engine) do
    local body = ephemeris.bodies(r[2], r[3], r[4])[r[1]]
    angle = math.max(angle, separation(body.altitude, body.azimuth, r[5], r[6]))
    distance = math.max(distance, math.abs(body.distance - r[9]))
    if r[1] ~= 'sun' then
      magnitude = math.max(magnitude, math.abs(body.magnitude - r[7]))
      phase = math.max(phase, math.abs(body.phase - r[8]))
    end
  end
  check(angle < 0.001, 'positions match Astronomy Engine', ('worst %.6f arcmin'):format(angle))
  -- The port solves for light travel time in one step instead of iterating: tens of km at Neptune.
  check(distance < 1e-6, 'distances match Astronomy Engine', ('worst %.1e AU'):format(distance))
  check(magnitude < 0.001, 'magnitudes match Astronomy Engine', ('worst %.6f'):format(magnitude))
  check(phase < 0.001, 'phase angles match Astronomy Engine', ('worst %.6f deg'):format(phase))
end

-- Against JPL: the independent check that the sky is actually right.
do
  local worst = {}
  for _, r in ipairs(reference.jpl) do
    local body = ephemeris.bodies(r[2], r[3], r[4])[r[1]]
    worst[r[1]] = math.max(worst[r[1]] or 0, separation(airless(body.altitude), body.azimuth, r[5], r[6]))
  end
  for _, name in ipairs { 'sun', 'moon', 'mercury', 'venus', 'mars', 'jupiter', 'saturn', 'uranus', 'neptune' } do
    check(worst[name] < 1.5, name .. ' matches JPL DE421', ('worst %.2f arcmin'):format(worst[name]))
  end
end

-- Catalog stars through the same path the star shader uses.
do
  local ffi = require 'ffi'
  local file = assert(io.open('data/stars.bin', 'rb'))
  local bytes = file:read('*a')
  file:close()
  local count = #bytes / 32
  local data = ffi.cast('const float*', bytes)
  check(count == 8920, 'star catalog has the expected size', count .. ' stars')

  -- The bright test stars are found by catalog position, so this also checks the catalog itself.
  local sorted = true
  for i = 1, count - 1 do sorted = sorted and data[i * 8 + 3] >= data[i * 8 - 5] end
  check(sorted, 'star catalog is sorted by brightness')

  local worst = {}
  for _, r in ipairs(reference.stars) do
    local matrix = ephemeris.observe(r[2], r[3], r[4])
    local years = r[2] / 365.25
    local best = math.huge
    for i = 0, 99 do
      local s = data + i * 8
      local x, y, z = ephemeris.apply(matrix, s[0] + s[4] * years, s[1] + s[5] * years, s[2] + s[6] * years)
      local n = math.sqrt(x * x + y * y + z * z)
      local alt, az = altAz(x / n, y / n, z / n)
      best = math.min(best, separation(alt, az, r[5], r[6]))
    end
    worst[r[1]] = math.max(worst[r[1]] or 0, best)
  end
  for name, angle in pairs(worst) do
    check(angle < 0.6, name .. ' matches Skyfield', ('worst %.2f arcmin'):format(angle))
  end
end

-- Calendar
do
  local ok = true
  for ut = -800000.25, 400000, 997.37 do
    local c = time.toCalendar(ut)
    ok = ok and math.abs(time.fromCalendar(c.year, c.month, c.day, c.hour, c.minute, c.second) - ut) <= 0.51 / 86400
  end
  check(ok, 'calendar conversion round trips')

  local c = time.toCalendar(time.fromCalendar(2024, 2, 29, 23, 59, 59))
  check(c.year == 2024 and c.month == 2 and c.day == 29 and c.hour == 23 and c.second == 59 and c.weekday == 5, 'leap day')
  check(time.fromCalendar(2000, 1, 1, 12) == 0, 'epoch is J2000')

  local d = os.date('!*t')
  local now = time.toCalendar(time.now())
  check(d.year == now.year and d.yday and d.month == now.month and d.day == now.day and d.wday == now.weekday, 'now() matches the system clock')
end

-- Time zones, either side of each daylight saving transition
do
  local sf = { offset = -8, dst = 'us' }
  local london = { offset = 0, dst = 'eu' }
  local sydney = { offset = 10, dst = 'au' }
  local cases = {
    { sf, -8, 2026, 3, 8, 9, 59 }, { sf, -7, 2026, 3, 8, 10, 1 }, { sf, -7, 2026, 11, 1, 8, 59 }, { sf, -8, 2026, 11, 1, 9, 1 },
    { sf, -8, 2026, 12, 28, 0, 0 }, { sf, -7, 2027, 7, 4, 0, 0 },
    { london, 0, 2026, 3, 29, 0, 59 }, { london, 1, 2026, 3, 29, 1, 1 }, { london, 1, 2026, 10, 25, 0, 59 }, { london, 0, 2026, 10, 25, 1, 1 },
    { sydney, 11, 2026, 4, 4, 15, 59 }, { sydney, 10, 2026, 4, 4, 16, 1 }, { sydney, 10, 2026, 10, 3, 15, 59 }, { sydney, 11, 2026, 10, 3, 16, 1 },
    { { offset = 9 }, 9, 2026, 7, 1, 0, 0 }
  }
  local ok = true
  for _, c in ipairs(cases) do
    local got = time.offset(time.fromCalendar(unpack(c, 3)), c[1])
    if got ~= c[2] then
      ok = false
      print(('      %d-%02d-%02d %02d:%02d UTC: expected %+d, got %+d'):format(c[3], c[4], c[5], c[6], c[7], c[2], got))
    end
  end
  check(ok, 'daylight saving transitions')
end

print(failures == 0 and '\nAll tests passed' or '\n' .. failures .. ' test(s) failed')
os.exit(failures == 0 and 0 or 1)
