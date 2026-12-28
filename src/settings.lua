-- What the user can change, apart from time (see clock.lua).

local locations = require 'src.astro.locations'

local M = {
  place = 1,             -- index into locations
  limit = 5.5,           -- magnitude of the faintest visible star: lower means brighter surroundings
  heading = 0,           -- how far the sky is turned about the vertical, radians
  figures = 'all',       -- constellation figures: 'all', 'pointed' (only where pointing) or 'off'
  deepsky = true,        -- markers for nebulae, clusters and galaxies
  labels = true,         -- names of everything
  seeThroughGround = false,
  panel = true
}

M.LIMIT_MIN, M.LIMIT_MAX = 2, 6.5

function M.location()
  return locations[M.place]
end

function M.nextLocation()
  M.place = M.place % #locations + 1
end

local nextFigures = { all = 'pointed', pointed = 'off', off = 'all' }

function M.cycleFigures()
  M.figures = nextFigures[M.figures]
end

function M.changeLimit(amount)
  M.limit = math.max(M.LIMIT_MIN, math.min(M.LIMIT_MAX, M.limit + amount))
end

-- How bright the surroundings are, from 0 (dark site) to 1 (city centre).
function M.glow()
  return (M.LIMIT_MAX - M.limit) / (M.LIMIT_MAX - M.LIMIT_MIN)
end

function M.surroundings()
  if M.limit >= 6.25 then return 'dark site' end
  if M.limit >= 5.25 then return 'countryside' end
  if M.limit >= 4.25 then return 'suburbs' end
  if M.limit >= 3.25 then return 'city' end
  return 'city centre'
end

return M
