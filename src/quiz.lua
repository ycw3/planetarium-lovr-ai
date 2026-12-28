-- A quiz about the sky. Pure logic: no LÖVR dependency.
--
-- "Find it" names something to point at. "Name it" shows something to name, with four choices.
-- Things that were missed come up again more often.

local catalog = require 'src.catalog'
local ephemeris = require 'src.astro.ephemeris'

local M = {
  active = false,
  mode = 'find',             -- or 'name'
  topic = 'main',            -- see topics
  asked = 0, right = 0, streak = 0,
  target = nil,              -- the current question: { kind, key, name, detail, constellation }
  choices = nil,             -- items to choose from, in 'name' mode
  answered = nil,            -- nil, 'right' or 'wrong'
  given = nil,               -- name of a wrong answer, if it has one
  hint = false
}

M.topics = {
  { 'main', 'Main constellations' }, { 'all', 'All constellations' },
  { 'stars', 'Bright stars' }, { 'objects', 'Planets and nebulae' }
}

local MAIN = {}
for code in ([[And Aql Aqr Ari Aur Boo CMa CMi Cap Car Cas Cen Cep Cet Cnc CrB Cru Cyg Del Dra Gem Her Hya Leo Lep
  Lib Lyr Oph Ori Peg Per Psc Sgr Sco Tau UMa UMi Vir]]):gmatch('%a+') do MAIN[code] = true end

local LOWEST = math.sin(math.rad(12)) -- ask only about things well above the horizon and the trees
local CLOSE = 2                       -- degrees from something that count as pointing at it
local STAR_LIMIT = 2                  -- magnitude of the faintest star to ask about
local DEEPSKY_LIMIT = 8.5

local missed = {} -- times each thing was missed, by id
local recent = {} -- ids of the last few questions

M.random = math.random -- replaced in tests

local function id(item) return item.kind .. ' ' .. item.key end

local function normalize(x, y, z)
  local n = math.sqrt(x * x + y * y + z * z)
  return x / n, y / n, z / n
end

-- Apparent direction of a star-coordinate vector in the horizon frame
local function toSky(sky, x, y, z)
  return ephemeris.refract(ephemeris.apply(sky.matrix, normalize(x, y, z)))
end

-- Where something is now, as a unit vector in the horizon frame
function M.direction(item, sky)
  if item.kind == 'constellation' then
    return toSky(sky, unpack(catalog.byCode[item.key].labels[1]))
  elseif item.kind == 'star' then
    return toSky(sky, catalog.position(item.key, sky.years))
  elseif item.kind == 'deepsky' then
    return toSky(sky, unpack(catalog.deepsky[item.key].position))
  end
  local body = sky.bodies[item.key]
  return body.x, body.y, body.z
end

local function angle(x1, y1, z1, x2, y2, z2)
  return math.deg(math.acos(math.max(-1, math.min(1, x1 * x2 + y1 * y2 + z1 * z2))))
end

local topicItems = {}

