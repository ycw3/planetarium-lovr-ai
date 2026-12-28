-- What is on the panel: tabs, buttons and text. Pure logic: no LÖVR dependency. See panel.lua
-- for how it is placed, drawn and clicked.
--
-- Coordinates are in metres from the centre of the panel, x to the right and y up.

local clock = require 'src.clock'
local locations = require 'src.astro.locations'
local quiz = require 'src.quiz'
local settings = require 'src.settings'

local M = {
  WIDTH = 1.3,
  HEIGHT = .8,
  tab = 'Time'
}

local TOP, LEFT, RIGHT = M.HEIGHT / 2 - .035, -M.WIDTH / 2 + .045, M.WIDTH / 2 - .045
local GAP = .012

local tabs = { 'Time', 'Place', 'Sky', 'Extras', 'Quiz', 'Help' }
local days = { 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }
local months = { 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }

local desktopHelp = [[
Drag the sky to look around. Move the mouse over something to identify it.

space  pause      , .  speed      n  now
[ ]  hour      ; '  day      - =  star visibility
c  constellations      m  nebulae      t  names
z x  turn sky      l  next location
g  see through ground      h  hide panel]]

local questHelp = [[
Point the right controller at something to identify it. Trigger: press a button here.

Right stick:  time, flick up/down for a day, click for speed
Left stick:  turn sky, up/down for star visibility, click for names
A  pause    B  now    X  constellations    Y  see through ground
Left trigger  nebulae    Left grip  next location
Right grip:  click to hide or show this panel, hold to move it
(and push the stick to bring it closer or further away)]]

local function describeYear(year)
  return year > 0 and tostring(year) or (1 - year) .. ' BC'
end

local function describeOffset(hours)
  local minutes = math.floor(math.abs(hours) * 60 + .5)
  local text = ('UTC%s%d'):format(hours < 0 and '-' or '+', math.floor(minutes / 60))
  return minutes % 60 == 0 and text or ('%s:%02d'):format(text, minutes % 60)
end

local figureModes = { { 'all', 'All' }, { 'pointed', 'Where I point' }, { 'off', 'None' } }

