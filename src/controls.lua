-- Keyboard (desktop) and Touch controllers (Quest).
--
-- The desktop simulator already uses the mouse, WASD, QE, arrows, shift and ctrl.

local clock = require 'src.clock'
local settings = require 'src.settings'

local M = {}

local function toggle(name)
  return function() settings[name] = not settings[name] end
end

-- Actions that repeat while the key is held
local held = {
  ['['] = function() clock.shift(-1 / 24) end,
  [']'] = function() clock.shift(1 / 24) end,
  [';'] = function() clock.adjust('day', -1, settings.location()) end,
  ['\''] = function() clock.adjust('day', 1, settings.location()) end,
  ['-'] = function() settings.changeLimit(-.1) end,
  ['='] = function() settings.changeLimit(.1) end,
  z = function() settings.heading = settings.heading + math.rad(2) end,
  x = function() settings.heading = settings.heading - math.rad(2) end
}

local pressed = {
  space = clock.togglePause,
  n = clock.now,
  [','] = function() clock.changeSpeed(-1) end,
  ['.'] = function() clock.changeSpeed(1) end,
  l = settings.nextLocation,
  c = settings.cycleFigures,
  m = toggle 'deepsky',
  t = toggle 'labels',
  g = toggle 'seeThroughGround',
  h = toggle 'panel'
}

local buttons = {
  { 'hand/right', 'a', clock.togglePause },
  { 'hand/right', 'b', clock.now },
  { 'hand/right', 'thumbstick', clock.cycleSpeed },
  { 'hand/left', 'x', settings.cycleFigures },
  { 'hand/left', 'y', toggle 'seeThroughGround' },
  { 'hand/left', 'grip', settings.nextLocation },
  { 'hand/left', 'trigger', toggle 'deepsky' },
  { 'hand/left', 'thumbstick', toggle 'labels' }
}

function M.keypressed(key, isRepeat)
  if held[key] then
    held[key]()
  elseif pressed[key] and not isRepeat then
    pressed[key]()
  end
end

-- Thumbstick position with a dead zone, keeping only the dominant axis so that a slightly
-- diagonal push does one thing.
local function stick(hand)
  local x, y = lovr.headset.getAxis(hand, 'thumbstick')
  x, y = x or 0, y or 0
  if math.abs(x) > math.abs(y) then y = 0 else x = 0 end
  local function curve(v)
    local a = math.max(0, math.abs(v) - .15) / .85
    return (v < 0 and -1 or 1) * a * a
  end
  return curve(x), curve(y)
end

-- Whether the button for pressing things on the panel is held
function M.isSelecting(hand)
  if not lovr.headset.isActive() then return lovr.system.isMouseDown(1) end
  return hand ~= nil and lovr.headset.isDown(hand, 'trigger') or false
end

local pressedFor, pressedFacing = nil, nil

-- Whether the viewer clicked, for answering the quiz. With the mouse, a press that turns the view is
-- a drag instead, so this has to wait for the button to be released.
function M.clicked(dt, hand)
  if lovr.headset.isActive() then return hand ~= nil and lovr.headset.wasPressed(hand, 'trigger') end
  local facing = vector(lovr.headset.getDirection('head'))
  if lovr.system.isMouseDown(1) then
    pressedFor = (pressedFor or 0) + dt
    pressedFacing = pressedFacing or facing
    return false
  end
  local clicked = pressedFor and pressedFor < .5 and (facing - pressedFacing):length() < .01 or false
  pressedFor, pressedFacing = nil, nil
  return clicked
end

local dayReady = true

-- Whether the right grip is held, and how far the right stick is pushed forward, for moving the panel
function M.getGrip()
  if not lovr.headset.isActive() then return false, 0 end
  return lovr.headset.isDown('hand/right', 'grip') or false, (select(2, stick('hand/right')))
end

-- `hand` is the one that points, whose trigger is for the panel (see panel.lua). `isGrabbing` is
-- whether the right hand is moving the panel, which gives its stick another job.
function M.update(dt, hand, isGrabbing)
  -- The desktop simulator presses the left trigger on a right click, so it has no buttons here
  if lovr.headset.isActive() then
    for _, b in ipairs(buttons) do
      if lovr.headset.wasPressed(b[1], b[2]) and not (b[1] == hand and b[2] == 'trigger') then b[3]() end
    end
  end

  local x, y = stick('hand/left')
  if x ~= 0 then settings.heading = settings.heading - x * math.rad(60) * dt end
  if y ~= 0 then settings.changeLimit(y * 2 * dt) end

  if isGrabbing then return end
  x, y = stick('hand/right')
  if x ~= 0 then clock.shift(x * 3 / 24 * dt) end
  -- One day per flick
  if math.abs(y) > .5 and dayReady then
    clock.adjust('day', y > 0 and 1 or -1, settings.location())
    dayReady = false
  elseif math.abs(y) < .2 then
    dayReady = true
  end
end

return M
