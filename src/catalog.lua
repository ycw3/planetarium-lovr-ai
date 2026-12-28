-- Constellations, stars and deep-sky objects, loaded once from data/. No LÖVR dependency:
-- the caller supplies the raw star data.

local boundaries = require 'src.astro.boundaries'
local ephemeris = require 'src.astro.ephemeris'
local source = require 'data.catalog'

local M = {
  constellations = source.constellations,
  deepsky = source.deepsky,
  names = source.stars, -- by star index: { name, designation, distance in light years }
  byCode = {},          -- constellations by three-letter code
  figure = {},          -- star index to true, for stars in constellation figures
  count = 0
}

for i, constellation in ipairs(M.constellations) do
  constellation.index = i
  M.byCode[constellation.code] = constellation
  for _, line in ipairs(constellation.lines) do
    for _, star in ipairs(line) do M.figure[star] = true end
  end
end

-- Star data as parallel arrays, from brightest to faintest: x, y, z, magnitude and proper motion.
local x, y, z, magnitude, mx, my, mz = {}, {}, {}, {}, {}, {}, {}
M.magnitude = magnitude

-- `floats(i)` returns the first seven floats of star i (see tools/build_catalog.py for the layout).
function M.load(count, floats)
  M.count = count
  for i = 1, count do
    x[i], y[i], z[i], magnitude[i], mx[i], my[i], mz[i] = floats(i)
  end
  -- Figures without a chosen place for their name get it in the middle of their stars
  for _, c in ipairs(M.constellations) do
    if #c.labels == 0 then
      local sx, sy, sz, seen = 0, 0, 0, {}
      for _, line in ipairs(c.lines) do
        for _, i in ipairs(line) do
          if not seen[i] then
            seen[i] = true
            sx, sy, sz = sx + x[i], sy + y[i], sz + z[i]
          end
        end
      end
      local n = math.sqrt(sx * sx + sy * sy + sz * sz)
      c.labels[1] = { sx / n, sy / n, sz / n }
    end
  end
end

-- Position (not normalized) of a star in the EQJ frame, `years` after 2000.
function M.position(i, years)
  return x[i] + mx[i] * years, y[i] + my[i] * years, z[i] + mz[i] * years
end

function M.motion(i)
  return mx[i], my[i], mz[i]
end

-- The IAU drew the constellation boundaries along lines of right ascension and declination for 1875.
local to1875 = ephemeris.toDate(-45655.74141261017)

-- The constellation containing a direction in the EQJ frame.
function M.constellationAt(px, py, pz)
  px, py, pz = ephemeris.apply(to1875, px, py, pz)
  local n = math.sqrt(px * px + py * py + pz * pz)
  local ra = math.deg(math.atan2(py, px)) % 360 * 24
  local dec = math.deg(math.asin(math.max(-1, math.min(1, pz / n)))) * 24
  for _, b in ipairs(boundaries) do
    if b[4] <= dec and b[2] <= ra and ra < b[3] then return M.byCode[b[1]] end
  end
end

return M
