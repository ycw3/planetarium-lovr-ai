-- Names on the sky, kept upright for the viewer wherever they are looking.

local common = require 'src.sky.common'
local settings = require 'src.settings'

local M = {}

local METRES_PER_DEGREE = common.DISTANCE * math.tan(math.rad(1))
local EDGE = math.cos(math.rad(70)) -- anything further from where the viewer is looking is out of sight
local HORIZON = math.sin(math.rad(-1))

local up, forward

-- Call once per frame, before drawing
function M.update()
  local head = quaternion(-settings.heading, 0, 1, 0) * quaternion(lovr.headset.getOrientation('head'))
  up, forward = head * vector(0, 1, 0), head * vector(0, 0, -1)
end

-- Move to a direction in the horizon frame, for drawing in metres with x to the right and y up
function M.place(pass, x, y, z)
  pass:transform(common.placement(x, y, z, common.facing(x, y, z, up.x, up.y, up.z)))
end

-- Write a name with letters about `size` degrees high, `offset` degrees above a direction
function M.draw(pass, text, x, y, z, size, offset)
  if x * forward.x + y * forward.y + z * forward.z < EDGE then return end
  if y < HORIZON and not settings.seeThroughGround then return end
  pass:push()
  M.place(pass, x, y, z)
  pass:text(text, 0, offset * METRES_PER_DEGREE, 0, size * METRES_PER_DEGREE)
  pass:pop()
end

M.METRES_PER_DEGREE = METRES_PER_DEGREE

return M
