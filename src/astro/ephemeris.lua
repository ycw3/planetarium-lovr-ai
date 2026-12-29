-- Apparent positions of the Sun, Moon and planets, and the rotation from J2000
-- star coordinates to the local sky. Pure Lua: no LÖVR dependency.
--
-- Hand-ported from Astronomy Engine (MIT, (c) 2019-2023 Don Cross); the licence
-- text is in series.lua. Accurate to about one arcminute.
--
-- Frames:
--   EQJ      equatorial, J2000 mean equator and equinox (what star catalogs use)
--   horizon  x = east, y = up, z = south, matching LÖVR with north straight ahead
--
-- Times are `ut`: days since 2000-01-01 12:00 UTC. See time.lua.

local series = require 'src.astro.series'
local time = require 'src.astro.time'

local M = {}

local sin, cos, sqrt, abs, floor, fmod = math.sin, math.cos, math.sqrt, math.abs, math.floor, math.fmod
local asin, acos, rad, deg, pi = math.asin, math.acos, math.rad, math.deg, math.pi
local TAU = 2 * pi
local ASEC2RAD = 4.848136811095359935899141e-6
local ASEC360 = 1296000
local C_AUDAY = 173.1446326846693
local KM_PER_AU = 1.4959787069098932e+8
local EARTH_RADIUS_KM = 6378.1366
local EARTH_FLATTENING = 0.996647180302104

M.KM_PER_AU = KM_PER_AU

M.planets = { 'mercury', 'venus', 'mars', 'jupiter', 'saturn', 'uranus', 'neptune' }

local function log10(x) return math.log(x) / math.log(10) end
local function length(x, y, z) return sqrt(x * x + y * y + z * z) end

-- Matrices are flat, row-major, 9-element tables.

local function multiply(a, b)
  local r = {}
  for i = 0, 2 do
    for j = 1, 3 do
      r[i * 3 + j] = a[i * 3 + 1] * b[j] + a[i * 3 + 2] * b[3 + j] + a[i * 3 + 3] * b[6 + j]
    end
  end
  return r
end

local function apply(m, x, y, z)
  return m[1] * x + m[2] * y + m[3] * z,
         m[4] * x + m[5] * y + m[6] * z,
         m[7] * x + m[8] * y + m[9] * z
end

local function applyInverse(m, x, y, z)
  return m[1] * x + m[4] * y + m[7] * z,
         m[2] * x + m[5] * y + m[8] * z,
         m[3] * x + m[6] * y + m[9] * z
end

M.apply = apply
M.applyInverse = applyInverse

-- Earth orientation

local function meanObliquity(tt)
  local t = tt / 36525
  return ((((-0.0000000434 * t - 0.000000576) * t + 0.00200340) * t - 0.0001831) * t - 46.836769) * t + 84381.406
end

-- Nutation in longitude and obliquity, arcseconds (truncated IAU 2000B).
local function nutationAngles(tt)
  local t = tt / 36525
  local elp = fmod(1287104.79305 + t * 129596581.0481, ASEC360) * ASEC2RAD
  local f = fmod(335779.526232 + t * 1739527262.8478, ASEC360) * ASEC2RAD
  local d = fmod(1072260.70369 + t * 1602961601.2090, ASEC360) * ASEC2RAD
  local om = fmod(450160.398036 - t * 6962890.5431, ASEC360) * ASEC2RAD

  local s, c = sin(om), cos(om)
  local dp = (-172064161 - 174666 * t) * s + 33386 * c
  local de = (92052331 + 9086 * t) * c + 15377 * s

  local arg = 2 * (f - d + om)
  s, c = sin(arg), cos(arg)
  dp = dp + (-13170906 - 1675 * t) * s - 13696 * c
  de = de + (5730336 - 3015 * t) * c - 4587 * s

  arg = 2 * (f + om)
  s, c = sin(arg), cos(arg)
  dp = dp + (-2276413 - 234 * t) * s + 2796 * c
  de = de + (978459 - 485 * t) * c + 1374 * s

  arg = 2 * om
  s, c = sin(arg), cos(arg)
  dp = dp + (2074554 + 207 * t) * s - 698 * c
  de = de + (-897492 + 470 * t) * c - 291 * s

  s, c = sin(elp), cos(elp)
  dp = dp + (1475877 - 3633 * t) * s + 11817 * c
  de = de + (73871 - 184 * t) * c - 1924 * s

  return -0.000135 + dp * 1e-7, 0.000388 + de * 1e-7
