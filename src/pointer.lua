-- Pointing at the sky: finds what is there and describes it.

local common = require 'src.sky.common'
local identify = require 'src.identify'
local labels = require 'src.sky.labels'
local settings = require 'src.settings'

local M = {
  constellation = nil, -- being pointed at
  found = nil          -- object being pointed at (see identify.lua)
}

local ringShader
local direction -- in the horizon frame, or nil when pointing at the ground

function M.load()
  ringShader = lovr.graphics.newShader('unlit', [[
    vec4 lovrmain() {
      float r = length(UV * 2. - 1.) * 1.2;
      float pixel = fwidth(r);
      return vec4(Color.rgb, Color.a * (1. - smoothstep(.3 * pixel, 1.2 * pixel, abs(r - 1.))));
    }
  ]])
end

-- The simulator moves the left hand with the mouse. In the headset, prefer the right one.
local function device()
  if not lovr.headset.isActive() then return 'hand/left/point' end
  for _, name in ipairs { 'hand/right/point', 'hand/left/point' } do
    if lovr.headset.isTracked(name) then return name end
  end
end

function M.update(sky)
  M.constellation, M.found, direction = nil, nil, nil
  local hand = device()
  if not hand then return end
  direction = quaternion(-settings.heading, 0, 1, 0) * vector(lovr.headset.getDirection(hand))
  if direction.y < 0 and not settings.seeThroughGround then
    direction = nil
    return
  end
  M.constellation, M.found = identify.find(sky, direction.x, direction.y, direction.z, {
    limit = settings.limit,
    figures = settings.figures ~= 'off',
    deepsky = settings.deepsky
  })
  if M.found and M.found.y < 0 and not settings.seeThroughGround then M.found = nil end
end

-- The key of the object being described if it is of this kind, to avoid labelling it twice
function M.described(kind)
  return M.found and M.found.kind == kind and M.found.key or nil
end

-- Draw on the sky, after everything else
function M.draw(pass)
  if not direction then return end
  local found = M.found
  local target = found or direction
  local degree = labels.METRES_PER_DEGREE
  local title = found and found.title or M.constellation.name
  local lines = found and found.lines or { M.constellation.meaning ~= title and M.constellation.meaning or 'Constellation' }

  pass:push()
  labels.place(pass, target.x, target.y, target.z)

  pass:setShader(ringShader)
  pass:setColor(1, 1, 1, .7)
  local radius = found and .8 or .3
  pass:plane(0, 0, 0, radius * 2.4 * degree, radius * 2.4 * degree)
  pass:setShader()

  local font = lovr.graphics.getDefaultFont()
  local titleSize, lineSize = 1.5 * degree, 1.05 * degree
  local width = font:getWidth(title) * titleSize
  for _, line in ipairs(lines) do width = math.max(width, font:getWidth(line) * lineSize) end
  local height = 1.9 * degree + #lines * 1.35 * degree
  local top = -(radius + .5) * degree

  pass:setColor(.004, .005, .009, .93)
  pass:plane(0, top - height / 2, 0, width + 1.2 * degree, height + .5 * degree)
  pass:setColor(.95, .95, 1)
  pass:text(title, 0, top - .85 * degree, 0, titleSize)
  pass:setColor(.55, .60, .70)
  for i, line in ipairs(lines) do
    pass:text(line, 0, top - (1.2 + i * 1.35) * degree, 0, lineSize)
  end
  pass:setColor(1, 1, 1)
  pass:pop()
end

-- A short beam from the controller, to show where it points
function M.drawBeam(pass)
  if not lovr.headset.isActive() then return end
  local hand = device()
  if not hand then return end
  local from = vector(lovr.headset.getPosition(hand))
  local along = vector(lovr.headset.getDirection(hand))
  pass:setColor(.5, .6, .8, .5)
  pass:line(from + along * .05, from + along * .6)
  pass:setColor(1, 1, 1)
end

return M
