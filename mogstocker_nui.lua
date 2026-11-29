-- Mog Stocker's window drawn with the nui library: the game's own window frame (in whichever style the
-- player chose) and its own text font.
--
-- This backend needs libs/_mogstocker.dll, built from plugin/ (see plugin/README.md). Without it the
-- module reports `available = false` and mogstocker.lua uses the `texts` window (mogstocker_ui.lua)
-- instead, so nothing depends on the build.
--
-- nui only draws; input is ours. What the window shows comes from mogstocker_rows.lua, the same rows
-- the texts backend draws. Here each part of a row is placed by its measured width in the game's font
-- (columns line up because the model gives parts a column in character cells), and a click is matched
-- against those measured boxes.
--
-- Four layers, all in window-local coordinates and moved with layer_pos (which re-places a layer
-- without re-sending it, so dragging and scrolling cost almost nothing):
--   1 the window frame and footer   2 the tab row and hint   3 the body rows (all of them, clipped)
--   4 the scroll bar and the resize grip
local M = {available = false}

local ok_load, nui = pcall(function()
    package.cpath = windower.addon_path:gsub('\\', '/') .. 'libs/?.dll;' .. package.cpath
    return require('_mogstocker')
end)
if not ok_load or type(nui) ~= 'table' then
    M.reason = tostring(nui)
    function M.dead() return true end
    return M
end
M.available = true

local rows_mod = require('mogstocker_rows')
local C = rows_mod.C

local api, R
local model = {tab = 'auto', expanded = {}, cat = 1, page = 1}
local S = {open = false, started = false, dead = false, said = false, next_try = 0, uiscale = 1,
           moji = nil, scroll = 0, drag = nil, swallow_up = false,
           header = nil, body = nil, body_h_total = 0, bar = nil}

local ROW_H, PAD, SB_W, TITLE_H = 20, 12, 14, 30
local HDR_Y = TITLE_H + 6
local BODY_TOP = HDR_Y + 2 * ROW_H + 6
local FOOTER_H = 28
local MIN_W, MAX_W, MIN_H, MAX_H = 360, 1100, 260, 900

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function px(n) return ('%d'):format(n >= 0 and n + 0.5 or n - 0.5) end
local function hex(c, a) return ('%02X%02X%02X%02X'):format(c[1], c[2], c[3], a or 255) end

local function geo()
    local s = api.settings
    local w, h = clamp(s.ui_w or 520, MIN_W, MAX_W), clamp(s.ui_h or 460, MIN_H, MAX_H)
    return {x = math.max(0, s.ui_x), y = math.max(0, s.ui_y), w = w, h = h,
            body_w = w - 2 * PAD - SB_W - 4, body_h = h - BODY_TOP - FOOTER_H}
end

----------------------------------------------------------------------
-- measuring text in the game's font
----------------------------------------------------------------------
local function adv(byte)
    if byte < 0x20 or byte > 0x7F then byte = 0x3F end
    return S.moji[byte - 0x1F] or 6
end

local function text_w(s)
    local w = 0
    for i = 1, #s do w = w + adv(s:byte(i)) end
    return w
end

local function cell() return adv(0x30) end      -- a digit: the width of one character cell

local function fit(s, max_w)
    while #s > 1 and text_w(s) > max_w do s = s:sub(1, #s - 1) end
    return s
end

