-- The quiz on the sky: asks, takes answers from the pointer and shows the result. See quiz.lua for
-- the questions themselves.

local card = require 'src.sky.card'
local catalog = require 'src.catalog'
local ephemeris = require 'src.astro.ephemeris'
local pointer = require 'src.pointer'
local quiz = require 'src.quiz'
local settings = require 'src.settings'

local M = {}

local aim, forward   -- where the viewer points and looks, in the horizon frame
local target         -- where the thing asked about is
local below = 1.5    -- degrees from it to the card
local hovered        -- choice being pointed at
local answeredAt     -- where the viewer pointed when answering

-- How far a constellation's figure reaches from its middle, in degrees
local function getRadius(item)
  if item.kind ~= 'constellation' then return .8 end
  local c = catalog.byCode[item.key]
  local m, radius = c.labels[1], 0
  for _, line in ipairs(c.lines) do
    for _, star in ipairs(line) do
      local x, y, z = catalog.position(star, 0)
      radius = math.max(radius, math.deg(math.acos(math.max(-1, math.min(1, x * m[1] + y * m[2] + z * m[3])))))
    end
  end
  return math.min(radius, 14)
end

local function toSky(direction)
  return quaternion(-settings.heading, 0, 1, 0) * direction
end

-- `ray` is where the viewer points (see pointer.lua), or nil when that is at the panel.
function M.update(sky, ray)
  forward = toSky(vector(lovr.headset.getDirection('head')))
  aim = ray and toSky(ray.direction)

  -- Requests from the panel, which does not know about the sky
  if quiz.request == 'start' then quiz.start(sky, forward.x, forward.y, forward.z)
  elseif quiz.request == 'next' then quiz.next(sky, forward.x, forward.y, forward.z)
  elseif quiz.request == 'stop' then quiz.stop() end
  quiz.request = nil

  target, hovered = nil, nil
  if not quiz.active or not quiz.target then return end
  target = vector(quiz.direction(quiz.target, sky))
  below = getRadius(quiz.target) + .8
  if quiz.choices and not quiz.answered and aim then hovered = card.choiceAt(target, below, #quiz.choices, aim) end
end

-- The trigger or mouse was clicked while pointing away from the panel
function M.click(sky)
  if not quiz.active or not aim then return end
  if quiz.answered or not quiz.target then
    quiz.next(sky, forward.x, forward.y, forward.z)
  elseif quiz.choices then
    if hovered then quiz.choose(hovered) end
  elseif aim.y > -.02 or settings.seeThroughGround then
    answeredAt = aim
    quiz.answer(sky, aim.x, aim.y, aim.z, pointer.constellation, pointer.found)
  end
end

function M.draw(pass)
  if not quiz.active then return end
  local press = lovr.headset.isActive() and 'Pull the trigger' or 'Click'
  if not target then
    if aim then card.draw(pass, aim, 1, 'Nothing to ask about', { 'Try another time, place or topic' }) end
    return
  end

  if quiz.answered then
    local item = quiz.target
    card.ring(pass, target, item.kind == 'constellation' and 1 or .8, 1, .85, .45)
    local title = quiz.answered == 'right' and 'Correct!' or 'Not quite'
    local lines = { item.name .. ': ' .. item.detail:gsub('^%u', string.lower) }
    if quiz.answered == 'wrong' and quiz.given then table.insert(lines, 1, (quiz.choices and 'You chose ' or 'That is ') .. quiz.given) end
    lines[#lines + 1] = press .. ' for the next one'
    if quiz.choices then
      card.draw(pass, target, below, title, lines)
    else
      if quiz.answered == 'wrong' then card.dots(pass, answeredAt, target) end
      card.draw(pass, answeredAt, 1.6, title, lines)
    end
  elseif quiz.choices then
    if forward:dot(target) < math.cos(math.rad(32)) then card.dots(pass, forward, target) end
    if quiz.target.kind ~= 'constellation' then card.ring(pass, target, .8) end
    local names = {}
    for i, item in ipairs(quiz.choices) do names[i] = item.name end
    card.draw(pass, target, below, 'What is this?', names, true, hovered)
    if aim then card.ring(pass, aim, .3) end
  elseif aim then
    card.ring(pass, aim, .5)
    card.draw(pass, aim, 1.1, 'Find ' .. quiz.target.name, { quiz.target.detail, press .. ' when you are on it' })
  end
end

return M