end

-- Rotation from EQJ to the mean equator and equinox of date.
local function precession(tt)
  local t = tt / 36525
  local eps0 = 84381.406
  local psia = ((((-0.0000000951 * t + 0.000132851) * t - 0.00114045) * t - 1.0790069) * t + 5038.481507) * t
  local omegaa = ((((0.0000003337 * t - 0.000000467) * t - 0.00772503) * t + 0.0512623) * t - 0.025754) * t + eps0
  local chia = ((((-0.0000000560 * t + 0.000170663) * t - 0.00121197) * t - 2.3814292) * t + 10.556403) * t

  local sa, ca = sin(eps0 * ASEC2RAD), cos(eps0 * ASEC2RAD)
  local sb, cb = sin(-psia * ASEC2RAD), cos(-psia * ASEC2RAD)
  local sc, cc = sin(-omegaa * ASEC2RAD), cos(-omegaa * ASEC2RAD)
  local sd, cd = sin(chia * ASEC2RAD), cos(chia * ASEC2RAD)

  return {
    cd * cb - sb * sd * cc, cd * sb * ca + sd * cc * cb * ca - sa * sd * sc, cd * sb * sa + sd * cc * cb * sa + ca * sd * sc,
    -sd * cb - sb * cd * cc, -sd * sb * ca + cd * cc * cb * ca - sa * cd * sc, -sd * sb * sa + cd * cc * cb * sa + ca * cd * sc,
    sb * sc, -sc * cb * ca - sa * cc, -sc * cb * sa + cc * ca
  }
end

-- Rotation from the mean to the true equator and equinox of date.
local function nutation(dpsi, meanObl, trueObl)
  local cm, sm, ct, st = cos(meanObl), sin(meanObl), cos(trueObl), sin(trueObl)
  local cp, sp = cos(dpsi), sin(dpsi)
  return {
    cp, -sp * cm, -sp * sm,
    sp * ct, cp * cm * ct + sm * st, cp * sm * ct - cm * st,
    sp * st, cp * cm * st - sm * ct, cp * sm * st + cm * ct
  }
end

-- Everything about the Earth's orientation at an instant.
local function orientation(ut, tt)
  local dpsi, deps = nutationAngles(tt)
  local mobl = meanObliquity(tt) * ASEC2RAD
  local toDate = multiply(nutation(dpsi * ASEC2RAD, mobl, mobl + deps * ASEC2RAD), precession(tt))

  -- Greenwich apparent sidereal time, degrees
  local t = tt / 36525
  local era = 360 * fmod(0.7790572732640 + 0.00273781191135448 * ut + fmod(ut, 1), 1)
  local st = dpsi * cos(mobl) + 0.014506 +
    ((((-0.0000000368 * t - 0.000029956) * t - 0.00000044) * t + 1.3915817) * t + 4612.156534) * t
  return toDate, (st / 3600 + era) % 360, mobl
end

-- Planets

local function vsopSum(formula, t, clamp)
  local power, total = 1, 0
  for i = 1, #formula do
    local s, sum = formula[i], 0
    for j = 1, #s, 3 do
      sum = sum + s[j] * cos(s[j + 1] + s[j + 2] * t)
    end
    sum = sum * power
    total = total + (clamp and fmod(sum, TAU) or sum)
    power = power * t
  end
  return total
end

-- Heliocentric EQJ position, AU.
local function helio(name, tt)
  local model, t = series.vsop[name], tt / 365250
  local lon = vsopSum(model.lon, t, true)
  local lat = vsopSum(model.lat, t, false)
  local r = vsopSum(model.rad, t, false)
  local x, y, z = r * cos(lat) * cos(lon), r * cos(lat) * sin(lon), r * sin(lat)
  return x + 0.000000440360 * y - 0.000000190919 * z,
         -0.000000479966 * x + 0.917482137087 * y - 0.397776982902 * z,
         0.397776982902 * y + 0.917482137087 * z
