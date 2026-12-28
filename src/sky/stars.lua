-- Stars, drawn as points at infinity. The planets reuse the same shader (see bodies.lua).

local catalog = require 'src.catalog'
local common = require 'src.sky.common'
local settings = require 'src.settings'

local M = {}

-- Matches the layout written by tools/build_catalog.py. The alpha of Tint is 1 for stars that are
-- part of a constellation figure and .5 for planets, which stay visible whatever the sky is like.
M.format = {
  { 'VertexPosition', 'f32x3' },
  { 'Magnitude', 'f32' },
  { 'Motion', 'f32x3' },
  { 'Tint', 'un8x4' },
  stride = 32
}

local mesh, shader

function M.load()
  shader = lovr.graphics.newShader(common.glsl .. [[
    in float Magnitude;
    in vec3 Motion;
    in vec4 Tint;
    out vec3 light;

    uniform float Limit;    // magnitude of the faintest visible star
    uniform bool Refract;
    uniform bool KeepFigures; // always show the stars of constellation figures, if only faintly

    vec4 lovrmain() {
      vec3 d = normalize(mat3(ToHorizon) * (VertexPosition.xyz + Motion * Years));
      if (Refract) d = refractAir(d);

      // Magnitudes above the visibility limit. Brightness saturates after about 3; beyond that
      // stars grow instead, which is how glare makes them look to the eye.
      float air = extinction(d);
      float excess = Limit - Magnitude - air;
      if (KeepFigures && Tint.a > .9) excess = max(excess, 1.2);
      if (abs(Tint.a - .5) < .1) excess = max(excess, 1.5);
      float brightness = smoothstep(-.3, .5, excess) * min(.13 * pow(10., .3 * excess), 1.);
      float growth = 1. + .3 * max(excess - 2.5, 0.);

      PointSize = brightness > 0. ? max(4., .0022 * pixelsPerRadian()) * growth : 0.;

      // Colour is only noticeable in brighter stars
      light = brightness * mix(vec3(1.), Tint.rgb, .3 + .7 * smoothstep(1., 4., excess));
      light *= exp(-min(air, 3.) * vec3(0., .10, .28)); // low stars look redder

      // Rotation only, so stars have no parallax between the eyes
      vec4 position = Projection * vec4(mat3(View) * mat3(Transform) * d, 1.);
      return brightness > 0. ? position : vec4(0., 0., -1., 1.);
    }
  ]], [[
    in vec3 light;
    vec4 lovrmain() {
      vec2 p = PointCoord * 2. - 1.;
      float r2 = dot(p, p);
      return vec4(light * max(exp(-5. * r2) - .0067, 0.), 1.);
    }
  ]])

  local blob = lovr.filesystem.newBlob('data/stars.bin')
  mesh = lovr.graphics.newMesh(M.format, blob, { storage = 'gpu' })
  mesh:setDrawMode('points')
  catalog.load(blob:getSize() / M.format.stride, function(i)
    return blob:getF32((i - 1) * M.format.stride, 7)
  end)
end

-- Draw a point mesh with the star shader. `sky` has the matrix and years to transform it by.
function M.drawPoints(pass, points, sky, refract)
  pass:setShader(shader)
  pass:setBlendMode('add', 'alphamultiply')
  common.send(pass, sky)
  pass:send('Limit', sky.light.limit)
  pass:send('Refract', refract)
  pass:send('KeepFigures', settings.figures ~= 'off')
  pass:draw(points)
  pass:setBlendMode('alpha', 'alphamultiply')
  pass:setShader()
end

function M.draw(pass, sky)
  M.drawPoints(pass, mesh, sky, true)
end

return M
