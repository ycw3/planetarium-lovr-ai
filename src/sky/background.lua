-- The sky glow, the ground and the compass points.

local common = require 'src.sky.common'
local labels = require 'src.sky.labels'
local settings = require 'src.settings'

local M = {}

local RADIUS = common.DISTANCE

local skyShader, groundShader, milkyWay

local noise = [[
  float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
  }

  // Hides colour banding in dark gradients
  vec3 dither(vec3 color) {
    return max(color + (hash(FragCoord.xy) - .5) * .0005, 0.);
  }
]]

local vertex = [[
  uniform mat4 ToHorizon;
  out vec3 direction; // in the horizon frame
  out vec3 star;      // the same direction in star coordinates (EQJ)
  vec4 lovrmain() {
    direction = VertexPosition.xyz;
    star = transpose(mat3(ToHorizon)) * direction;
    return DefaultPosition;
  }
]]

function M.load()
  -- A cube map in star coordinates of the light of all the stars too faint to see one by one
  local faces = {}
  for i, name in ipairs { 'px', 'nx', 'py', 'ny', 'pz', 'nz' } do faces[i] = 'data/milkyway/' .. name .. '.png' end
  milkyWay = lovr.graphics.newTexture(faces, { type = 'cube', mipmaps = false })

  skyShader = lovr.graphics.newShader(vertex, noise .. [[
    in vec3 direction;
    in vec3 star;
    uniform float Glow;
    uniform float Day;
    uniform float Dusk;
    uniform vec3 SunDirection;
    uniform float MilkyWayLight;
    uniform textureCube MilkyWay;

    vec4 lovrmain() {
      vec3 d = normalize(direction);
      float height = min(abs(d.y), 1.); // rounding must not make the powers below negative
      float low = pow(1. - height, 5.);

      // Light pollution
      float glow = Glow * Glow;
      vec3 zenith = mix(vec3(.0006, .0009, .0020), vec3(.016, .015, .018), glow);
      vec3 horizon = mix(vec3(.0016, .0022, .0040), vec3(.070, .048, .030), glow);
      vec3 color = mix(zenith, horizon, low);

      // The Milky Way, dimmed by the air near the horizon like the stars are
      float air = .2 * (1. / (height + .025 * exp(-11. * height)) - 1.);
      color += getPixel(MilkyWay, star).rgb * MilkyWayLight * pow(10., -.4 * air);

      // Daylight, and the glow around the Sun when it is near the horizon
      color += Day * mix(vec3(.030, .085, .240), vec3(.150, .230, .360), pow(1. - height, 3.));
      float side = max(.5 + .5 * dot(normalize(d.xz + 1e-6), normalize(SunDirection.xz + 1e-6)), 0.);
      float around = max(dot(d, normalize(SunDirection)), 0.);
      vec3 dusk = mix(vec3(.10, .035, .050), vec3(.42, .15, .035), pow(side, 6.)) * (.15 + .85 * pow(side, 2.));
      color += Dusk * dusk * pow(1. - height, 7.);
      color += Day * vec3(.25, .20, .13) * pow(around, 60.);
      return vec4(dither(color), 1.);
    }
  ]])

  groundShader = lovr.graphics.newShader(vertex, noise .. [[
    in vec3 direction;
    uniform float Glow;
    uniform float Day;
    uniform float Alpha;

    float smoothNoise(vec2 p) {
      vec2 i = floor(p), f = fract(p);
      f = f * f * (3. - 2. * f);
      return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
    }

    vec4 lovrmain() {
      float y = normalize(direction).y;
      float edge = fwidth(y);
      float cover = 1. - smoothstep(-edge, 0., y);
      if (cover <= 0.) discard;

      // Patchy ground, fading to a flat colour in the distance where the pattern would shimmer
      vec3 ray = PositionWorld - CameraPositionWorld;
      vec2 spot = CameraPositionWorld.xz + ray.xz * CameraPositionWorld.y / max(-ray.y, 1e-4);
      float range = length(spot);
      float pattern = mix(.5, .6 * smoothNoise(spot * 2.) + .4 * smoothNoise(spot * 9.), exp(-range * .12));
      vec3 color = vec3(.0014, .0019, .0015) * (.4 + 1.2 * pattern) * (1. + 7. * Glow * Glow);
      color += Day * vec3(.045, .060, .022) * (.5 + pattern);
      return vec4(dither(color), cover * Alpha);
    }
  ]])
end

function M.drawSky(pass, sky)
  local light, sun = sky.light, sky.bodies.sun
  -- The Milky Way takes a dark sky: it is gone in the suburbs
  local dark = math.max(0, math.min(1, (light.limit - 4.4) / (settings.LIMIT_MAX - 4.4)))
  pass:setShader(skyShader)
  common.sendMatrix(pass, sky)
  pass:send('Glow', settings.glow())
  pass:send('Day', light.day)
  pass:send('Dusk', light.dusk)
  pass:send('SunDirection', { sun.x, sun.y, sun.z })
  pass:send('MilkyWayLight', .05 * dark ^ 1.5)
  pass:send('MilkyWay', milkyWay)
  pass:cube(0, 0, 0, RADIUS * 2)
  pass:setShader()
end

function M.drawGround(pass, sky)
  pass:setShader(groundShader)
  common.sendMatrix(pass, sky)
  pass:send('Glow', settings.glow())
  pass:send('Day', sky.light.day)
  pass:send('Alpha', settings.seeThroughGround and .45 or 1)
  pass:cube(0, 0, 0, RADIUS * 2)
  pass:setShader()
end

local points = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }

-- Letters standing on the ground around the viewer, low enough to stay clear of the trees behind.
-- Call with the origin at the eyes, `eyeHeight` metres above the ground.
function M.drawCompass(pass, eyeHeight)
  local distance = 14
  local size = math.max(.3, math.min(1.2, eyeHeight / 1.7))
  for i, name in ipairs(points) do
    pass:push()
    pass:rotate(-(i - 1) * math.pi / 4, 0, 1, 0)
    if name == 'N' then pass:setColor(.75, .18, .12) else labels.setColor(pass, .35, .38, .45) end
    pass:text(name, 0, .35 * size - eyeHeight, -distance, (#name == 1 and .85 or .55) * size)
    pass:pop()
  end
  pass:setColor(1, 1, 1)
end

return M
