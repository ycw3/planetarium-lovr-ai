-- Constellation figures and names, and the names of the brightest stars.

local catalog = require 'src.catalog'
local common = require 'src.sky.common'
local ephemeris = require 'src.astro.ephemeris'
local labels = require 'src.sky.labels'
local settings = require 'src.settings'

local M = {}

local NAMED_STAR_LIMIT = 2 -- magnitude of the faintest star that gets a name

local mesh, shader
local brightNames = {} -- { star index, name }

function M.load()
  shader = lovr.graphics.newShader(common.glsl .. [[
    in vec3 Motion;
    in vec3 Other;       // the star at the other end of the line
    in vec3 OtherMotion;
    in vec3 Info;        // side of the line, which end this is (1 or -1), index of the constellation
    out float side;
    out vec4 tint;

    uniform float Selected; // index of the constellation to highlight, or 0
    uniform float Alpha;    // of the others
    uniform float Day;

    vec3 place(vec3 position, vec3 motion) {
      return refractAir(normalize(mat3(ToHorizon) * (position + motion * Years)));
    }

    vec4 lovrmain() {
      vec3 a = place(VertexPosition.xyz, Motion);
      vec3 b = place(Other, OtherMotion);

      // Stop short of the stars, so the line does not hide them
      float span = acos(clamp(dot(a, b), -1., 1.));
      float gap = min(.011, span * .25);
      vec3 d = normalize(a * sin(span - gap) + b * sin(gap));

      bool selected = abs(Info.z - Selected) < .5;
      tint = selected ? vec4(.36, .55, .90, .85) : vec4(.16, .27, .46, Alpha);
      tint.rgb = mix(tint.rgb, vec3(.75, .85, 1.), .6 * Day);
      side = Info.x;
      float halfWidth = max(selected ? .0013 : .0010, 1.1 / pixelsPerRadian());
      // Seen from the other end the line runs the opposite way, which flips the cross product
      return project(d + normalize(cross(a, b)) * Info.x * Info.y * halfWidth);
    }
  ]], [[
    in float side;
    in vec4 tint;
    vec4 lovrmain() {
      return vec4(tint.rgb, tint.a * (1. - smoothstep(max(1. - 1.5 * fwidth(side), 0.), 1., abs(side))));
    }
  ]])

  local vertices, indices = {}, {}
  local function vertex(from, to, side, which, figure)
    local x, y, z = catalog.position(from, 0)
    local mx, my, mz = catalog.motion(from)
    local ox, oy, oz = catalog.position(to, 0)
    local nx, ny, nz = catalog.motion(to)
    vertices[#vertices + 1] = { x, y, z, mx, my, mz, ox, oy, oz, nx, ny, nz, side, which, figure }
  end
  for figure, constellation in ipairs(catalog.constellations) do
    for _, line in ipairs(constellation.lines) do
      for i = 1, #line - 1 do
        local n = #vertices
        local a, b = line[i], line[i + 1]
        vertex(a, b, -1, 1, figure)
        vertex(a, b, 1, 1, figure)
        vertex(b, a, -1, -1, figure)
        vertex(b, a, 1, -1, figure)
        for _, k in ipairs { 1, 2, 3, 3, 2, 4 } do indices[#indices + 1] = n + k end
      end
    end
  end
  mesh = lovr.graphics.newMesh({
    { 'VertexPosition', 'f32x3' }, { 'Motion', 'f32x3' },
    { 'Other', 'f32x3' }, { 'OtherMotion', 'f32x3' },
    { 'Info', 'f32x3' }
  }, vertices)
  mesh:setIndices(indices)

  for i = 1, catalog.count do
    if catalog.magnitude[i] > NAMED_STAR_LIMIT then break end
    local info = catalog.names[i]
    if info and info[1] then brightNames[#brightNames + 1] = { i, info[1] } end
  end
end

-- `pointed` is the constellation being pointed at, or nil. `skip` is the index of a star to leave
-- unlabelled, because the pointer is describing it.
function M.draw(pass, sky, pointed, skip)
  if settings.figures == 'off' then pointed = nil end
  if settings.figures == 'all' or pointed then
    pass:setShader(shader)
    pass:setCullMode('none')
    common.send(pass, sky)
    pass:send('Selected', pointed and pointed.index or 0)
    pass:send('Alpha', settings.figures == 'all' and .6 or 0)
    pass:send('Day', sky.light.day)
    pass:draw(mesh)
    pass:setShader()
  end

  if not settings.labels then return end

  local function toSky(x, y, z)
    local n = math.sqrt(x * x + y * y + z * z)
    return ephemeris.refract(ephemeris.apply(sky.matrix, x / n, y / n, z / n))
  end

  if settings.figures ~= 'off' then
    for _, constellation in ipairs(catalog.constellations) do
      local selected = constellation == pointed
      if selected or settings.figures == 'all' then
        if selected then labels.setColor(pass, .50, .68, 1) else labels.setColor(pass, .20, .30, .48) end
        for _, p in ipairs(constellation.labels) do
          local x, y, z = toSky(p[1], p[2], p[3])
          labels.draw(pass, constellation.name:upper(), x, y, z, 1.5, 0)
        end
      end
    end
  end

  labels.setColor(pass, .42, .44, .50)
  for _, star in ipairs(brightNames) do
    if star[1] ~= skip then
      local x, y, z = toSky(catalog.position(star[1], sky.years))
      labels.draw(pass, star[2], x, y, z, .95, -1.1)
    end
  end
  pass:setColor(1, 1, 1)
end

return M
