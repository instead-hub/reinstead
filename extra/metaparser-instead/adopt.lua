require 'theme'
require "events"

local function resize(w, h)
  local pad = theme.get 'scr.gfx.pad'
  local fh = theme.get 'win.fnt.size'
  local inv_h = fh * 5
  theme.inv.geom(pad, h - inv_h, w - 4*pad, inv_h)
  theme.win.geom(pad, pad, w - 4*pad, h - inv_h - 2*pad)
  theme.set('menu.button.x', w)
  theme.set('menu.button.y', h)
end

function instead:onevent(ev)
  if ev == "resize" then
    resize(tonumber(theme.get 'scr.w'), tonumber(theme.get 'scr.h'))
    return std.nop()
  end
  return nil, false
end
