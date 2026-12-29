-- Drawings of the constellations, which fade in and out as the pointer moves between them.

local catalog = require 'src.catalog'
local common = require 'src.sky.common'
local source = require 'data.art'

local M = {}

local STEPS = 8 -- pieces per side, so that refraction can bend the drawings along with the stars

local shader, texture
local meshes = {}  -- by constellation code, made when first needed
local amount = {}  -- how far each drawing has faded in, 0 to 1

function M.load()
  texture = lovr.graphics.newTexture('data/art.png', { linear = true })
  shader = lovr.graphics.newShader(common.glsl .. [[
    vec4 lovrmain() {
      return project(refractAir(normalize(mat3(ToHorizon) * VertexPosition.xyz)));
    }
  ]], [[
    uniform texture2D Art;
    uniform float Amount;
    vec4 lovrmain() {
      float light = pow(getPixel(Art, UV).r, 2.2);
      return vec4(vec3(.30, .38, .58) * light * Amount, 1.);
    }
  ]])
end

local function getMesh(code)
  if meshes[code] then return meshes[code] end
  local e = source[code]
  local vertices, indices = {}, {}
  for j = 0, STEPS do
    for i = 0, STEPS do
      local u, v = i / STEPS, j / STEPS
      vertices[#vertices + 1] = {
        u * e[3] + v * e[6] + e[9], u * e[4] + v * e[7] + e[10], u * e[5] + v * e[8] + e[11],
        (e[1] + u) / source.columns, (e[2] + v) / source.rows
      }
      if i < STEPS and j < STEPS then
        local n = #vertices
        for _, k in ipairs { 0, 1, STEPS + 1, STEPS + 1, 1, STEPS + 2 } do indices[#indices + 1] = n + k end
      end
    end
  end
  local mesh = lovr.graphics.newMesh({ { 'VertexPosition', 'f32x3' }, { 'VertexUV', 'f32x2' } }, vertices)
  mesh:setIndices(indices)
  meshes[code] = mesh
  return mesh
end

-- `mode` is 'all', 'pointed' or 'off'; `pointed` is a constellation or nil.
function M.update(dt, mode, pointed)
  local step = 1 - math.exp(-6 * dt)
  for _, c in ipairs(catalog.constellations) do
    local target = 0
    if mode ~= 'off' and c == pointed then target = 1 elseif mode == 'all' then target = .45 end
    local now = amount[c.code] or 0
    now = now + (target - now) * step
    amount[c.code] = now > .01 and now or 0
  end
end

function M.draw(pass, sky)
  local drawn = {}
  pass:setShader(shader)
  pass:setCullMode('none')
  pass:setBlendMode('add', 'alphamultiply')
  common.sendMatrix(pass, sky)
  pass:send('Art', texture)
  for code, strength in pairs(amount) do
    -- Some share a drawing, which must not be drawn twice
    local e = source[code]
    local tile = e[1] + e[2] * source.columns
    drawn[tile] = math.max(drawn[tile] or 0, strength)
  end
  for code in pairs(amount) do
    local e = source[code]
    local tile = e[1] + e[2] * source.columns
    if drawn[tile] and drawn[tile] > 0 then
      pass:send('Amount', drawn[tile])
      pass:draw(getMesh(code))
    end
    drawn[tile] = nil
  end
  pass:setBlendMode('alpha', 'alphamultiply')
  pass:setShader()
end

return M
