-- The Sun, Moon and planets, with their name labels.

local common = require 'src.sky.common'
local ephemeris = require 'src.astro.ephemeris'
local labels = require 'src.sky.labels'
local light = require 'src.light'
local settings = require 'src.settings'
local stars = require 'src.sky.stars'

local M = {}

local DISTANCE = common.DISTANCE
local UNCHANGED = { 1, 0, 0, 0, 1, 0, 0, 0, 1 } -- planets are already in the horizon frame
local RADIUS_KM = { sun = 695700, moon = 1737.4 }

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
    uniform vec3 Air;   // how much of each colour gets through the air
    vec4 lovrmain() {
      float r = length(UV * 2. - 1.) * Size;
      float edge = fwidth(r);
      float disc = 1. - smoothstep(1. - edge, 1. + edge, r);
      float glow = .35 * exp(-(r - 1.) * .9) * (1. - smoothstep(.6 * Size, Size, r));
      return vec4(mix(vec3(1., .72, .38) * glow, vec3(1., .97, .88), disc) * Air, 1.);
    }
  ]])

  moonShader = lovr.graphics.newShader('unlit', [[
    uniform vec3 SunDirection; // in the quad's space: right, up, towards the viewer
    uniform float Size;        // quad size in Moon radii
    uniform vec3 Air;
    uniform float Day;
    vec4 lovrmain() {
      vec2 p = (UV * 2. - 1.) * vec2(1., -1.) * Size;
      float r = length(p);
      float edge = fwidth(r);
      vec3 normal = vec3(p, sqrt(max(1. - r * r, 0.)));
      float lit = smoothstep(-.02, .10, dot(normal, SunDirection));
      // By day the sky in front of the unlit part is brighter than it is, so it disappears
      float disc = 1. - smoothstep(1. - edge, 1. + edge, r);
      return vec4(mix(vec3(.008, .009, .011), vec3(.80, .78, .73) * Air, lit), disc * mix(1., lit, min(Day * 8., 1.)));
    }
  ]])
end

local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end

local function drawDisc(pass, body, shader, size, day)
  local radius = DISTANCE * math.tan(math.asin(RADIUS_KM[body.name] / (body.distance * ephemeris.KM_PER_AU)))
  pass:setShader(shader)
  pass:send('Size', size)
  local air = math.min(light.extinction(body.y), 5)
  pass:send('Air', { math.exp(-.08 * air), math.exp(-.25 * air), math.exp(-.55 * air) })
  local r, u, b = common.facing(body.x, body.y, body.z, 0, 1, 0)
  if body.name == 'moon' then
    pass:send('Day', day)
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
    vertices[i] = { p.x, p.y, p.z, p.magnitude, 0, 0, 0, c[1], c[2], c[3], .5 }
  end
  mesh:setVertices(vertices)

  pass:setBlendMode('add', 'alphamultiply')
  drawDisc(pass, sky.bodies.sun, sunShader, 6, sky.light.day)
  pass:setBlendMode('alpha', 'alphamultiply')
  stars.drawPoints(pass, mesh, { matrix = UNCHANGED, years = 0, light = sky.light }, false)
  drawDisc(pass, sky.bodies.moon, moonShader, 1.2, sky.light.day)

  if settings.labels then
    labels.setColor(pass, .75, .62, .40)
    for _, body in ipairs(sky.bodies) do
      if body.name ~= skip then
        labels.draw(pass, body.name:gsub('^%l', string.upper), body.x, body.y, body.z, 1.15, -1.4)
      end
    end
    pass:setColor(1, 1, 1)
  end
end

return M
