-- Pointing at the sky: finds what is there and describes it.

local card = require 'src.sky.card'
local identify = require 'src.identify'
local settings = require 'src.settings'

local M = {
  constellation = nil, -- being pointed at
  found = nil          -- object being pointed at (see identify.lua)
}

local direction -- in the horizon frame, or nil when pointing at the ground

-- Where the viewer points: { origin, direction, up, hand }, or nil without a controller.
function M.ray()
  if not lovr.headset.isActive() then
    -- The simulator moves the left hand with the mouse, keeping it in line with the cursor
    return {
      origin = vector(lovr.headset.getPosition('head')),
      direction = vector(lovr.headset.getDirection('hand/left/point')),
      hand = 'hand/left'
    }
  end
  for _, hand in ipairs { 'hand/right', 'hand/left' } do
    if lovr.headset.isTracked(hand .. '/point') then
      return {
        origin = vector(lovr.headset.getPosition(hand .. '/point')),
        direction = vector(lovr.headset.getDirection(hand .. '/point')),
        up = quaternion(lovr.headset.getOrientation(hand .. '/point')) * vector(0, 1, 0),
        hand = hand
      }
    end
  end
end

-- `ray` is from the function above, or nil when it should not point at the sky.
function M.update(sky, ray)
  M.constellation, M.found, direction = nil, nil, nil
  if not ray then return end
  direction = quaternion(-settings.heading, 0, 1, 0) * ray.direction
  if direction.y < 0 and not settings.seeThroughGround then
    direction = nil
    return
  end
  M.constellation, M.found = identify.find(sky, direction.x, direction.y, direction.z, {
    limit = sky.light.limit,
    figures = sky.show.keepFigures,
    deepsky = sky.show.deepsky
  })
  if M.found and M.found.y < 0 and not settings.seeThroughGround then M.found = nil end
end

-- The key of the object being described if it is of this kind, to avoid labelling it twice
function M.described(kind)
  return M.found and M.found.kind == kind and M.found.key or nil
end

-- Describe what is being pointed at, over the rest of the sky
function M.draw(pass)
  if not direction then return end
  if M.found then
    card.ring(pass, M.found, .8)
    card.draw(pass, M.found, 1.3, M.found.title, M.found.lines)
  else
    local c = M.constellation
    card.ring(pass, direction, .3)
    card.draw(pass, direction, .8, c.name, { c.meaning ~= c.name and c.meaning or 'Constellation' })
  end
end

-- A beam from the controller to show where it points, `length` metres long
function M.drawBeam(pass, ray, length)
  if not ray or not lovr.headset.isActive() then return end
  pass:setColor(.5, .6, .8, .5)
  pass:line(ray.origin + ray.direction * .05, ray.origin + ray.direction * length)
  pass:setColor(1, 1, 1)
end

return M