end

-- Moon

local function sine(turns) return sin(TAU * turns) end
local function turns(x) return TAU * (x - floor(x)) end

-- Geocentric ecliptic longitude, latitude (radians, mean equinox of date) and distance (AU).
local function moonEcliptic(tt)
  local T = tt / 36525
  local T2 = T * T
  local s1, s2, s3 = sine(0.19833 + 0.05611 * T), sine(0.27869 + 0.04508 * T), sine(0.16827 - 0.36903 * T)
  local s4, s5 = sine(0.34734 - 5.37261 * T), sine(0.10498 - 5.37899 * T)
  local s6, s7 = sine(0.42681 - 0.41855 * T), sine(0.14943 - 5.37511 * T)
  local dl0 = 0.84 * s1 + 0.31 * s2 + 14.27 * s3 + 7.26 * s4 + 0.28 * s5 + 0.24 * s6
  local dl = 2.94 * s1 + 0.31 * s2 + 14.27 * s3 + 9.34 * s4 + 1.12 * s5 + 0.83 * s6
  local dls = -6.40 * s1 - 1.89 * s6
  local df = 0.21 * s1 + 0.31 * s2 + 14.27 * s3 - 88.70 * s4 - 15.30 * s5 + 0.24 * s6 - 1.86 * s7
  local dd = dl0 - dls
  local dgam = -3332e-9 * sine(0.59734 - 5.37261 * T) - 539e-9 * sine(0.35498 - 5.37899 * T) - 64e-9 * sine(0.39943 - 5.37511 * T)

  local l0 = turns(0.60643382 + 1336.85522467 * T - 0.00000313 * T2) + dl0 * ASEC2RAD
  local l = turns(0.37489701 + 1325.55240982 * T + 0.00002565 * T2) + dl * ASEC2RAD
  local ls = turns(0.99312619 + 99.99735956 * T - 0.00000044 * T2) + dls * ASEC2RAD
  local f = turns(0.25909118 + 1342.22782980 * T - 0.00000892 * T2) + df * ASEC2RAD
  local d = turns(0.82736186 + 1236.85308708 * T - 0.00000397 * T2) + dd * ASEC2RAD

  -- Each unit of |p|, |q|, |r| scales a term's amplitude by the matching factor.
  local fl, fls, ff = 1.000002208, 0.997504612 - 0.002495388 * T, 1.000002708 + 139.978 * dgam
  local function term(p, q, r, s)
    local amp = fl ^ abs(p) * fls ^ abs(q) * ff ^ abs(r)
    local arg = p * l + q * ls + r * f + s * d
    return amp * cos(arg), amp * sin(arg)
  end

  local dlam, ds, gam1c, sinpi = 0, 0, 0, 3422.7
  for i = 1, #series.moon do
    local k = series.moon[i]
    local re, im = term(k[5], k[6], k[7], k[8])
    dlam = dlam + k[1] * im
    ds = ds + k[2] * im
    gam1c = gam1c + k[3] * re
    sinpi = sinpi + k[4] * re
  end

  local function im(p, q, r, s) return (select(2, term(p, q, r, s))) end
  local n = -526.069 * im(0, 0, 1, -2) - 3.352 * im(0, 0, 1, -4) + 44.297 * im(1, 0, 1, -2) - 6.000 * im(1, 0, 1, -4)
    + 20.599 * im(-1, 0, 1, 0) - 30.598 * im(-1, 0, 1, -2) - 24.649 * im(-2, 0, 1, 0) - 2.000 * im(-2, 0, 1, -2)
    - 22.571 * im(0, 1, 1, -2) + 10.985 * im(0, -1, 1, -2)

  dlam = dlam
    + 0.82 * sine(0.7736 - 62.5512 * T) + 0.31 * sine(0.0466 - 125.1025 * T)
    + 0.35 * sine(0.5785 - 25.1042 * T) + 0.66 * sine(0.4591 + 1335.8075 * T)
    + 0.64 * sine(0.3130 - 91.5680 * T) + 1.14 * sine(0.1480 + 1331.2898 * T)
    + 0.21 * sine(0.5918 + 1056.5859 * T) + 0.44 * sine(0.5784 + 1322.8595 * T)
    + 0.24 * sine(0.2275 - 5.7374 * T) + 0.28 * sine(0.2965 + 2.6929 * T)
    + 0.33 * sine(0.3132 + 6.3368 * T)

  local s = f + ds * ASEC2RAD
  local lat = ff * (18518.511 + 1.189 + gam1c) * sin(s) - 6.24 * sin(3 * s) + n
  return l0 + dlam * ASEC2RAD, lat * ASEC2RAD, (EARTH_RADIUS_KM / KM_PER_AU) / (ASEC2RAD * 0.999953253 * sinpi)
