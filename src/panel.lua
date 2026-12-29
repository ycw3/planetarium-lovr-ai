-- The floating control panel: where it is, pointing at it and drawing it. See menu.lua for what is
-- on it.

local menu = require 'src.menu'
local settings = require 'src.settings'

local M = {}

local DISTANCE, DROP = 1.35, .78 -- metres in front of and below the eyes
local CLICK = .25 -- seconds: a shorter press of the grip hides or shows the panel, a longer one moves it
local NEAREST, FURTHEST = .4, 4 -- metres
local REPEAT_DELAY, REPEAT_INTERVAL = .4, .09 -- seconds, for buttons held down

local anchor, angle -- the panel is placed relative to this point and direction
local following = false
local center, orientation
local moved = false     -- put somewhere by hand, where it stays until it is hidden
local grip              -- while the grip is held: { time, offset, shown }, with offset once it moves the panel

local widgets, texts = {}, {}
local cursor        -- { x, y } on the panel, or nil when not pointing at it
local hovered       -- widget under the cursor
local held          -- id of the widget being pressed, or false for a press on the panel's background
local heldFor, nextRepeat = 0, 0
local dragging = false -- a press that started on the sky, which must not press buttons it passes over

-- Yaw of the head, 0 facing -z
local function headYaw()
  local x, _, z = lovr.headset.getDirection('head')
  return math.atan2(-x, -z)
end

-- Follow the viewer, but only once they turn or move well away, so that the panel stays still
-- while they look at it. It never moves while being pointed at.
local function place(dt)
  local head, yaw = vector(lovr.headset.getPosition('head')), headYaw()
  if not anchor then anchor, angle = head, yaw end
  local turn = (yaw - angle + math.pi) % (2 * math.pi) - math.pi
  local distance = (head - anchor):length()
  if math.abs(turn) > math.rad(50) or distance > .35 then following = true end
  if math.abs(turn) < math.rad(3) and distance < .03 then following = false end
  if following and not cursor then
    local step = 1 - math.exp(-5 * dt)
    angle = angle + turn * step
    anchor = anchor + (head - anchor) * step
  end
  local facing = quaternion(angle, 0, 1, 0)
  center = anchor + facing * vector(0, -DROP, -DISTANCE)
  orientation = facing * quaternion(-math.atan2(DROP, DISTANCE), 1, 0, 0)
end

local function buzz(hand, strength, duration)
  if lovr.headset.isActive() then lovr.headset.vibrate(hand, strength, duration) end
end

-- The grip of the hand at `ray` hides the panel, or shows it in front of the viewer. Holding it moves
-- the panel along with the hand, and `push` from -1 to 1 brings it closer or further away.
function M.updateGrip(dt, ray, down, push)
  if not ray or not down then
    if grip and ray and not grip.shown and grip.time < CLICK then settings.panel = false end
    grip = nil
    return
  end
  if not grip then
    grip = { time = 0, shown = not settings.panel }
    settings.panel = true
  end
  grip.time = grip.time + dt
  if grip.time < CLICK or not center then return end

  local rotation = quaternion.lookdir(ray.direction, ray.up)
  if not grip.offset then
    grip.offset = rotation:conjugate() * (center - ray.origin)
    moved = true
    buzz(ray.hand, .5, .02)
  end
  local distance = grip.offset:length()
  local wanted = math.max(NEAREST, math.min(FURTHEST, distance * (1 + push * 1.5 * dt)))
  grip.offset = grip.offset * (wanted / distance)
  center = ray.origin + rotation * grip.offset
  -- Face the viewer, level with the horizon
  orientation = quaternion.lookdir((center - vector(lovr.headset.getPosition('head'))):normalize(), vector(0, 1, 0))
end

-- Whether the panel is being moved
function M.isGrabbed()
  return grip ~= nil and grip.offset ~= nil
end

local function find(id)
  for _, widget in ipairs(widgets) do
    if widget.id == id then return widget end
  end
end

local function press(widget)
  if widget.set then
    widget.set(math.max(0, math.min(1, (cursor[1] - widget.x) / widget.w + .5)))
  else
    widget.action(heldFor)
  end
end

