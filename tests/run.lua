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
  check(count == 8922, 'star catalog has the expected size', count .. ' stars')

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

-- Constellations and identification
do
  local ffi = require 'ffi'
  local catalog = require 'src.catalog'
  local identify = require 'src.identify'
  local file = assert(io.open('data/stars.bin', 'rb'))
  local bytes = file:read('*a')
  file:close()
  local data = ffi.cast('const float*', bytes)
  catalog.load(#bytes / 32, function(i)
    local s = data + (i - 1) * 8
    return s[0], s[1], s[2], s[3], s[4], s[5], s[6]
  end)

  local wrong = 0
  for _, r in ipairs(reference.constellations) do
    local ra, dec = math.rad(r[1] * 15), math.rad(r[2])
    local c = catalog.constellationAt(math.cos(dec) * math.cos(ra), math.cos(dec) * math.sin(ra), math.sin(dec))
    if c.code ~= r[3] then wrong = wrong + 1 end
  end
  check(wrong == 0, 'constellation boundaries match Astronomy Engine', wrong .. ' of ' .. #reference.constellations .. ' wrong')

  local flagged = 0
  for i = 1, catalog.count do
    if (bytes:byte(i * 32) == 255) ~= (catalog.figure[i] or false) then flagged = flagged + 1 end
  end
  check(flagged == 0, 'figure stars are flagged for the shader')

  -- San Francisco, 2026-01-15 9 PM: Orion, Taurus, Gemini and Jupiter are up
  local ut = time.fromCalendar(2026, 1, 16, 5)
  local bodies, matrix = ephemeris.bodies(ut, 37.7749, -122.4194)
  local sky = { bodies = bodies, matrix = matrix, years = ut / 365.25 }
  local options = { limit = 5.5, figures = true, deepsky = true }

  -- Point at J2000 coordinates, `off` degrees too far north
  local function pointAt(ra, dec, off)
    ra, dec = math.rad(ra * 15), math.rad(dec + (off or 0))
    local x, y, z = ephemeris.apply(matrix, math.cos(dec) * math.cos(ra), math.cos(dec) * math.sin(ra), math.sin(dec))
    x, y, z = ephemeris.refract(x, y, z)
    return identify.find(sky, x, y, z, options)
  end
  local function expect(title, line, constellation, ...)
    local c, found = pointAt(...)
    local ok = c.name == constellation and (found and found.title) == title and (not line or found.lines[1] == line)
    check(ok, 'pointing finds ' .. (title or 'nothing') .. ' in ' .. constellation,
      not ok and (found and found.title .. ': ' .. found.lines[1] or 'nothing') .. ' in ' .. c.name or nil)
  end
  expect('Betelgeuse', 'Alpha Orionis, star in Orion', 'Orion', 5.9195, 7.407, .8)
  expect('Sirius', 'Alpha Canis Majoris, star in Canis Major', 'Canis Major', 6.7525, -16.716, -1)
  expect('Orion Nebula', 'M42, nebula with star cluster in Orion', 'Orion', 5.588, -5.39, 0)
  expect('Pleiades', 'M45, open cluster in Taurus', 'Taurus', 3.79, 24.1, .1)
  expect('Aldebaran', 'Alpha Tauri, star in Taurus', 'Taurus', 4.5987, 16.509, .1)
  expect('Andromeda Galaxy', 'M31, galaxy in Andromeda', 'Andromeda', .712, 41.27, .3)
  expect('Alnilam', nil, 'Orion', 5.6036, -1.202, .5)
  expect('Eta Orionis', 'Star in Orion', 'Orion', 5.4079, -2.397, 0)
  options = { limit = 2, figures = false, deepsky = false }
  expect(nil, nil, 'Orion', 6, 15)
  options = { limit = 2, figures = false, deepsky = true }
  expect('Orion Nebula', nil, 'Orion', 5.588, -5.39, 0)

  options = { limit = 5.5, figures = true, deepsky = true }
  local jupiter = bodies.jupiter
  local c, found = identify.find(sky, jupiter.x, jupiter.y, jupiter.z, options)
  check(c.name == 'Gemini' and found.title == 'Jupiter' and found.lines[1] == 'Planet in Gemini', 'pointing finds Jupiter in Gemini', table.concat(found.lines, '; '))

  -- Phases on known dates (UTC): new 2026-12-09, first quarter 12-17, full 12-24, last quarter 12-30
  for _, p in ipairs { { 12, 'Waxing crescent' }, { 17, 'First quarter' }, { 20, 'Waxing gibbous' }, { 24, 'Full Moon' }, { 27, 'Waning gibbous' }, { 30, 'Last quarter' } } do
    local at = time.fromCalendar(2026, 12, p[1], 12)
    local list, m = ephemeris.bodies(at, 0, 0)
    local _, f = identify.find({ bodies = list, matrix = m, years = 27 }, list.moon.x, list.moon.y, list.moon.z, options)
    check(f.title == 'Moon' and f.lines[1]:sub(1, #p[2]) == p[2], 'Moon phase on 2026-12-' .. p[1], f.lines[1])
  end

  local start = os.clock()
  for _ = 1, 200 do pointAt(5.5, 0) end
  print(('      identification takes %.2f ms'):format((os.clock() - start) * 5))
end

-- Daylight and air
do
  local light = require 'src.light'
  local previous, ok = light.compute(-90, 6.5), true
  check(previous.limit == 6.5 and previous.day == 0 and previous.dusk == 0, 'the Sun has no effect at night')
  for altitude = -89.5, 90, .5 do
    local now = light.compute(altitude, 6.5)
    ok = ok and now.limit <= previous.limit and previous.limit - now.limit < .4 and now.day >= previous.day and now.dusk >= 0 and now.dusk <= 1
    previous = now
  end
  check(ok and previous.day == 1 and previous.limit == -4.5, 'daylight grows smoothly as the Sun rises')
  check(light.compute(10, 3).limit < -4 and light.compute(-20, 3).limit == 3, 'city limits still apply at night')
  local function lost(degrees) return light.extinction(math.sin(math.rad(degrees))) end
  -- Published values for 0.2 magnitudes per air mass: 0.2 lost at 30 degrees, about 0.9 at 10
  check(lost(90) < .001 and math.abs(lost(30) - .2) < .01 and math.abs(lost(10) - .92) < .05 and lost(0) > 5, 'stars dim near the horizon',
    ('%.2f at 30 degrees, %.2f at 10, %.1f at 0'):format(lost(30), lost(10), lost(0)))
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

-- Clock, settings and panel
do
  local clock = require 'src.clock'
  local locations = require 'src.astro.locations'
  local menu = require 'src.menu'
  local settings = require 'src.settings'
  local sf = locations[1]

  local function at(...) clock.shift(time.fromCalendar(...) - clock.ut) end
  local function shows(...)
    local c = clock.civil(settings.location())
    local want = { ... }
    for i, field in ipairs { 'year', 'month', 'day', 'hour', 'minute' } do
      if want[i] and c[field] ~= want[i] then return false end
    end
    return true, c
  end

  at(2027, 1, 31, 20) -- noon in San Francisco
  clock.adjust('month', 1, sf)
  check(shows(2027, 2, 28, 12, 0), 'a month after January 31 is February 28')
  clock.adjust('month', 1, sf)
  check(shows(2027, 3, 28, 12, 0), 'changing the month keeps the time across daylight saving')
  at(2028, 2, 29, 20)
  clock.adjust('year', -1, sf)
  check(shows(2027, 2, 28, 12, 0), 'a year before February 29 is February 28')
  at(2027, 1, 1, 20)
  clock.adjust('month', -1, sf)
  check(shows(2026, 12, 1, 12, 0), 'months wrap to the previous year')
  clock.adjust('day', -1, sf)
  check(shows(2026, 11, 30, 12, 0), 'days wrap to the previous month')
  clock.tonight(sf)
  check(shows(nil, nil, nil, 21, 0) and not clock.live, 'tonight is 9 PM')

  -- Jumping by days must hold the stars still
  at(2027, 1, 1, 5)
  for _ = 1, 4 do clock.changeSpeed(1) end
  local before = ephemeris.observe(clock.ut, 37, -122)
  local start = clock.ut
  for _ = 1, 100 do clock.update(.1) end
  local after = ephemeris.observe(clock.ut, 37, -122)
  local drift = 0
  for i = 1, 9 do drift = math.max(drift, math.abs(before[i] - after[i])) end
  check(clock.ut - start > 95 and drift < 1e-3, 'jumping by days holds the stars still', ('%.0f days, drift %.4f'):format(clock.ut - start, drift))
  clock.now()

  -- Settings survive a round trip, and damaged files are ignored
  settings.setLocation(locations[13])
  settings.limit, settings.figures, settings.labels = 3.25, 'pointed', false
  local text = settings.serialize()
  settings.setLocation(sf)
  settings.limit, settings.figures, settings.labels = 6, 'all', true
  settings.parse(text)
  check(settings.location().name == 'Delhi' and settings.limit == 3.25 and settings.figures == 'pointed' and not settings.labels, 'settings round trip')
  settings.setCoordinates(-45.04, 190)
  text = settings.serialize()
  settings.setLocation(sf)
  settings.parse(text)
  check(settings.location().name == '45.0° S, 170.0° W' and settings.location().offset == -11, 'custom location round trip', settings.location().name)
  settings.parse('limit = 99\nfigures = banana\nlabels = maybe\nlatitude = 500\nlongitude = 3\nlocation = Atlantis\n\0garbage')
  check(settings.limit == 6.5 and settings.figures == 'pointed' and not settings.labels and settings.location().latitude == -45, 'invalid settings are ignored')
  settings.setLocation(sf)

  -- Every widget on every tab is on the panel, clear of the others, and works
  local problems, count = {}, 0
  local quiz = require 'src.quiz'
  for _, tab in ipairs { 'Time', 'Place', 'Sky', 'Extras', 'Quiz', 'Quiz', 'Help' } do
    quiz.active = not quiz.active -- the quiz has other buttons while it runs
    menu.tab = tab
    local widgets = menu.build(true)
    for i, a in ipairs(widgets) do
      count = count + 1
      if math.abs(a.x) + a.w / 2 > menu.WIDTH / 2 or math.abs(a.y) + a.h / 2 > menu.HEIGHT / 2 then problems[#problems + 1] = a.id .. ' sticks out' end
      for j = i + 1, #widgets do
        local b = widgets[j]
        if math.abs(a.x - b.x) < (a.w + b.w) / 2 and math.abs(a.y - b.y) < (a.h + b.h) / 2 then problems[#problems + 1] = a.id .. ' overlaps ' .. b.id end
      end
      if menu.at(widgets, a.x, a.y) ~= a then problems[#problems + 1] = a.id .. ' cannot be hit' end
      if a.set then a.set(.5) else a.action(0) end
      menu.tab = tab
    end
  end
  quiz.active, quiz.request = false, nil
  check(#problems == 0, 'panel buttons', #problems == 0 and count .. ' buttons' or table.concat(problems, ', '))
end

-- Quiz
do
  local catalog = require 'src.catalog'
  local identify = require 'src.identify'
  local quiz = require 'src.quiz'
  local art = require 'data.art'
  math.randomseed(1)

  local ut = time.fromCalendar(2026, 1, 16, 5)
  local bodies, matrix = ephemeris.bodies(ut, 37.7749, -122.4194)
  local sky = { bodies = bodies, matrix = matrix, years = ut / 365.25 }
  local options = { limit = 5.5, figures = true, deepsky = true }

  for _, mode in ipairs { 'find', 'name' } do
    for _, topic in ipairs(quiz.topics) do
      quiz.mode, quiz.topic = mode, topic[1]
      quiz.start(sky, 0, 0, -1)
      local problem, seen, previous = nil, {}, nil
      for i = 1, 60 do
        local target = quiz.target
        local x, y, z = quiz.direction(target, sky)
        if y < .2 then problem = target.name .. ' is too low' end
        if target == previous then problem = target.name .. ' twice in a row' end
        previous = target
        seen[target.name] = true
        if mode == 'find' then
          -- Pointing right at it must be correct, whatever else is close by
          local constellation, found = identify.find(sky, x, y, z, options)
          quiz.answer(sky, x, y, z, constellation, found)
        else
          local places, names = 0, {}
          for j, choice in ipairs(quiz.choices) do
            if names[choice.name] then problem = choice.name .. ' offered twice' end
            names[choice.name] = true
            if choice == target then places = places + 1; if i % 2 == 1 or quiz.answered == nil then quiz.choose(j) end end
          end
          if #quiz.choices ~= 4 or places ~= 1 then problem = target.name .. ' has bad choices' end
        end
        if quiz.answered ~= 'right' then problem = 'right answer for ' .. target.name .. ' was ' .. tostring(quiz.answered) end
        quiz.next(sky, 0, 0, -1)
      end
      local count = 0
      for _ in pairs(seen) do count = count + 1 end
      check(not problem and quiz.right == 60 and quiz.asked == 60, ('quiz: %s, %s'):format(mode, topic[2]:lower()), problem or count .. ' different questions')
    end
  end

  -- Wrong answers, and asking about them again
  quiz.mode, quiz.topic = 'find', 'main'
  quiz.start(sky, 0, 0, -1)
  local target = quiz.target
  local x, y, z = quiz.direction(target, sky)
  quiz.answer(sky, -x, y, -z, identify.find(sky, -x, y, -z, options))
  check(quiz.answered == 'wrong' and quiz.asked == 1 and quiz.right == 0 and quiz.given ~= target.name, 'quiz: a wrong answer is wrong', 'said ' .. tostring(quiz.given) .. ' for ' .. target.name)
  quiz.answer(sky, x, y, z, identify.find(sky, x, y, z, options))
  check(quiz.asked == 1, 'quiz: only the first answer counts')
  local again, others = 0, {}
  for _ = 1, 600 do
    quiz.next(sky, 0, 0, -1)
    if quiz.target == target then again = again + 1 else others[quiz.target] = (others[quiz.target] or 0) + 1 end
  end
  local most = 0
  for _, n in pairs(others) do most = math.max(most, n) end
  check(again > most, 'quiz: missed things come up more often', ('%d times, others at most %d'):format(again, most))

  -- Nothing on the sky may give the answer away
  quiz.start(sky, 0, 0, -1)
  local show = quiz.show()
  check(not show.labels and show.figures == 'off' and show.art == 'off', 'quiz: hides names and figures')
  quiz.stop()

  -- Drawings: every constellation has one, on the right part of the sky
  local worst, who = 0, nil
  for _, c in ipairs(catalog.constellations) do
    local e = art[c.code]
    local x, y, z = e[3] / 2 + e[6] / 2 + e[9], e[4] / 2 + e[7] / 2 + e[10], e[5] / 2 + e[8] / 2 + e[11]
    local n, closest = math.sqrt(x * x + y * y + z * z), 180
    for _, line in ipairs(c.lines) do
      for _, star in ipairs(line) do
        local sx, sy, sz = catalog.position(star, 0)
        closest = math.min(closest, math.deg(math.acos((x * sx + y * sy + z * sz) / n)))
      end
    end
    if closest > worst then worst, who = closest, c.name end
  end
  check(worst < 25, 'drawings are at their constellations', ('worst %.0f degrees from the middle, %s'):format(worst, who))
  quiz.mode, quiz.topic = 'find', 'main'
end

print(failures == 0 and '\nAll tests passed' or '\n' .. failures .. ' test(s) failed')
os.exit(failures == 0 and 0 or 1)