end

-- Geocentric EQJ position, AU.
local function geoMoon(tt)
  local lon, lat, r = moonEcliptic(tt)
  local x, y, z = r * cos(lat) * cos(lon), r * cos(lat) * sin(lon), r * sin(lat)
  local obl = meanObliquity(tt) * ASEC2RAD
  return applyInverse(precession(tt), x, y * cos(obl) - z * sin(obl), y * sin(obl) + z * cos(obl))
end

-- Brightness

local magnitudes = {
  mercury = { -0.60, 4.98, -4.88, 3.02 },
  venus = { -4.47, 1.03, 0.57, 0.13 },
  mars = { -1.52, 1.60 },
  jupiter = { -9.40, 0.50 },
  uranus = { -7.19, 0.25 },
  neptune = { -6.87 }
}

-- `phase` is the Sun-body-Earth angle in degrees; distances are in AU.
local function visualMagnitude(name, phase, sunDist, earthDist, gx, gy, gz, tt)
  if name == 'moon' then
    local p = rad(phase)
    return -12.717 + 1.49 * p + 0.0431 * p ^ 4 + 5 * log10(sunDist * earthDist / (385000.6 / KM_PER_AU))
  elseif name == 'saturn' then
    -- The rings contribute a lot, depending on how far they tilt towards us.
    local obl = meanObliquity(tt) * ASEC2RAD
    local ex, ey, ez = apply(precession(tt), gx, gy, gz)
    ey, ez = ey * cos(obl) + ez * sin(obl), ez * cos(obl) - ey * sin(obl)
    local lat, lon = asin(ez / length(ex, ey, ez)), math.atan2(ey, ex)
    local ir, nr = rad(28.06), rad(169.51 + 3.82e-5 * tt)
    local tilt = abs(sin(lat) * cos(ir) - cos(lat) * sin(ir) * sin(lon - nr))
    return -9 + 0.044 * phase + tilt * (-2.6 + 1.2 * tilt) + 5 * log10(sunDist * earthDist)
  end
  local c = magnitudes[name]
  if name == 'venus' and phase >= 163.6 then c = { 0.98, -1.02 } end
  local x = phase / 100
  return c[1] + x * ((c[2] or 0) + x * ((c[3] or 0) + x * (c[4] or 0))) + 5 * log10(sunDist * earthDist)
end

-- Refraction

-- Degrees by which the atmosphere lifts an object at true altitude `alt` (degrees).
-- The star shader has a copy of this formula: keep them in sync.
function M.refraction(alt)
  local h = math.max(alt, -1)
  local lift = 1.02 / math.tan(rad(h + 10.3 / (h + 5.11))) / 60
  if alt < -1 then lift = lift * (alt + 90) / 89 end
  return lift
end

-- Apply refraction to a unit vector in the horizon frame.
function M.refract(x, y, z)
  local alt = deg(asin(math.max(-1, math.min(1, y))))
  local flat = sqrt(x * x + z * z)
  if flat < 1e-9 then return x, y, z end
  local lifted = rad(alt + M.refraction(alt))
  local k = cos(lifted) / flat
  return x * k, sin(lifted), z * k