-- Everything a topic can ask about, wherever it is
local function items(topic)
  if topicItems[topic] then return topicItems[topic] end
  local list = {}
  if topic == 'main' or topic == 'all' then
    for _, c in ipairs(catalog.constellations) do
      if topic == 'all' or MAIN[c.code] then
        list[#list + 1] = { kind = 'constellation', key = c.code, name = c.name, detail = c.meaning ~= c.name and c.meaning or 'Constellation' }
      end
    end
  elseif topic == 'stars' then
    for i = 1, catalog.count do
      if catalog.magnitude[i] > STAR_LIMIT then break end
      local info = catalog.names[i]
      if info and info[1] then list[#list + 1] = { kind = 'star', key = i, name = info[1], detail = info[2] or 'Star' } end
    end
  else
    for _, name in ipairs(ephemeris.planets) do
      list[#list + 1] = { kind = 'body', key = name, name = name:gsub('^%l', string.upper), detail = 'Planet' }
    end
    for i, o in ipairs(catalog.deepsky) do
      if o.name and o.magnitude and o.magnitude <= DEEPSKY_LIMIT then
        list[#list + 1] = { kind = 'deepsky', key = i, name = o.name, detail = (o.kind:gsub('^%l', string.upper)) }
      end
    end
  end
  topicItems[topic] = list
  return list
end

local function constellationOf(item, sky)
  if item.kind == 'constellation' then return catalog.byCode[item.key] end
  local x, y, z = M.direction(item, sky)
  return catalog.constellationAt(ephemeris.applyInverse(sky.matrix, x, y, z))
end

-- Pick from a list, favouring things that were missed
local function pick(list)
  local total = 0
  for _, item in ipairs(list) do total = total + 1 + 3 * (missed[id(item)] or 0) end
  local at = M.random() * total
  for _, item in ipairs(list) do
    at = at - 1 - 3 * (missed[id(item)] or 0)
    if at <= 0 then return item end
  end
  return list[#list]
end

-- Ask the next question. fx, fy, fz is where the viewer is looking, in the horizon frame.
function M.next(sky, fx, fy, fz)
  M.answered, M.given, M.hint, M.choices = nil, nil, false, nil
  local up, near, fresh = {}, {}, {}
  for _, item in ipairs(items(M.topic)) do
    local x, y, z = M.direction(item, sky)
    if y > LOWEST then
      up[#up + 1] = item
      local new = true
      for _, old in ipairs(recent) do new = new and old ~= id(item) end
      if new then
        fresh[#fresh + 1] = item
        if angle(x, y, z, fx, fy, fz) < 50 then near[#near + 1] = item end
      end
    end
  end
  if #up == 0 then
    M.target = nil
    return
  end
  -- Something to name should be in view already, if possible
  local list = M.mode == 'name' and #near > 0 and near or #fresh > 0 and fresh or up
  M.target = pick(list)
  M.constellation = constellationOf(M.target, sky)

  recent[#recent + 1] = id(M.target)
  while #recent > math.min(5, #up - 1) do table.remove(recent, 1) end

  if M.mode == 'name' then
    -- Three wrong answers of the same kind, for planets and nebulae too
    local others = {}
    for _, item in ipairs(items(M.topic)) do
      if item.kind == M.target.kind and item.key ~= M.target.key then others[#others + 1] = item end
    end
    M.choices = { M.target }
    while #M.choices < 4 and #others > 0 do
      M.choices[#M.choices + 1] = table.remove(others, math.floor(M.random() * #others) + 1)
    end
    for i = #M.choices, 2, -1 do
      local j = math.floor(M.random() * i) + 1
      M.choices[i], M.choices[j] = M.choices[j], M.choices[i]
    end
  end
end

function M.start(sky, fx, fy, fz)
  M.active = true
  M.asked, M.right, M.streak = 0, 0, 0
  recent = {}
  M.next(sky, fx, fy, fz)
end

function M.stop()
  M.active, M.target, M.choices, M.answered = false, nil, nil, nil
end

local function record(correct, given)
  M.asked = M.asked + 1
  M.answered = correct and 'right' or 'wrong'
  M.given = given
  local key = id(M.target)
  if correct then
    M.right, M.streak = M.right + 1, M.streak + 1
    missed[key] = math.max(0, (missed[key] or 0) - 1)
  else
    M.streak = 0
    missed[key] = (missed[key] or 0) + 1
  end
end

-- Answer a "find it" question by pointing in direction px, py, pz. `constellation` and `found` are
-- what is there (see identify.lua).
function M.answer(sky, px, py, pz, constellation, found)
  if not M.target or M.answered then return end
  local x, y, z = M.direction(M.target, sky)
  if M.target.kind ~= 'constellation' then
    local correct = angle(x, y, z, px, py, pz) < CLOSE or found and found.kind == M.target.kind and found.key == M.target.key
    record(correct or false, found and found.title)
    return
  end
  -- Figures reach a little over the official borders, so being at one of its stars counts too
  local correct = constellation and constellation.code == M.target.key
  for _, line in ipairs(catalog.byCode[M.target.key].lines) do
    for _, star in ipairs(line) do
      correct = correct or angle(px, py, pz, toSky(sky, catalog.position(star, sky.years))) < CLOSE
    end
  end
  record(correct or false, constellation and constellation.name)
end

-- Answer a "name it" question with one of the choices
function M.choose(i)
  if not M.choices or M.answered or not M.choices[i] then return end
  record(M.choices[i] == M.target, M.choices[i].name)
end

-- What may be shown on the sky without giving the answer away. Same fields as `show` in main.lua.
function M.show()
  if M.answered then return { figures = 'pointed', labels = true, deepsky = true, art = 'pointed', constellation = M.constellation } end
  local objects = M.topic == 'objects'
  if M.mode == 'name' then
    local isFigure = M.target and M.target.kind == 'constellation'
    return { figures = isFigure and 'pointed' or 'off', labels = false, deepsky = objects, art = 'off', constellation = isFigure and M.constellation or nil }
  end
  if not M.hint then return { figures = 'off', labels = false, deepsky = objects, art = 'off' } end
  -- The hint is every figure for a constellation, or the constellation something is in
  if M.target and M.target.kind == 'constellation' then return { figures = 'all', labels = false, deepsky = false, art = 'off' } end
  return { figures = 'pointed', labels = false, deepsky = objects, art = 'pointed', constellation = M.constellation }
end

return M