-- Everything on the panel right now, as two lists.
--
-- widgets: { id, x, y, w, h, text, size, on, action, held } for a button. `on` highlights it, and
--   `held` makes the action repeat while pressed. The action is given how long it has been held,
--   in seconds. Sliders have `value` from 0 to 1 and `set(value)` instead of an action.
-- texts: { text, x, y, size, align, color }, with y at the top of the text
function M.build(isHeadset)
  local widgets, texts = {}, {}
  local place = settings.location()
  local now, offset = clock.civil(place)

  local function text(content, x, y, size, align, color)
    texts[#texts + 1] = { text = content, x = x, y = y, size = size, align = align or 'left', color = color or 'normal' }
  end

  local function button(id, label, x, y, w, h, action, options)
    local widget = options or {}
    widget.id, widget.text, widget.x, widget.y, widget.w, widget.h, widget.action = id, label, x, y, w, h, action
    widgets[#widgets + 1] = widget
  end

  -- A row of equal buttons filling the width from x1 to x2: { { id, label, action, options }, ... }
  local function row(y, h, x1, x2, items)
    local w = (x2 - x1 - GAP * (#items - 1)) / #items
    for i, item in ipairs(items) do
      button(item[1], item[2], x1 + w / 2 + (i - 1) * (w + GAP), y, w, h, item[3], item[4])
    end
  end

  -- Header
  text(('%d:%02d %s'):format((now.hour + 11) % 12 + 1, now.minute, now.hour < 12 and 'AM' or 'PM') .. '   '
    .. ('%s %s %d, %s'):format(days[now.weekday], months[now.month], now.day, describeYear(now.year)), LEFT, TOP, .062, 'left', 'bright')
  text(clock.describeSpeed(), RIGHT, TOP - .015, .038, 'right')
  text(place.name .. ', ' .. describeOffset(offset), LEFT, TOP - .078, .036)
  text(('Stars to magnitude %.1f, %s'):format(settings.limit, settings.surroundings()), RIGHT, TOP - .078, .036, 'right')

  local tabRow = {}
  for i, name in ipairs(tabs) do
    tabRow[i] = { 'tab ' .. name, name, function() M.tab = name end, { on = M.tab == name } }
  end
  row(TOP - .175, .07, LEFT, RIGHT, tabRow)

  local top = TOP - .235 -- of the space below the tabs
  local bottom = -M.HEIGHT / 2 + .04

  if M.tab == 'Time' then
    local fields = {
      { 'month', months[now.month], 'Month' },
      { 'day', tostring(now.day), 'Day' },
      { 'year', describeYear(now.year), 'Year' },
      { 'hour', ('%d %s'):format((now.hour + 11) % 12 + 1, now.hour < 12 and 'AM' or 'PM'), 'Hour' },
      { 'minute', ('%02d'):format(now.minute), 'Minute' }
    }
    local w = (RIGHT - LEFT - GAP * 4) / 5
    for i, field in ipairs(fields) do
      local x = LEFT + w / 2 + (i - 1) * (w + GAP)
      local function change(direction)
        return function(held)
          clock.adjust(field[1], direction * (field[1] == 'year' and held > 2.5 and 10 or 1), place)
        end
      end
      button('+' .. field[1], '+', x, top - .055, w, .075, change(1), { held = true, size = .06 })
      text(field[2], x, top - .115, .055, 'center', 'bright')
      text(field[3], x, top - .175, .026, 'center', 'dim')
      button('-' .. field[1], '-', x, top - .255, w, .075, change(-1), { held = true, size = .06 })
    end
    row(bottom + .04, .08, LEFT, RIGHT, {
      { 'now', 'Now', clock.now, { on = clock.live } },
      { 'tonight', 'Tonight', function() clock.tonight(place) end },
      { 'slower', 'Slower', function() clock.changeSpeed(-1) end },
      { 'pause', clock.paused and 'Resume' or 'Pause', clock.togglePause, { on = clock.paused } },
      { 'faster', 'Faster', function() clock.changeSpeed(1) end }
    })

  elseif M.tab == 'Place' then
    for line = 0, math.ceil(#locations / 4) - 1 do
      local items = {}
      for i = line * 4 + 1, math.min(line * 4 + 4, #locations) do
        local location = locations[i]
        items[#items + 1] = { 'place ' .. location.name, location.name, function() settings.setLocation(location) end,
          { on = location == place, size = .034 } }
      end
      row(top - .05 - line * (.066 + GAP), .066, LEFT, RIGHT, items)
    end
    -- Coordinates move by a tenth of a degree, then faster while held
    local function nudge(latitude, longitude)
      return function(held)
        local step = held > 4 and 5 or held > 1.5 and 1 or .1
        settings.setCoordinates(place.latitude + latitude * step, place.longitude + longitude * step)
      end
    end
    local y = bottom + .04
    local function coordinate(id, label, value, x1, down, up)
      button('-' .. id, '-', x1 + .05, y, .1, .08, down, { held = true, size = .06 })
      text(value, x1 + .2875, y + .034, .042, 'center', 'bright')
      text(label, x1 + .2875, y - .012, .026, 'center', 'dim')
      button('+' .. id, '+', x1 + .525, y, .1, .08, up, { held = true, size = .06 })
    end
    coordinate('latitude', 'Latitude', settings.describeLatitude(place.latitude), LEFT, nudge(-1, 0), nudge(1, 0))
    coordinate('longitude', 'Longitude', settings.describeLongitude(place.longitude), RIGHT - .575, nudge(0, -1), nudge(0, 1))

  elseif M.tab == 'Sky' then
    local middle = LEFT + .32 -- where the controls start, right of their names
    local function heading(label, y) text(label, LEFT, y + .02, .036) end
    local y = top - .05
    heading('Surroundings', y)
    text('city', middle, y + .016, .03, 'left', 'dim')
    text('dark', RIGHT, y + .016, .03, 'right', 'dim')
    widgets[#widgets + 1] = {
      id = 'limit', x = (middle + RIGHT) / 2, y = y, w = RIGHT - middle - .16, h = .07,
      value = 1 - settings.glow(),
      set = function(value) settings.limit = settings.LIMIT_MIN + value * (settings.LIMIT_MAX - settings.LIMIT_MIN) end
    }

    y = y - .1
    heading('Constellations', y)
    local items = {}
    for i, option in ipairs(figureModes) do
      items[i] = { 'figures ' .. option[1], option[2], function() settings.figures = option[1] end, { on = settings.figures == option[1] } }
    end
    row(y, .08, middle, RIGHT, items)

    y = y - .1
    heading('Show', y)
    items = {}
    for i, option in ipairs { { 'deepsky', 'Nebulae' }, { 'labels', 'Names' }, { 'seeThroughGround', 'Below horizon' } } do
      items[i] = { option[1], option[2], function() settings[option[1]] = not settings[option[1]] end, { on = settings[option[1]] } }
    end
    row(y, .08, middle, RIGHT, items)

    y = y - .1
    heading('Daylight', y)
    row(y, .08, middle, RIGHT, {
      { 'daylight off', 'Always night', function() settings.daylight = false end, { on = not settings.daylight } },
      { 'daylight on', 'Follow the Sun', function() settings.daylight = true end, { on = settings.daylight } }
    })

    y = y - .1
    heading('Turn the sky', y)
    local function turn(direction)
      return function() settings.heading = settings.heading - direction * math.rad(2) end
    end
    row(y, .08, middle, RIGHT, {
      { 'turn left', 'Left', turn(-1), { held = true } },
      { 'turn right', 'Right', turn(1), { held = true } },
      { 'turn reset', 'Reset', function() settings.heading = 0 end }
    })

  elseif M.tab == 'Extras' then
    local middle = LEFT + .32
    local y = top - .05
    text('Drawings', LEFT, y + .02, .036)
    local items = {}
    for i, option in ipairs(figureModes) do
      items[i] = { 'art ' .. option[1], option[2], function() settings.art = option[1] end, { on = settings.art == option[1] } }
    end
    row(y, .08, middle, RIGHT, items)

    y = y - .1
    text('Trees', LEFT, y + .02, .036)
    row(y, .08, middle, RIGHT, {
      { 'trees on', 'Show', function() settings.trees = true end, { on = settings.trees } },
      { 'trees off', 'Hide', function() settings.trees = false end, { on = not settings.trees } }
    })

    y = y - .1
    text('Night sounds', LEFT, y + .02, .036)
    text('off', middle, y + .016, .03, 'left', 'dim')
    text('loud', RIGHT, y + .016, .03, 'right', 'dim')
    widgets[#widgets + 1] = {
      id = 'volume', x = (middle + RIGHT) / 2, y = y, w = RIGHT - middle - .16, h = .07,
      value = settings.volume,
      set = function(value) settings.volume = value < .03 and 0 or value end
    }

  elseif M.tab == 'Quiz' then
    local y = top - .05
    local restart = function() if quiz.active then quiz.request = 'start' end end
    row(y, .08, LEFT, RIGHT, {
      { 'quiz find', 'Find it', function() quiz.mode = 'find' restart() end, { on = quiz.mode == 'find' } },
      { 'quiz name', 'Name it', function() quiz.mode = 'name' restart() end, { on = quiz.mode == 'name' } }
    })
    for line = 0, 1 do
      local items = {}
      for i = 1, 2 do
        local topic = quiz.topics[line * 2 + i]
        items[i] = { 'quiz ' .. topic[1], topic[2], function() quiz.topic = topic[1] restart() end, { on = quiz.topic == topic[1] } }
      end
      row(y - .1 - line * .092, .08, LEFT, RIGHT, items)
    end
    y = y - .3
    if quiz.active then
      row(y, .08, LEFT, RIGHT, {
        { 'quiz stop', 'Stop', function() quiz.request = 'stop' end },
        { 'quiz skip', quiz.answered and 'Next' or 'Skip', function() quiz.request = 'next' end },
        { 'quiz hint', 'Hint', function() quiz.hint = true end, { on = quiz.hint } }
      })
    else
      row(y, .08, LEFT, RIGHT, { { 'quiz start', 'Start', function() quiz.request = 'start' end } })
    end
    local status = quiz.mode == 'find' and 'You get a name and point at it in the sky.' or 'You see something in the sky and pick its name.'
    if quiz.asked > 0 then status = ('%d of %d right, %d in a row'):format(quiz.right, quiz.asked, quiz.streak) end
    text(status, 0, y - .065, .036, 'center', quiz.asked > 0 and 'bright' or 'normal')

  else
    text(isHeadset and questHelp or desktopHelp, LEFT, top - .02, .033)
  end

  return widgets, texts
end

-- The widget at a point on the panel
function M.at(widgets, x, y)
  for _, w in ipairs(widgets) do
    if math.abs(x - w.x) <= w.w / 2 and math.abs(y - w.y) <= w.h / 2 then return w end
  end
end

return M