end

-- Public interface

-- Rotation matrix from EQJ to the true equator and equinox of date.
function M.toDate(ut)
  return (orientation(ut, time.toTT(ut)))
end

-- Rotation matrix from EQJ to the horizon frame for an observer (degrees, east positive).
-- Also returns the observer's geocentric EQJ position in AU.
function M.observe(ut, latitude, longitude)
  local tt = time.toTT(ut)
  local toDate, gast = orientation(ut, tt)
  local phi, theta = rad(latitude), rad(gast + longitude)
  local sp, cp, st, ct = sin(phi), cos(phi), sin(theta), cos(theta)

  local toHorizon = multiply({
    -st, ct, 0,             -- east
    cp * ct, cp * st, sp,   -- up
    sp * ct, sp * st, -cp   -- south
  }, toDate)

  local c = 1 / sqrt(cp * cp + (sp * EARTH_FLATTENING) ^ 2)
  local flat = EARTH_RADIUS_KM * c * cp / KM_PER_AU
  local up = EARTH_RADIUS_KM * c * EARTH_FLATTENING ^ 2 * sp / KM_PER_AU
  return toHorizon, { applyInverse(toDate, flat * ct, flat * st, up) }
end

-- Apparent positions of all bodies for an observer. Returns a list of
--   { name, x, y, z,     refracted unit vector in the horizon frame
--     altitude, azimuth, refracted altitude and azimuth (from north through east), degrees
--     distance,          AU from the observer
--     magnitude, phase,  visual magnitude and phase angle in degrees
--     sun = { x, y, z }  direction from the body to the Sun, horizon frame (not for the Sun) }
-- followed by the EQJ to horizon matrix.
function M.bodies(ut, latitude, longitude)
  local tt = time.toTT(ut)
  local matrix, observer = M.observe(ut, latitude, longitude)
  local ex, ey, ez = helio('earth', tt)
  local list = {}

  -- g: apparent geocentric position. h: heliocentric position. geo: geometric geocentric position.
  local function add(name, gx, gy, gz, hx, hy, hz, geox, geoy, geoz)
    local x, y, z = apply(matrix, gx - observer[1], gy - observer[2], gz - observer[3])
    local distance = length(x, y, z)
    local body = { name = name, distance = distance }
    body.x, body.y, body.z = M.refract(x / distance, y / distance, z / distance)
    body.altitude = deg(asin(body.y))
    body.azimuth = deg(math.atan2(body.x, -body.z)) % 360

    if name == 'sun' then
      body.magnitude, body.phase = -26.74, 0
    else
      local sunDist, earthDist = length(hx, hy, hz), length(geox, geoy, geoz)
      local c = (hx * geox + hy * geoy + hz * geoz) / (sunDist * earthDist)
      body.phase = deg(acos(math.max(-1, math.min(1, c))))
      body.magnitude = visualMagnitude(name, body.phase, sunDist, earthDist, geox, geoy, geoz, tt)
      body.sun = { apply(matrix, -hx / sunDist, -hy / sunDist, -hz / sunDist) }
    end
    list[#list + 1] = body
    list[name] = body
  end

  -- Light left the body `delay` days ago. Using the Earth's position at that same moment
  -- accounts for aberration as well as light travel time.
  local delay = length(ex, ey, ez) / C_AUDAY
  local bx, by, bz = helio('earth', tt - delay)
  add('sun', -bx, -by, -bz)

  local mx, my, mz = geoMoon(tt)
  add('moon', mx, my, mz, ex + mx, ey + my, ez + mz, mx, my, mz)

  for _, name in ipairs(M.planets) do
    local hx, hy, hz = helio(name, tt)
    local px, py, pz = hx - ex, hy - ey, hz - ez
    delay = length(px, py, pz) / C_AUDAY
    local ax, ay, az = helio(name, tt - delay)
    bx, by, bz = helio('earth', tt - delay)
    add(name, ax - bx, ay - by, az - bz, hx, hy, hz, px, py, pz)
  end

  return list, matrix
end

return M
