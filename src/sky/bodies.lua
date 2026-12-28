-- The Sun, Moon and planets, with their name labels.

local common = require 'src.sky.common'
local ephemeris = require 'src.astro.ephemeris'
local labels = require 'src.sky.labels'
local settings = require 'src.settings'
local stars = require 'src.sky.stars'

local M = {}

local DISTANCE = common.DISTANCE
local UNCHANGED = { matrix = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, years = 0 } -- planets are already in the horizon frame
local RADIUS_KM = { sun = 695700, moon = 1737.4 }

-- Planets never fade below this many magnitudes above the visibility limit, so that they can
-- always be found, however bright the surroundings.
local PLANET_MARGIN = 1.5

local colors = {
  mercury = { .92, .84, .75 }, venus = { 1, .96, .86 }, mars = { 1, .42, .18 }, jupiter = { 1, .88, .70 },
  saturn = { 1, .82, .50 }, uranus = { .55, .92, 1 }, neptune = { .38, .55, 1 }
}

local mesh, sunShader, moonShader

function M.load()
  mesh = lovr.graphics.newMesh(stars.format, #ephemeris.planets)
  mesh:setDrawMode('points')

  sunShader = lovr.graphics.newShader('unlit', [[
    uniform float Size; // quad size in Sun radii
    vec4 lovrmain() {
      float r = length(UV * 2. - 1.) * Size;
      float edge = fwidth(r);
      float disc = 1. - smoothstep(1. - edge, 1. + edge, r);
      float glow = .35 * exp(-(r - 1.) * .9) * (1. - smoothstep(.6 * Size, Size, r));
      return vec4(mix(vec3(1., .72, .38) * glow, vec3(1., .97, .88), disc), 1.);
    }
  ]])

  moonShader = lovr.graphics.newShader('unlit', [[
    uniform vec3 SunDirection; // in the quad's space: right, up, towards the viewer
    uniform float Size;        // quad size in Moon radii
    vec4 lovrmain() {
      vec2 p = (UV * 2. - 1.) * vec2(1., -1.) * Size;
      float r = length(p);
      float edge = fwidth(r);
      vec3 normal = vec3(p, sqrt(max(1. - r * r, 0.)));
      float lit = smoothstep(-.02, .10, dot(normal, SunDirection));
      return vec4(mix(vec3(.008, .009, .011), vec3(.80, .78, .73), lit), 1. - smoothstep(1. - edge, 1. + edge, r));
    }
  ]])
end

local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end

local function drawDisc(pass, body, shader, size)
  local radius = DISTANCE * math.tan(math.asin(RADIUS_KM[body.name] / (body.distance * ephemeris.KM_PER_AU)))
  pass:setShader(shader)
  pass:send('Size', size)
  local r, u, b = common.facing(body.x, body.y, body.z, 0, 1, 0)
  if body.name == 'moon' then
    pass:send('SunDirection', { dot(body.sun, r), dot(body.sun, u), dot(body.sun, b) })
  end
  pass:plane(common.placement(body.x, body.y, body.z, r, u, b):scale(2 * radius * size))
  pass:setShader()
end

-- `skip` is the name of a body to leave unlabelled, because the pointer is describing it.
function M.draw(pass, sky, skip)
  local vertices = {}
  for i, name in ipairs(ephemeris.planets) do
    local p, c = sky.bodies[name], colors[name]
    vertices[i] = { p.x, p.y, p.z, math.min(p.magnitude, settings.limit - PLANET_MARGIN), 0, 0, 0, c[1], c[2], c[3], 0 }
  end
  mesh:setVertices(vertices)

  pass:setBlendMode('add', 'alphamultiply')
  drawDisc(pass, sky.bodies.sun, sunShader, 6)
  pass:setBlendMode('alpha', 'alphamultiply')
  stars.drawPoints(pass, mesh, UNCHANGED, false)
  drawDisc(pass, sky.bodies.moon, moonShader, 1.2)

  if settings.labels then
    pass:setColor(.75, .62, .40)
    for _, body in ipairs(sky.bodies) do
      if body.name ~= skip then
        labels.draw(pass, body.name:gsub('^%l', string.upper), body.x, body.y, body.z, 1.15, -1.4)
      end
    end
    pass:setColor(1, 1, 1)
  end
end

return M
