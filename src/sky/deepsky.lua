-- Nebulae, star clusters and galaxies: a natural glow that depends on the surroundings, and a
-- marker and name that do not.

local catalog = require 'src.catalog'
local common = require 'src.sky.common'
local ephemeris = require 'src.astro.ephemeris'
local labels = require 'src.sky.labels'
local settings = require 'src.settings'

local M = {}

local colors = { nebula = { .25, .72, .62 }, cluster = { .42, .48, .85 }, galaxy = { .85, .42, .55 } }

local mesh, glowShader, markerShader

local vertex = common.glsl .. [[
  in vec3 Major; // half axes of the object's outline, radians
  in vec3 Minor;
  in vec2 Corner;
  in float Magnitude;
  in vec4 Tint;
  out vec2 spot;
  out vec4 tint;

  uniform float Extent;  // size of the quad relative to the outline
  uniform float Smallest; // radius to enlarge small objects to
  uniform float Limit;
  uniform bool Glow;

  vec4 lovrmain() {
    vec3 a = normalize(Major) * max(length(Major), Smallest);
    vec3 b = normalize(Minor) * max(length(Minor), Smallest);
    spot = Corner * Extent;
    tint = Tint;
    if (Glow) {
      // The eye copes with light being spread out better than its surface brightness suggests, so
      // brightness only falls with the square root of the radius.
      float excess = Limit - Magnitude - extinction(normalize(mat3(ToHorizon) * VertexPosition.xyz));
      float radius = degrees(sqrt(length(Major) * length(Minor))) * 60.;
      tint.rgb = mix(vec3(1.), Tint.rgb, .3);
      tint.a = .28 * pow(10., .2 * excess) / sqrt(radius) * smoothstep(-1., 1., excess);
    }
    return project(refractAir(normalize(mat3(ToHorizon) * (VertexPosition.xyz + spot.x * a + spot.y * b))));
  }
]]

function M.load()
  glowShader = lovr.graphics.newShader(vertex, [[
    in vec2 spot;
    in vec4 tint;
    vec4 lovrmain() {
      float light = max(exp(-2.5 * dot(spot, spot)) - .0036, 0.);
      return vec4(tint.rgb * min(tint.a, .5) * light, 1.);
    }
  ]])

  markerShader = lovr.graphics.newShader(vertex, [[
    in vec2 spot;
    in vec4 tint;
    vec4 lovrmain() {
      float r = length(spot);
      float pixel = fwidth(r);
      return vec4(tint.rgb, .4 * (1. - smoothstep(.2 * pixel, 1.1 * pixel, abs(r - 1.))));
    }
  ]])

  local vertices, indices = {}, {}
  for _, o in ipairs(catalog.deepsky) do
    local x, y, z = unpack(o.position)
    -- North and east on the sky at this point, then the axes at the object's position angle
    local flat = math.sqrt(x * x + y * y)
    local n = { -z * x / flat, -z * y / flat, flat }
    local e = { -y / flat, x / flat, 0 }
    local s, c = math.sin(math.rad(o.angle)), math.cos(math.rad(o.angle))
    local a, b = math.rad(o.major / 120), math.rad(o.minor / 120)

    -- The stars of large open clusters are drawn themselves, and the Magellanic Clouds are in the
    -- map of the Milky Way, so a glow would count them twice
    local magnitude = o.magnitude or 99
    if o.major > 60 and o.kind == 'open cluster' or o.name and o.name:find('Magellanic') then magnitude = 99 end

    local color = colors[o.group]
    local first = #vertices
    for _, corner in ipairs { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
      vertices[#vertices + 1] = {
        x, y, z,
        (n[1] * c + e[1] * s) * a, (n[2] * c + e[2] * s) * a, (n[3] * c + e[3] * s) * a,
        (e[1] * c - n[1] * s) * b, (e[2] * c - n[2] * s) * b, (e[3] * c - n[3] * s) * b,
        corner[1], corner[2], magnitude, color[1], color[2], color[3], 1
      }
    end
    for _, k in ipairs { 1, 2, 3, 3, 2, 4 } do indices[#indices + 1] = first + k end
  end
  mesh = lovr.graphics.newMesh({
    { 'VertexPosition', 'f32x3' }, { 'Major', 'f32x3' }, { 'Minor', 'f32x3' },
    { 'Corner', 'f32x2' }, { 'Magnitude', 'f32' }, { 'Tint', 'f32x4' }
  }, vertices)
  mesh:setIndices(indices)
end

local function drawMesh(pass, sky, shader, extent, smallest)
  pass:setShader(shader)
  pass:setCullMode('none')
  common.send(pass, sky)
  pass:send('Extent', extent)
  pass:send('Smallest', smallest)
  pass:send('Limit', sky.light.limit)
  pass:send('Glow', shader == glowShader)
  pass:draw(mesh)
  pass:setShader()
end

-- `skip` is the index of an object to leave unlabelled, because the pointer is describing it.
function M.draw(pass, sky, skip)
  pass:setBlendMode('add', 'alphamultiply')
  drawMesh(pass, sky, glowShader, 1.5, .0012)
  pass:setBlendMode('alpha', 'alphamultiply')
  if not settings.deepsky then return end

  drawMesh(pass, sky, markerShader, 1.3, .0070)
  if not settings.labels then return end
  for i, o in ipairs(catalog.deepsky) do
    if o.label and i ~= skip then
      local p, c = o.position, colors[o.group]
      local x, y, z = ephemeris.refract(ephemeris.apply(sky.matrix, p[1], p[2], p[3]))
      labels.setColor(pass, c[1] * .6, c[2] * .6, c[3] * .6)
      -- Above the marker, but no further than 2 degrees for the very large ones
      labels.draw(pass, o.name or o.code, x, y, z, .85, math.min(2, math.max(.4, o.minor / 120)) + .7)
    end
  end
  pass:setColor(1, 1, 1)
end

return M
