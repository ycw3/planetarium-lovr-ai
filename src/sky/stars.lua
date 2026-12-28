-- Stars, drawn as points at infinity. The planets reuse the same shader (see bodies.lua).

local settings = require 'src.settings'

local M = {}

-- Matches the layout written by tools/build_stars.py
M.format = {
  { 'VertexPosition', 'f32x3' },
  { 'Magnitude', 'f32' },
  { 'Motion', 'f32x3' },
  { 'Tint', 'un8x4' },
  stride = 32
}

local mesh, shader

function M.load()
  shader = lovr.graphics.newShader([[
    in float Magnitude;
    in vec3 Motion;
    in vec4 Tint;
    out vec3 light;

    uniform mat4 ToHorizon; // from star coordinates to the local sky
    uniform float Years;    // since 2000, for proper motion
    uniform float Limit;    // magnitude of the faintest visible star
    uniform bool Refract;

    // Keep in sync with ephemeris.refraction
    vec3 refractAir(vec3 d) {
      float altitude = degrees(asin(clamp(d.y, -1., 1.)));
      float h = max(altitude, -1.);
      float lift = 1.02 / tan(radians(h + 10.3 / (h + 5.11))) / 60.;
      if (altitude < -1.) lift *= (altitude + 90.) / 89.;
      float lifted = radians(altitude + lift);
      return vec3(d.xz * cos(lifted) / max(length(d.xz), 1e-6), sin(lifted)).xzy;
    }

    vec4 lovrmain() {
      vec3 d = normalize(mat3(ToHorizon) * (VertexPosition.xyz + Motion * Years));
      if (Refract) d = refractAir(d);

      // Magnitudes above the visibility limit. Brightness saturates after about 3; beyond that
      // stars grow instead, which is how glare makes them look to the eye.
      float excess = Limit - Magnitude;
      float brightness = smoothstep(-.3, .5, excess) * min(.13 * pow(10., .3 * excess), 1.);
      float growth = 1. + .3 * max(excess - 2.5, 0.);

      float pixelsPerRadian = .5 * Resolution.y * abs(Projection[1][1]);
      PointSize = brightness > 0. ? max(4., .0022 * pixelsPerRadian) * growth : 0.;

      // Colour is only noticeable in brighter stars
      light = brightness * mix(vec3(1.), Tint.rgb, .3 + .7 * smoothstep(1., 4., excess));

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

  mesh = lovr.graphics.newMesh(M.format, lovr.filesystem.newBlob('data/stars.bin'), { storage = 'gpu' })
  mesh:setDrawMode('points')
end

-- Draw a point mesh with the star shader. `matrix` is a flat row-major 3x3 matrix.
function M.drawPoints(pass, points, matrix, years, refract)
  local m = matrix
  pass:setShader(shader)
  pass:setBlendMode('add', 'alphamultiply')
  pass:send('ToHorizon', mat4(m[1], m[4], m[7], 0, m[2], m[5], m[8], 0, m[3], m[6], m[9], 0, 0, 0, 0, 1))
  pass:send('Years', years)
  pass:send('Limit', settings.limit)
  pass:send('Refract', refract)
  pass:draw(points)
  pass:setBlendMode('alpha', 'alphamultiply')
  pass:setShader()
end

function M.draw(pass, sky)
  M.drawPoints(pass, mesh, sky.matrix, sky.years, true)
end

return M
