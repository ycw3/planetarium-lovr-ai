-- Trees around the clearing: silhouettes at night, green by day.

local settings = require 'src.settings'

local M = {}

local shader
local models = {}
local trees = {} -- { model, x, z, scale, angle }

-- Small repeatable random generator, so that the clearing always looks the same
local seed = 20
local function random(low, high)
  seed = (seed * 16807) % 2147483647
  return low + (high - low) * seed / 2147483647
end

local function addTriangle(list, a, b, c, tint)
  local ux, uy, uz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
  local vx, vy, vz = c[1] - a[1], c[2] - a[2], c[3] - a[3]
  local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
  local n = math.max(math.sqrt(nx * nx + ny * ny + nz * nz), 1e-9)
  for _, p in ipairs { a, b, c } do
    list[#list + 1] = { p[1], p[2], p[3], nx / n, ny / n, nz / n, tint, 0 }
  end
end

-- A tapered ring of triangles from height y1 to y2
local function addTrunk(list, y1, y2, r1, r2)
  for i = 0, 5 do
    local a, b = i * math.pi / 3, (i + 1) * math.pi / 3
    local p, q = { math.cos(a) * r1, y1, -math.sin(a) * r1 }, { math.cos(b) * r1, y1, -math.sin(b) * r1 }
    local s, t = { math.cos(a) * r2, y2, -math.sin(a) * r2 }, { math.cos(b) * r2, y2, -math.sin(b) * r2 }
    addTriangle(list, p, q, s, 0)
    addTriangle(list, s, q, t, 0)
  end
end

-- About 1 m tall: layers of drooping branches with ragged tips
local function makeConifer()
  local list = {}
  addTrunk(list, 0, .3, .018, .013)
  local layers = 9
  for layer = 0, layers - 1 do
    local t = layer / layers
    local bottom, top = .10 + .84 * t, math.min(1, .10 + .84 * t + .24 - .12 * t)
    local radius = (.19 * (1 - t) ^ .85 + .012) * random(.85, 1.1)
    local tips, count = {}, 22
    for i = 1, count do
      local a = i / count * 2 * math.pi
      local r = radius * (i % 2 == 0 and random(.85, 1.15) or random(.45, .65))
      tips[i] = { math.cos(a) * r, bottom + (i % 2 == 0 and -.012 or .02) + random(-.008, .008), -math.sin(a) * r }
    end
    for i = 1, count do addTriangle(list, tips[i], tips[i % count + 1], { 0, top, 0 }, random(.7, 1)) end
  end
  return list
end

-- About 1 m tall: a crown of leafy clumps
local function makeBroadleaf()
  local list = {}
  addTrunk(list, 0, .5, .028, .016)
  for clump = 1, 9 do
    local a = clump * 2.4
    local out = clump == 1 and 0 or random(.10, .22)
    local cx, cy, cz = math.cos(a) * out, random(.48, .82) - out * .5, math.sin(a) * out
    local size = random(.13, .19)
    local rows, columns, points = 5, 8, {}
    for i = 0, rows do
      points[i] = {}
      for j = 0, columns - 1 do
        local latitude, longitude = math.pi * (i / rows - .5), 2 * math.pi * j / columns
        local r = size * random(.82, 1.12)
        points[i][j] = { cx + math.cos(latitude) * math.cos(longitude) * r, cy + math.sin(latitude) * r * .85, cz - math.cos(latitude) * math.sin(longitude) * r }
      end
    end
    for i = 0, rows - 1 do
      for j = 0, columns - 1 do
        local k, tint = (j + 1) % columns, random(.75, 1)
        addTriangle(list, points[i][j], points[i][k], points[i + 1][j], tint)
        addTriangle(list, points[i + 1][j], points[i][k], points[i + 1][k], tint)
      end
    end
  end
  return list
end

function M.load()
  shader = lovr.graphics.newShader([[
    out float height;
    vec4 lovrmain() {
      height = VertexPosition.y;
      return DefaultPosition;
    }
  ]], [[
    in float height;
    uniform float Glow;
    uniform float Day;
    uniform vec3 SunDirection;
    vec4 lovrmain() {
      float leaf = UV.x; // 0 for the trunk
      vec3 base = leaf == 0. ? vec3(.10, .065, .040) : vec3(.040, .075, .022) * leaf;
      float sun = max(dot(normalize(Normal), SunDirection), 0.) * step(0., SunDirection.y);
      float sky = .5 + .5 * normalize(Normal).y;
      vec3 day = base * (vec3(.9, 1.0, 1.2) * (.35 + .65 * sky) + 2.2 * sun * vec3(1., .85, .6)) * (.6 + .4 * height);
      // Distance softens them
      float far = 1. - exp(-length(PositionWorld - CameraPositionWorld) * .006);
      day = mix(day, vec3(.15, .23, .36), far);
      vec3 night = vec3(.0007, .0010, .0010) * (.6 + .6 * sky) * (1. + 9. * Glow * Glow);
      return vec4(night + Day * day, 1.);
    }
  ]])
  for i = 1, 3 do models[i] = makeConifer() end
  for i = 4, 5 do models[i] = makeBroadleaf() end
  local format = { { 'VertexPosition', 'f32x3' }, { 'VertexNormal', 'f32x3' }, { 'VertexUV', 'f32x2' } }
  for i, vertices in ipairs(models) do models[i] = lovr.graphics.newMesh(format, vertices, { storage = 'gpu' }) end

  -- Groups with gaps between them. The south is left open, for things that never climb high.
  local azimuth = 0
  while azimuth < 360 do
    local fromSouth = math.abs((azimuth - 180 + 180) % 360 - 180)
    local crowd = .5 + .5 * math.sin(math.rad(azimuth * 5) + 1.3 * math.sin(math.rad(azimuth * 2)))
    if crowd > .35 and fromSouth > 28 then
      local distance = random(42, 95)
      local a = math.rad(azimuth + random(-1.5, 1.5))
      local model = random(0, 1) < .72 and math.floor(random(1, 3.999)) or math.floor(random(4, 5.999))
      trees[#trees + 1] = {
        model = models[model],
        x = math.sin(a) * distance, z = -math.cos(a) * distance,
        scale = random(6.5, 11.5) * (.75 + .25 * crowd), angle = random(0, 2 * math.pi)
      }
    end
    azimuth = azimuth + 3.2
  end
end

-- Call with the sky's heading applied, but in metres from the floor rather than from the head
function M.draw(pass, sky)
  if not settings.trees or settings.seeThroughGround then return end
  local sun = quaternion(settings.heading, 0, 1, 0) * vector(sky.bodies.sun.x, sky.bodies.sun.y, sky.bodies.sun.z)
  pass:setShader(shader)
  pass:setCullMode('none')
  pass:setDepthTest('gequal')
  pass:setDepthWrite(true)
  pass:send('Glow', settings.glow())
  pass:send('Day', sky.light.day)
  pass:send('SunDirection', sun)
  for _, tree in ipairs(trees) do
    pass:draw(tree.model, tree.x, 0, tree.z, tree.scale, tree.angle, 0, 1, 0)
  end
  pass:setDepthTest()
  pass:setDepthWrite(false)
  pass:setShader()
end

return M
