-- Names on the sky, level with the horizon. They stay put when the viewer's head moves.

local common = require 'src.sky.common'
local settings = require 'src.settings'

local M = {}

local METRES_PER_DEGREE = common.DISTANCE * math.tan(math.rad(1))
local EDGE = math.cos(math.rad(70)) -- anything further from where the viewer is looking is out of sight
local HORIZON = math.sin(math.rad(-1))

local forward
local day = 0

-- Call once per frame, before drawing
function M.update(sky)
  day = sky.light.day
  local head = quaternion(-settings.heading, 0, 1, 0) * quaternion(lovr.headset.getOrientation('head'))
  forward = head * vector(0, 0, -1)
end

-- Set the colour for names, lighter by day so that they stand out from the bright sky
function M.setColor(pass, r, g, b)
  local k = .75 * day
  pass:setColor(r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k)
end

-- Move to a direction in the horizon frame, for drawing in metres with x to the right and y up
function M.place(pass, x, y, z)
  pass:transform(common.placement(x, y, z, common.facing(x, y, z, 0, 1, 0)))
end

-- Where direction p is on a flat card facing the viewer in direction d: degrees to the right and up
-- from its middle, or nil if it is on the other side of the sky
function M.locate(p, d)
  local r, u = common.facing(d.x, d.y, d.z, 0, 1, 0)
  local ahead = p.x * d.x + p.y * d.y + p.z * d.z
  if ahead < .1 then return end
  local k = common.DISTANCE / ahead / METRES_PER_DEGREE
  return (p.x * r[1] + p.y * r[2] + p.z * r[3]) * k, (p.x * u[1] + p.y * u[2] + p.z * u[3]) * k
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