-- `ray` is where the viewer points: { origin, direction, hand }, or nil. `down` is whether the
-- trigger or mouse button is held.
function M.update(dt, ray, down)
  if not settings.panel then
    cursor, hovered, held = nil, nil, nil
    dragging = down
    anchor, moved = nil, false -- appear in front of the viewer next time
    return
  end
  if not moved then place(dt) end
  widgets, texts = menu.build(lovr.headset.isActive())

  local before = hovered and hovered.id
  cursor, hovered = nil, nil
  if ray and not M.isGrabbed() then
    local back = orientation:conjugate()
    local from, along = back * (ray.origin - center), back * ray.direction
    if along.z < -1e-3 and from.z > 0 then
      local t = -from.z / along.z
      local x, y = from.x + along.x * t, from.y + along.y * t
      if math.abs(x) <= menu.WIDTH / 2 and math.abs(y) <= menu.HEIGHT / 2 then
        cursor = { x, y, distance = t }
        hovered = menu.at(widgets, x, y)
      end
    end
  end
  if hovered and hovered.id ~= before then buzz(ray.hand, .15, .01) end

  if not down then
    held = nil
    dragging = false
  elseif held == nil and not dragging then
    if not cursor then
      dragging = true
    else
      held, heldFor, nextRepeat = hovered and hovered.id or false, 0, REPEAT_DELAY
      if hovered then
        press(hovered)
        buzz(ray.hand, .5, .02)
      end
    end
  elseif held then
    heldFor = heldFor + dt
    local widget = find(held)
    if widget and widget.set and cursor then
      press(widget)
    elseif widget and widget.held and hovered == widget and heldFor > nextRepeat then
      nextRepeat = nextRepeat + REPEAT_INTERVAL
      press(widget)
    end
  end

  -- Show the effect of a press right away
  if held then
    widgets, texts = menu.build(lovr.headset.isActive())
    hovered = hovered and find(hovered.id)
  end
end

-- Whether the viewer is pointing at the panel or moving it, instead of pointing at the sky
function M.isHovered()
  return cursor ~= nil or M.isGrabbed()
end

-- Whether a press now is for the panel, or for dragging the sky
function M.takesPress()
  return held ~= nil or cursor ~= nil and not dragging
end

-- How far away the pointed-at spot on the panel is
function M.getDistance()
  if M.isGrabbed() then return grip.offset:length() end
  return cursor and cursor.distance
end

local colors = { bright = { .90, .90, .95 }, normal = { .45, .50, .60 }, dim = { .34, .38, .47 } }

local function drawButton(pass, w)
  if w == hovered then
    pass:setColor(w.on and .13 or .085, w.on and .24 or .11, w.on and .48 or .17)
  elseif w.on then
    pass:setColor(.07, .14, .30)
  else
    pass:setColor(.034, .041, .063)
  end
  pass:roundrect(w.x, w.y, 0, w.w, w.h, 0, 0, 0, 1, 0, .014, 4)
  if w.on then pass:setColor(.95, .97, 1) else pass:setColor(.62, .67, .77) end
  pass:text(w.text, w.x, w.y, 0, w.size or .038)
end

local function drawSlider(pass, w)
  local left = w.x - w.w / 2
  pass:setColor(.022, .027, .042)
  pass:roundrect(w.x, w.y, 0, w.w, .02, 0, 0, 0, 1, 0, .01, 4)
  if w.value > .02 then
    pass:setColor(.10, .20, .42)
    pass:roundrect(left + w.w * w.value / 2, w.y, 0, w.w * w.value, .02, 0, 0, 0, 1, 0, .01, 4)
  end
  local bright = w == hovered or held == w.id
  pass:setColor(bright and .8 or .45, bright and .88 or .55, bright and 1 or .75)
  pass:circle(left + w.w * w.value, w.y, 0, .024)
end

function M.draw(pass)
  if not settings.panel or not center then return end
  pass:push()
  pass:translate(center)
  pass:rotate(orientation)

  pass:setColor(.004, .005, .009, .97)
  pass:roundrect(0, 0, 0, menu.WIDTH, menu.HEIGHT, 0, 0, 0, 1, 0, .03, 6)
  for _, w in ipairs(widgets) do
    if w.set then drawSlider(pass, w) else drawButton(pass, w) end
  end
  for _, t in ipairs(texts) do
    pass:setColor(colors[t.color])
    pass:text(t.text, t.x, t.y, 0, t.size, 0, 0, 1, 0, 0, t.align, 'top')
  end
  if cursor then
    pass:setColor(1, 1, 1, .9)
    pass:circle(cursor[1], cursor[2], 0, .007)
  end
  pass:setColor(1, 1, 1)
  pass:pop()
end

return M