-- place each part of a row: its text, left edge and right edge in pixels, and what a click does
local function lay_out(row)
    local c, x, out = cell(), 0, {}
    for _, p in ipairs(row.parts) do
        local text = p.n or p[1]
        if p.fit then text = fit(text, p.fit * c) end
        local w = text_w(text)
        local x0 = x
        if p.rcol then x0 = p.rcol * c - w elseif p.col then x0 = p.col * c end
        out[#out + 1] = {text = text, x0 = x0, x1 = x0 + w, fn = p[2]}
        x = x0 + w
    end
    return out
end

----------------------------------------------------------------------
-- layers
----------------------------------------------------------------------
local function add(buf, ...) buf[#buf + 1] = table.concat({...}, '\t') end

local function send(id, z, buf)
    if #buf == 0 then nui.layer(id) else nui.layer(id, z, table.concat(buf, '\n')) end
end

local function text_cmds(buf, rows, laid, top, color_of)
    for i, row in ipairs(rows) do
        local y = top + (i - 1) * ROW_H + 2
        for _, p in ipairs(laid[i]) do
            if p.text:find('%S') then
                add(buf, 'T', px(p.x0), px(y), hex(color_of(row)), p.text)
            end
        end
    end
end

local function build_frame(g)
    local buf = {}
    add(buf, 'W', '0', '0', px(g.w), px(g.h), 'Mog Stocker', '1')
    add(buf, 'T', px(PAD), px(g.h - FOOTER_H + 6), hex(C.dim), 'Drag the title bar to move, the corner to resize.')
    send(1, 1, buf)
end

local function header_rows()
    local tabs = rows_mod.line({
        {model.tab == 'auto' and '[*Automation*]' or '[ Automation ]',
            function() model.tab = 'auto'; S.scroll = 0; S.dirty = true end},
        {'  '},
        {model.tab == 'curio' and '[*Curio shop*]' or '[ Curio shop ]',
            function() model.tab = 'curio'; S.scroll = 0; S.dirty = true end},
        {'  '},
        {'[Close]', function() M.hide() end},
    }, C.head)
    local hint = rows_mod.line({{'Click a row to switch it on or off. The wheel scrolls.'}}, C.dim)
    return {tabs, hint}
end

local function build_header()
    local rows = header_rows()
    S.header = {rows = rows, laid = {}}
    for i, r in ipairs(rows) do S.header.laid[i] = lay_out(r) end
    local buf = {}
    text_cmds(buf, rows, S.header.laid, HDR_Y, function(r) return r.color or C.on end)
    send(2, 2, buf)
end

local function build_body()
    local rows = (model.tab == 'curio') and R.curio(nil) or R.auto()
    S.body = {rows = rows, laid = {}}
    for i, r in ipairs(rows) do S.body.laid[i] = lay_out(r) end
    local buf = {}
    text_cmds(buf, rows, S.body.laid, 0, function(r) return r.color or C.on end)
    send(3, 3, buf)
    S.body_h_total = #rows * ROW_H
    S.dirty = false
end

local function max_scroll(g) return math.max(0, S.body_h_total - g.body_h) end

-- the scroll bar (a track and a thumb) and the resize grip
local function build_overlay(g)
    local buf = {}
    local ms = max_scroll(g)
    S.bar = nil
    if ms > 0 then
        local x0 = g.w - PAD - SB_W
        local thumb = math.max(24, g.body_h * g.body_h / S.body_h_total)
        local top = BODY_TOP + (g.body_h - thumb) * S.scroll / ms
        add(buf, 'R', px(x0), px(BODY_TOP), px(x0 + SB_W - 4), px(BODY_TOP + g.body_h), 'FFFFFF22')
        add(buf, 'R', px(x0), px(top), px(x0 + SB_W - 4), px(top + thumb), 'FFFFFFA0')
        S.bar = {x0 = x0, x1 = x0 + SB_W - 4, top = top, thumb = thumb, track_h = g.body_h}
    end
    for i = 0, 2 do                                  -- three small steps, bottom-right
        local s = 4 + i * 5
        add(buf, 'R', px(g.w - 6 - s), px(g.h - 6), px(g.w - 6 - s + 3), px(g.h - 3), 'FFFFFFC0')
        add(buf, 'R', px(g.w - 6), px(g.h - 6 - s), px(g.w - 3), px(g.h - 6 - s + 3), 'FFFFFFC0')
    end
    send(4, 4, buf)
end

-- put the layers where the window is; the body is scrolled and clipped to its area
local function place(g)
    nui.layer_pos(1, g.x, g.y)
    nui.layer_pos(2, g.x, g.y)
    nui.layer_pos(4, g.x, g.y)
    local oy = g.y + BODY_TOP - S.scroll
    nui.layer_pos(3, g.x + PAD, oy, 0, S.scroll, g.body_w, S.scroll + g.body_h)
end

local function redraw(full)
    local g = geo()
    if full or S.dirty or not S.body then   -- the tab row is rebuilt with the body: a click may switch tabs
        build_header()
        build_body()
    end
    S.scroll = clamp(S.scroll, 0, max_scroll(g))
    build_frame(g)
    build_overlay(g)
    place(g)
end

----------------------------------------------------------------------
-- starting nui (the hook may not be ready at load time: retry quietly)
----------------------------------------------------------------------
local function try_start()
    if S.started then return true end
    if S.dead or os.clock() < S.next_try then return false end
    local ok, msg, retry = nui.start()
    if ok then
        S.started = true
        local ws = windower.get_windower_settings()
        nui.screen(ws.x_res, ws.y_res)
        S.uiscale = ws.x_res / ws.ui_x_res
        local t = nui.wtread()
        if t then nui.wintype(t) end
        S.moji = nui.metrics().moji
        return true
    end
    if retry then
        S.next_try = os.clock() + retry / 1000
        if not S.said then S.said = true; api.say('nui is waiting for the game to finish loading (will retry).') end
    else
        S.dead, S.reason = true, msg
        api.say('nui could not start: ' .. tostring(msg) .. '. Using the plain window instead.')
    end
    return false
end

windower.register_event('prerender', function()
    if S.open and not S.started and not S.dead then
        if try_start() then redraw(true) end
    end
end)

----------------------------------------------------------------------
-- mouse (positions arrive in UI pixels; nui draws in window pixels)
----------------------------------------------------------------------
local function to_lua(mx, my) return mx * S.uiscale, my * S.uiscale end

local function in_window(g, lx, ly) return lx >= g.x and lx < g.x + g.w and ly >= g.y and ly < g.y + g.h end

local function click_parts(laid_row, lx_local)
    for _, p in ipairs(laid_row) do
        if p.fn and lx_local >= p.x0 and lx_local < p.x1 then
            local ok, err = pcall(p.fn)
            if not ok then api.say('UI error: ' .. tostring(err)) end
            S.dirty = true                                  -- the click may have changed what is shown
            return true
        end
    end
    return false
end

local function on_down(g, lx, ly)
    local wx, wy = lx - g.x, ly - g.y
    if wx > g.w - 22 and wy > g.h - 22 then                       -- the resize grip
        S.drag = {kind = 'resize'}
    elseif wy < TITLE_H then                                       -- the title bar
        S.drag = {kind = 'window', ox = wx, oy = wy}
    elseif S.bar and wx >= S.bar.x0 and wx <= S.bar.x1 and wy >= BODY_TOP and wy < BODY_TOP + g.body_h then
        if wy >= S.bar.top and wy < S.bar.top + S.bar.thumb then   -- grab the thumb
            S.drag = {kind = 'thumb', off = wy - S.bar.top}
        else                                                       -- the track: a page up or down
            S.scroll = S.scroll + (wy < S.bar.top and -g.body_h or g.body_h)
        end
    elseif wy >= HDR_Y and wy < HDR_Y + ROW_H then                 -- the tab row
        click_parts(S.header.laid[1], wx)
    elseif wy >= BODY_TOP and wy < BODY_TOP + g.body_h and wx >= PAD and wx < PAD + g.body_w then
        local row = math.floor((wy - BODY_TOP + S.scroll) / ROW_H) + 1
        if S.body.laid[row] then click_parts(S.body.laid[row], wx - PAD) end
    end
end

windower.register_event('mouse', function(kind, mx, my, delta, blocked)
    if not S.open or not S.started then return end
    local lx, ly = to_lua(mx, my)
    local g = geo()
    if kind == 0 then                                              -- moved
        local d = S.drag
        if not d then return end
        if d.kind == 'window' then
            api.settings.ui_x, api.settings.ui_y = math.max(0, lx - d.ox), math.max(0, ly - d.oy)
            place(geo())                                           -- only re-places the layers
        elseif d.kind == 'resize' then
            local nw = clamp(math.floor(lx - g.x + 4), MIN_W, MAX_W)
            local nh = clamp(math.floor(ly - g.y + 4), MIN_H, MAX_H)
            if nw ~= g.w or nh ~= g.h then
                api.settings.ui_w, api.settings.ui_h = nw, nh
                redraw(false)
            end
        elseif d.kind == 'thumb' and S.bar then
            local ms = max_scroll(g)
            local frac = (ly - g.y - d.off - BODY_TOP) / math.max(1, g.body_h - S.bar.thumb)
            S.scroll = math.floor(clamp(frac, 0, 1) * ms + 0.5)
            build_overlay(g)
            place(g)
        end
        return true
    elseif blocked then
        return
    elseif kind == 1 then                                          -- left button down
        if in_window(g, lx, ly) then
            on_down(g, lx, ly)
            redraw(false)
            S.swallow_up = true
            return true
        end
    elseif kind == 2 then                                          -- left button up
        if S.drag then
            S.drag = nil
            api.settings:save()                                    -- remember position and size
        end
        if S.swallow_up then S.swallow_up = false; return true end
    elseif kind == 7 then                                          -- wheel
        if in_window(g, lx, ly) then
            S.scroll = clamp(S.scroll - (delta > 0 and 3 or -3) * ROW_H, 0, max_scroll(g))
            build_overlay(g)
            place(g)
            return true
        end
    end
end)

----------------------------------------------------------------------
-- public (the same shape as the texts backend)
----------------------------------------------------------------------
function M.init(a)
    api = a
    R = rows_mod.new(a, model)
end

function M.dead() return S.dead end

function M.show()
    S.open, S.dirty = true, true
    if try_start() then redraw(true) end
end

function M.hide()
    S.open, S.drag = false, nil
    if S.started then
        for id = 1, 4 do nui.layer(id) end
    end
end

function M.toggle()
    if S.open then M.hide() else M.show() end
end

function M.refresh()
    if S.open and S.started then S.dirty = true; redraw(true) end
end

function M.status()
    return S.started and nui.status() or {running = false, message = S.reason or 'not started'}
end

function M.destroy()
    if S.started then pcall(nui.stop) end
end

windower.register_event('unload', function() M.destroy() end)

return M
