-- Time scales, calendar dates and civil time zones. Pure Lua: no LÖVR dependency.
--
-- `ut` is days since 2000-01-01 12:00 UTC. Calendar dates are proleptic Gregorian,
-- so dates before October 1582 differ from the Julian calendar used at the time.

local M = {}

local floor = math.floor
local UNIX_EPOCH = -10957.5 -- 1970-01-01 00:00 UTC as `ut`

-- Days from 2000-01-01 to a calendar date.
local function dayNumber(year, month, day)
  if month <= 2 then year, month = year - 1, month + 12 end
  local era = floor(year / 400)
  local yoe = year - era * 400
  local doy = floor((153 * (month - 3) + 2) / 5) + day - 1
  return era * 146097 + yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy - 730425
end

function M.fromCalendar(year, month, day, hour, minute, second)
  return dayNumber(year, month, day) - 0.5 + ((hour or 0) + ((minute or 0) + (second or 0) / 60) / 60) / 24
end

-- Inverse of fromCalendar, to the nearest second. `weekday` is 1 for Sunday, like os.date.
function M.toCalendar(ut)
  local seconds = floor((ut + 0.5) * 86400 + 0.5)
  local days = floor(seconds / 86400)
  seconds = seconds - days * 86400

  local z = days + 730425
  local era = floor(z / 146097)
  local doe = z - era * 146097
  local yoe = floor((doe - floor(doe / 1460) + floor(doe / 36524) - floor(doe / 146096)) / 365)
  local doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
  local mp = floor((5 * doy + 2) / 153)
  local month = mp < 10 and mp + 3 or mp - 9
  return {
    year = yoe + era * 400 + (month <= 2 and 1 or 0),
    month = month,
    day = doy - floor((153 * mp + 2) / 5) + 1,
    hour = floor(seconds / 3600),
    minute = floor(seconds / 60) % 60,
    second = seconds % 60,
    weekday = (days + 6) % 7 + 1
  }
end

function M.daysInMonth(year, month)
  if month == 12 then return 31 end
  return dayNumber(year, month + 1, 1) - dayNumber(year, month, 1)
end

function M.now()
  return os.time() / 86400 + UNIX_EPOCH
end

-- Terrestrial Time runs ahead of UTC by "delta T", which grows irregularly as the Earth's
-- rotation slows. Polynomials by Espenak and Meeus, in seconds.
local function deltaT(ut)
  local y = 2000 + (ut - 14) / 365.24217
  local function poly(u, ...)
    local sum = 0
    for i = select('#', ...), 1, -1 do sum = sum * u + (select(i, ...)) end
    return sum
  end
  if y < -500 then return -20 + 32 * ((y - 1820) / 100) ^ 2 end
  if y < 500 then return poly(y / 100, 10583.6, -1014.41, 33.78311, -5.952053, -0.1798452, 0.022174192, 0.0090316521) end
  if y < 1600 then return poly((y - 1000) / 100, 1574.2, -556.01, 71.23472, 0.319781, -0.8503463, -0.005050998, 0.0083572073) end
  if y < 1700 then return poly(y - 1600, 120, -0.9808, -0.01532, 1 / 7129) end
  if y < 1800 then return poly(y - 1700, 8.83, 0.1603, -0.0059285, 0.00013336, -1 / 1174000) end
  if y < 1860 then return poly(y - 1800, 13.72, -0.332447, 0.0068612, 0.0041116, -0.00037436, 0.0000121272, -0.0000001699, 0.000000000875) end
  if y < 1900 then return poly(y - 1860, 7.62, 0.5737, -0.251754, 0.01680668, -0.0004473624, 1 / 233174) end
  if y < 1920 then return poly(y - 1900, -2.79, 1.494119, -0.0598939, 0.0061966, -0.000197) end
  if y < 1941 then return poly(y - 1920, 21.20, 0.84493, -0.076100, 0.0020936) end
  if y < 1961 then return poly(y - 1950, 29.07, 0.407, -1 / 233, 1 / 2547) end
  if y < 1986 then return poly(y - 1975, 45.45, 1.067, -1 / 260, -1 / 718) end
  if y < 2005 then return poly(y - 2000, 63.86, 0.3345, -0.060374, 0.0017275, 0.000651814, 0.00002373599) end
  if y < 2050 then return poly(y - 2000, 62.92, 0.32217, 0.005589) end
  if y < 2150 then return -20 + 32 * ((y - 1820) / 100) ^ 2 - 0.5628 * (2150 - y) end
  return -20 + 32 * ((y - 1820) / 100) ^ 2
end

function M.toTT(ut)
  return ut + deltaT(ut) / 86400
end

-- Daylight saving

-- `ut` at 00:00 on the nth Sunday of a month (n = -1 for the last one).
local function sunday(year, month, n)
  local first = dayNumber(year, month, 1)
  local date = first + (1 - first % 7) % 7 -- 2000-01-01 was a Saturday, so Sundays are 1 mod 7
  if n > 0 then return date + 7 * (n - 1) - 0.5 end
  local nextMonth = month == 12 and dayNumber(year + 1, 1, 1) or dayNumber(year, month + 1, 1)
  while date + 7 < nextMonth do date = date + 7 end
  return date - 0.5
end

-- `since` is the first year the current dates applied. `span` returns the start and end of
-- daylight time as `ut`, given the year and the zone's standard offset in days.
local rules = {
  us = { since = 2007, span = function(y, offset) return sunday(y, 3, 2) + 2 / 24 - offset, sunday(y, 11, 1) + 1 / 24 - offset end },
  eu = { since = 1996, span = function(y) return sunday(y, 3, -1) + 1 / 24, sunday(y, 10, -1) + 1 / 24 end },
  au = { since = 2008, span = function(y, offset) return sunday(y, 10, 1) + 2 / 24 - offset, sunday(y, 4, 1) + 2 / 24 - offset end },
  nz = { since = 2008, span = function(y, offset) return sunday(y, 9, -1) + 2 / 24 - offset, sunday(y, 4, 1) + 2 / 24 - offset end }
}

-- Hours to add to UTC to get civil time at a location { offset = hours, dst = rule name or nil }.
-- Years before a rule's `since` use standard time all year.
function M.offset(ut, zone)
  local rule = rules[zone.dst]
  if not rule then return zone.offset end
  local year = M.toCalendar(ut + zone.offset / 24).year
  if year < rule.since then return zone.offset end
  local start, stop = rule.span(year, zone.offset / 24)
  local dst
  if start < stop then
    dst = ut >= start and ut < stop
  else -- southern hemisphere: summer spans the new year
    dst = ut >= start or ut < stop
  end
  return zone.offset + (dst and 1 or 0)
end

return M
