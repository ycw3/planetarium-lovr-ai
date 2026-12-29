-- Shared by everything drawn on the sky.

local M = {}

-- Metres to things that are not drawn at true infinity: far enough that both eyes agree.
M.DISTANCE = 100

-- Vertex shader code to place star coordinates on the local sky, as directions
M.glsl = [[
  uniform mat4 ToHorizon; // from star coordinates (EQJ) to the local sky
  uniform float Years;    // since 2000, for proper motion

  // Keep in sync with ephemeris.refraction
  vec3 refractAir(vec3 d) {
    float altitude = degrees(asin(clamp(d.y, -1., 1.)));
    float h = max(altitude, -1.);
    float lift = 1.02 / tan(radians(h + 10.3 / (h + 5.11))) / 60.;
    if (altitude < -1.) lift *= (altitude + 90.) / 89.;
    float lifted = radians(altitude + lift);
    return vec3(d.xz * cos(lifted) / max(length(d.xz), 1e-6), sin(lifted)).xzy;
  }

  // Magnitudes of light lost to the air. Keep in sync with light.lua
  float extinction(vec3 direction) {
    float s = abs(direction.y);
    return .2 * (1. / (s + .025 * exp(-11. * s)) - 1.);
  }

  // Rotation only, so there is no parallax between the eyes
  vec4 project(vec3 direction) {
    return Projection * vec4(mat3(View) * mat3(Transform) * direction, 1.);
  }

  float pixelsPerRadian() {
    return .5 * Resolution.y * abs(Projection[1][1]);
  }
]]

-- `sky.matrix` is a flat row-major 3x3 matrix.
function M.sendMatrix(pass, sky)
  local m = sky.matrix
  pass:send('ToHorizon', mat4(m[1], m[4], m[7], 0, m[2], m[5], m[8], 0, m[3], m[6], m[9], 0, 0, 0, 0, 1))
end

-- Set the uniforms above
function M.send(pass, sky)
  M.sendMatrix(pass, sky)
  pass:send('Years', sky.years)
end

-- Right, up and backward axes of a quad in direction x, y, z that faces the viewer.
-- `ux, uy, uz` is the direction that should look like up.
function M.facing(x, y, z, ux, uy, uz)
  local rx, ry, rz = y * uz - z * uy, z * ux - x * uz, x * uy - y * ux
  local n = math.sqrt(rx * rx + ry * ry + rz * rz)
  if n < 1e-6 then rx, ry, rz, n = 1, 0, 0, 1 end
  rx, ry, rz = rx / n, ry / n, rz / n
  return { rx, ry, rz }, { ry * z - rz * y, rz * x - rx * z, rx * y - ry * x }, { -x, -y, -z }
end

-- Matrix to draw a flat thing in direction x, y, z with the axes from `facing`
function M.placement(x, y, z, r, u, b)
  local d = M.DISTANCE
  return mat4(r[1], r[2], r[3], 0, u[1], u[2], u[3], 0, b[1], b[2], b[3], 0, x * d, y * d, z * d, 1)
end

return M
