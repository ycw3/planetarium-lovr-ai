-- What the user can change, apart from time (see clock.lua), and saving it between sessions.

local locations = require 'src.astro.locations'

local M = {
  limit = 5.5,           -- magnitude of the faintest visible star: lower means brighter surroundings
  heading = 0,           -- how far the sky is turned about the vertical, radians
  figures = 'all',       -- constellation figures: 'all', 'pointed' (only where pointing) or 'off'
  deepsky = true,        -- markers for nebulae, clusters and galaxies
  labels = true,         -- names of everything
  art = 'pointed',       -- drawings of the constellations: 'all', 'pointed' or 'off'
  trees = true,
  volume = .5,           -- of the night sounds, 0 to 1
  seeThroughGround = false,
  daylight = false,      -- let the Sun light the sky and hide stars; otherwise it is always night
  panel = true
}

M.LIMIT_MIN, M.LIMIT_MAX = 2, 6.5

local FILE = 'settings.txt'

-- Location

local place = locations[1]

function M.location()
  return place
end

function M.setLocation(location)
  place = location
end

function M.nextLocation()
  for i, location in ipairs(locations) do
    if location == place then
      place = locations[i % #locations + 1]
      return
    end
  end
  place = locations[1]
end

function M.describeLatitude(value)
  return ('%.1f° %s'):format(math.abs(value), value < 0 and 'S' or 'N')
end

function M.describeLongitude(value)
  return ('%.1f° %s'):format(math.abs(value), value < 0 and 'W' or 'E')
end

-- Observe from anywhere, to the nearest tenth of a degree. Uses the time zone the longitude
-- suggests, since real borders are not known.
function M.setCoordinates(latitude, longitude)
  local function tenth(x) return math.floor(x * 10 + .5) / 10 end
  latitude = tenth(math.max(-90, math.min(90, latitude)))
  longitude = (tenth(longitude) + 180) % 360 - 180
  longitude = tenth(longitude)
  place = {
    name = M.describeLatitude(latitude) .. ', ' .. M.describeLongitude(longitude),
    latitude = latitude,
    longitude = longitude,
    offset = math.floor(longitude / 15 + .5),
    custom = true
  }
end

-- Sky

local nextFigures = { all = 'pointed', pointed = 'off', off = 'all' }

function M.cycleFigures()
  M.figures = nextFigures[M.figures]
end

function M.changeLimit(amount)
  M.limit = math.max(M.LIMIT_MIN, math.min(M.LIMIT_MAX, M.limit + amount))
end

-- How bright the surroundings are, from 0 (dark site) to 1 (city center).
function M.glow()
  return (M.LIMIT_MAX - M.limit) / (M.LIMIT_MAX - M.LIMIT_MIN)
end

function M.surroundings()
  if M.limit >= 6.25 then return 'dark site' end
  if M.limit >= 5.25 then return 'countryside' end
  if M.limit >= 4.25 then return 'suburbs' end
  if M.limit >= 3.25 then return 'city' end
  return 'city center'
end

-- Saving. The file has a `name = value` line for each setting. The heading is left out because the
-- headset may face another way next time, and the panel because a hidden one is easy to forget.

local flags = { 'deepsky', 'labels', 'seeThroughGround', 'daylight', 'trees' }

function M.serialize()
  local lines = { ('limit = %.2f'):format(M.limit), ('volume = %.2f'):format(M.volume), 'figures = ' .. M.figures, 'art = ' .. M.art }
  for _, name in ipairs(flags) do lines[#lines + 1] = name .. ' = ' .. tostring(M[name]) end
  if place.custom then
    lines[#lines + 1] = ('latitude = %.1f'):format(place.latitude)
    lines[#lines + 1] = ('longitude = %.1f'):format(place.longitude)
  else
    lines[#lines + 1] = 'location = ' .. place.name
  end
  return table.concat(lines, '\n') .. '\n'
end

-- Apply saved settings, ignoring anything missing or invalid
function M.parse(text)
  local values = {}
  for name, value in text:gmatch('(%w+) = ([^\r\n]+)') do values[name] = value end

  local limit = tonumber(values.limit)
  if limit and limit == limit then M.limit = math.max(M.LIMIT_MIN, math.min(M.LIMIT_MAX, limit)) end
  local volume = tonumber(values.volume)
  if volume and volume == volume then M.volume = math.max(0, math.min(1, volume)) end
  if nextFigures[values.figures] then M.figures = values.figures end
  if nextFigures[values.art] then M.art = values.art end
  for _, name in ipairs(flags) do
    if values[name] == 'true' or values[name] == 'false' then M[name] = values[name] == 'true' end
  end
  for _, location in ipairs(locations) do
    if location.name == values.location then place = location end
  end
  local latitude, longitude = tonumber(values.latitude), tonumber(values.longitude)
  if latitude and longitude and math.abs(latitude) <= 90 and math.abs(longitude) <= 180 then
    M.setCoordinates(latitude, longitude)
  end
end

local saved, previous

function M.load()
  local text = lovr.filesystem.isFile(FILE) and lovr.filesystem.read(FILE)
  if text then M.parse(text) end
  saved = M.serialize()
  previous = saved
end

function M.save()
  local text = M.serialize()
  if text == saved then return end
  local ok, message = lovr.filesystem.write(FILE, text)
  if not ok then print('Could not save settings: ' .. tostring(message)) end
  saved = text -- even after a failure, so as not to retry every second
end

local wait = 0

-- Save once the settings have stopped changing. The Quest may close the app without warning, so
-- this does not wait until the end.
function M.autosave(dt)
  wait = wait + dt
  if wait < 1 then return end
  wait = 0
  local text = M.serialize()
  if text == previous then M.save() end
  previous = text
end

return M
