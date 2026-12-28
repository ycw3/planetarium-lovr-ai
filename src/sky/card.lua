-- Cards with a title and a few lines, and rings, drawn over the sky in a given direction.

local labels = require 'src.sky.labels'

local M = {}

local DEGREE = labels.METRES_PER_DEGREE
local TITLE, LINE = 1.5, 1.05 -- letter sizes in degrees
local SPACING, CHOICE_SPACING = 1.35, 2.1

local ringShader

function M.load()
  ringShader = lovr.graphics.newShader('unlit', [[
    vec4 lovrmain() {
      float r = length(UV * 2. - 1.) * 1.2;
      float pixel = fwidth(r);
      return vec4(Color.rgb, Color.a * (1. - smoothstep(.3 * pixel, 1.2 * pixel, abs(r - 1.))));
    }
  ]])
end

-- A ring `radius` degrees around direction d
function M.ring(pass, d, radius, r, g, b)
  pass:push()
  labels.place(pass, d.x, d.y, d.z)
  pass:setShader(ringShader)
  pass:setColor(r or 1, g or 1, b or 1, .7)
  pass:plane(0, 0, 0, radius * 2.4 * DEGREE, radius * 2.4 * DEGREE)
  pass:setShader()
  pass:setColor(1, 1, 1)
  pass:pop()
end

-- A row of dots from one direction to another
function M.dots(pass, from, to)
  local a, b = vector(from.x, from.y, from.z), vector(to.x, to.y, to.z)
  local angle = math.acos(math.max(-1, math.min(1, a:dot(b))))
  if angle < .05 then return end
  local count = math.max(3, math.floor(math.deg(angle) / 3.5))
  pass:setColor(1, .85, .45, .8)
  for i = 1, count do
    local t = i / (count + 1)
    local d = (a * math.sin((1 - t) * angle) + b * math.sin(t * angle)):normalize()
    pass:push()
    labels.place(pass, d.x, d.y, d.z)
    pass:circle(0, 0, 0, (.12 + .14 * t) * DEGREE)
    pass:pop()
  end
  pass:setColor(1, 1, 1)
end

-- A card whose top edge is `below` degrees under direction d. With `choices`, the lines are things
-- to pick, and `hovered` is the index of the one being pointed at.
function M.draw(pass, d, below, title, lines, choices, hovered)
  local spacing, size = choices and CHOICE_SPACING or SPACING, choices and 1.2 or LINE
  local font = lovr.graphics.getDefaultFont()
  local width = font:getWidth(title) * TITLE
  for _, line in ipairs(lines) do width = math.max(width, font:getWidth(line) * size) end
  width = (width + 1.2) * DEGREE
  local height = (2.4 + #lines * spacing) * DEGREE
  local top = -below * DEGREE

  pass:push()
  labels.place(pass, d.x, d.y, d.z)
  pass:setColor(.004, .005, .009, .93)
  pass:plane(0, top - height / 2, 0, width, height)
  pass:setColor(.95, .95, 1)
  pass:text(title, 0, top - 1.1 * DEGREE, 0, TITLE * DEGREE)
  for i, line in ipairs(lines) do
    local y = top - (2.1 + (i - .5) * spacing) * DEGREE
    if choices then
      if i == hovered then pass:setColor(.13, .24, .48) else pass:setColor(.034, .041, .063) end
      pass:plane(0, y, 0, width - .6 * DEGREE, (spacing - .25) * DEGREE)
    end
    if choices then pass:setColor(.80, .84, .95) else pass:setColor(.55, .60, .70) end
    pass:text(line, 0, y, 0, size * DEGREE)
  end
  pass:setColor(1, 1, 1)
  pass:pop()
end

-- Which of `count` choices on a card at direction d is in direction p
function M.choiceAt(d, below, count, p)
  local x, y = labels.locate(p, d)
  if not x or math.abs(x) > 11 then return end
  local i = math.ceil((-y - below - 2.1) / CHOICE_SPACING)
  return i >= 1 and i <= count and i or nil
end

return M
