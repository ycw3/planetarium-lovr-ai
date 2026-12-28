-- The sky glow, the ground and the compass points.

local settings = require 'src.settings'

local M = {}

local RADIUS = 100 -- metres: far enough that both eyes see the same thing

local skyShader, groundShader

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
  out vec3 direction;
  vec4 lovrmain() {
    direction = VertexPosition.xyz;
    return DefaultPosition;
  }
]]

function M.load()
  skyShader = lovr.graphics.newShader(vertex, noise .. [[
    in vec3 direction;
    uniform float Glow;

    vec4 lovrmain() {
      float height = abs(normalize(direction).y);
      float glow = Glow * Glow;
      vec3 zenith = mix(vec3(.0006, .0009, .0020), vec3(.016, .015, .018), glow);
      vec3 horizon = mix(vec3(.0016, .0022, .0040), vec3(.070, .048, .030), glow);
      return vec4(dither(mix(zenith, horizon, pow(1. - height, 5.))), 1.);
    }
  ]])

  groundShader = lovr.graphics.newShader(vertex, noise .. [[
    in vec3 direction;
    uniform float Glow;
    uniform float Alpha;
    uniform float EyeHeight;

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
      vec2 spot = direction.xz / max(-direction.y, 1e-4) * EyeHeight;
      float range = length(spot);
      float pattern = mix(.5, .6 * smoothNoise(spot * 2.) + .4 * smoothNoise(spot * 9.), exp(-range * .12));
      vec3 color = vec3(.0014, .0019, .0015) * (.4 + 1.2 * pattern) * (1. + 7. * Glow * Glow);
      return vec4(dither(color), cover * Alpha);
    }
  ]])
end

function M.drawSky(pass)
  pass:setShader(skyShader)
  pass:send('Glow', settings.glow())
  pass:cube(0, 0, 0, RADIUS * 2)
  pass:setShader()
end

function M.drawGround(pass, eyeHeight)
  pass:setShader(groundShader)
  pass:send('Glow', settings.glow())
  pass:send('Alpha', settings.seeThroughGround and .45 or 1)
  pass:send('EyeHeight', math.max(eyeHeight, .3))
  pass:cube(0, 0, 0, RADIUS * 2)
  pass:setShader()
end

local points = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }

function M.drawCompass(pass)
  for i, name in ipairs(points) do
    local azimuth = (i - 1) * math.pi / 4
    pass:push()
    pass:rotate(-azimuth, 0, 1, 0)
    if name == 'N' then pass:setColor(.75, .18, .12) else pass:setColor(.35, .38, .45) end
    pass:text(name, 0, RADIUS * .035, -RADIUS, #name == 1 and 5 or 3)
    pass:pop()
  end
  pass:setColor(1, 1, 1)
end

return M
