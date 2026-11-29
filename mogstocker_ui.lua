-- Mog Stocker's clickable window, drawn with Windower's `texts` library (the fallback backend; the
-- nui backend in mogstocker_nui.lua is used instead when its DLL is built and loads).
--
-- What the window shows comes from mogstocker_rows.lua. This file only draws it and handles the mouse:
-- moving (drag the title bar), scrolling (wheel or the bar on the right) and resizing (drag the
-- corner grip). mogstocker.lua loads it inside pcall, so a problem here cannot stop the automation.
--
-- Layout: one text object per row, in a monospace font. A click is mapped to a character column, and
-- each row lists which column ranges do what.
--
-- Smoothness: the mouse reports a move for nearly every pixel, so a move must cost almost nothing.
--   * dragging the window only changes the position of the rows, never their text;
--   * resizing changes the layout only when the size in characters or rows actually changes, and
--     at most about 30 times a second;
--   * the rows are built once and rebuilt only after a click or a change of page size;
--   * a text object is only touched if what it shows (text, position or color) has changed.
local texts = require('texts')
local rows_mod = require('mogstocker_rows')

local ui = {}
local api, R
local C = rows_mod.C
local model = {tab = 'auto', expanded = {}, cat = 1, page = 1}   -- what the player has opened or selected
local state = {open = false, scroll = 0, swallow_up = false, drag = nil, cw = 7, cw_known = false,
               body = nil, dirty = true, built_rows = nil, last_layout = 0}
local pool, last = {}, {}     -- text objects, and what each one currently shows
local view = {}               -- per displayed row: its clickable segments and length
local bar_info

local HEADER, ROW_H, PAD = 2, 18, 3
local MIN_COLS, MAX_COLS, MIN_ROWS, MAX_ROWS = 44, 130, 6, 40

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function body_rows() return clamp(api.settings.ui_rows or 18, MIN_ROWS, MAX_ROWS) end
local function cols() return clamp(api.settings.ui_cols or 66, MIN_COLS, MAX_COLS) end

local function new_row()
    return texts.new('', {
        pos = {x = 0, y = 0},
        text = {font = 'Consolas', size = 10, stroke = {width = 1, alpha = 160, red = 0, green = 0, blue = 0}},
        bg = {visible = true, alpha = 175, red = 10, green = 10, blue = 28},
        padding = PAD,
        flags = {draggable = false},
    })
end

-- touch a text object only if something about it changed
local function put(i, text, x, y, color)
    local t = pool[i]
    if not t then t = new_row(); pool[i] = t end
    local l = last[i]
    if not l then l = {}; last[i] = l end
    if l.text ~= text then t:text(text); l.text = text end
    if l.x ~= x or l.y ~= y then t:pos(x, y); l.x, l.y = x, y end
    if l.r ~= color[1] or l.g ~= color[2] or l.b ~= color[3] then
        t:color(color[1], color[2], color[3])
        l.r, l.g, l.b = color[1], color[2], color[3]
    end
    if not l.shown then t:show(); l.shown = true end
end

local function hide_from(first)
    for i = first, #pool do
        local l = last[i]
        if l and l.shown then pool[i]:hide(); l.shown = false end
        view[i] = nil
    end
end

-- the scroll bar occupies the last character of each body row: ^ at the top, v at the bottom, a
-- thumb (#) on a track (:) between them
local function scrollbar_glyphs(total, visible, scroll)
    local g = {}
    if total <= visible then
        for i = 1, visible do g[i] = ' ' end
        return g, nil
    end
    local track = visible - 2
    local max_scroll = total - visible
    local thumb = math.max(1, math.floor(track * visible / total))
    local start = math.floor((track - thumb) * scroll / max_scroll)
    g[1], g[visible] = '^', 'v'
    for i = 1, track do
        g[i + 1] = (i > start and i <= start + thumb) and '#' or ':'
    end
    return g, {track = track, thumb = thumb, start = start, max_scroll = max_scroll}
end

----------------------------------------------------------------------
-- building and laying out
----------------------------------------------------------------------
-- the body rows: rebuilt after a click (dirty) or when the page size changed (Curio tab)
local function build()
    local nbody = body_rows()
    if state.dirty or state.body == nil or (model.tab == 'curio' and state.built_rows ~= nbody) then
        state.body = (model.tab == 'curio') and R.curio(math.max(4, nbody - 3)) or R.auto()
        state.built_rows, state.dirty = nbody, false
    end
end

local function header_rows()
    local rows = {}
    rows[1] = rows_mod.line({
        {'MOG STOCKER   '},
        {model.tab == 'auto' and '[*Automation*]' or '[ Automation ]',
            function() model.tab = 'auto'; state.scroll = 0; state.dirty = true end},
        {' '},
        {model.tab == 'curio' and '[*Curio shop*]' or '[ Curio shop ]',
            function() model.tab = 'curio'; state.scroll = 0; state.dirty = true end},
        {'   '},
        {'[Close]', function() ui.hide() end},
    }, C.head)
    return rows
end

local function layout()
    if not state.open then return end
    local nbody, ncols = body_rows(), cols()
    local body = state.body
    local max_scroll = math.max(0, #body - nbody)
    state.scroll = clamp(state.scroll, 0, max_scroll)

    local rows = header_rows()
    local hint = 'Click a row to switch it. Drag the title bar to move.'
    if max_scroll > 0 then
        hint = ('Rows %d-%d of %d. Wheel or bar scrolls. '):format(
            state.scroll + 1, math.min(#body, state.scroll + nbody), #body) .. 'Drag the title bar to move.'
    end
    rows[2] = rows_mod.line({{hint}}, C.dim)
    for i = 1, nbody do
        rows[HEADER + i] = body[state.scroll + i] or rows_mod.line({{''}}, C.dim)
    end
    rows[HEADER + nbody + 1] = rows_mod.line({{'Drag the corner to resize:  '}}, C.dim)

    local glyphs
    glyphs, bar_info = scrollbar_glyphs(#body, nbody, state.scroll)

    local x, y = api.settings.ui_x, api.settings.ui_y
    for i, r in ipairs(rows) do
        local text = r.s
        if #text > ncols - 1 then text = text:sub(1, ncols - 1) end
        local bar = (i > HEADER and i <= HEADER + nbody) and glyphs[i - HEADER] or ' '
        local s = text .. string.rep(' ', ncols - 1 - #text) .. bar
        if i == #rows then
            local grip = ' [<=>] '                        -- the resize grip, in the last row's right corner
            s = s:sub(1, ncols - #grip) .. grip
        end
        put(i, s, x, y + (i - 1) * ROW_H, r.color or C.on)
        view[i] = {segs = r.segs, len = #s}
    end
    hide_from(#rows + 1)

    if not state.cw_known and last[1] and last[1].shown then
        local w = pool[1]:extents()                       -- the real character width, for click columns
        if w and w > 2 * PAD then state.cw = (w - 2 * PAD) / view[1].len; state.cw_known = true end
    end
    state.last_layout = os.clock()
end

local function render()
    if not state.open then return end
    build()
    layout()
end

-- dragging the window changes positions only: no text is rebuilt or re-sent
local function reposition()
    local x, y = api.settings.ui_x, api.settings.ui_y
    for i = 1, #view do
        local l = last[i]
        if l and l.shown then
            local ny = y + (i - 1) * ROW_H
            if l.x ~= x or l.y ~= ny then pool[i]:pos(x, ny); l.x, l.y = x, ny end
        end
    end
end

----------------------------------------------------------------------
-- mouse
----------------------------------------------------------------------
local function row_at(mx, my)
    for i = 1, #view do
        local t = pool[i]
        if t and t:hover(mx, my) then return i end
    end
end

local function col_at(mx) return math.floor((mx - api.settings.ui_x - PAD) / state.cw) end

local function click_row(i, mx, my)
    local col = col_at(mx)
    local nbody = body_rows()
    local last_row = HEADER + nbody + 1

    if i == last_row and col >= cols() - 7 then                -- the resize grip
        state.drag = {kind = 'resize'}
        return
    end
    if i > HEADER and i <= HEADER + nbody and col >= cols() - 1 and bar_info then   -- the scroll bar
        local r = i - HEADER
        if r == 1 then
            state.scroll = state.scroll - 3
        elseif r == nbody then
            state.scroll = state.scroll + 3
        else
            local t = r - 1
            if t <= bar_info.start then
                state.scroll = state.scroll - nbody
            elseif t > bar_info.start + bar_info.thumb then
                state.scroll = state.scroll + nbody
            else
                state.drag = {kind = 'thumb'}                  -- grab the thumb
            end
        end
        return
    end
    for _, seg in ipairs(view[i].segs) do                       -- a button or toggle on the row
        if col >= seg[1] and col < seg[2] then
            local ok, err = pcall(seg[3])
            if not ok then api.say('UI error: ' .. tostring(err)) end
            state.dirty = true                                  -- the click may have changed what is shown
            return
        end
    end
    if i == 1 then                                              -- the title bar: drag the window
        state.drag = {kind = 'window', ox = mx - api.settings.ui_x, oy = my - api.settings.ui_y}
    end
end

windower.register_event('mouse', function(kind, mx, my, delta, blocked)
    if not state.open then return end
    if kind == 0 then                                           -- mouse moved
        local d = state.drag
        if not d then return end
        if d.kind == 'window' then
            local nx, ny = math.max(0, mx - d.ox), math.max(0, my - d.oy)
            if nx ~= api.settings.ui_x or ny ~= api.settings.ui_y then
                api.settings.ui_x, api.settings.ui_y = nx, ny
                reposition()
            end
        elseif d.kind == 'resize' then
            local nc = clamp(math.floor((mx - api.settings.ui_x - PAD) / state.cw) + 1, MIN_COLS, MAX_COLS)
            local nr = clamp(math.floor((my - api.settings.ui_y) / ROW_H) - HEADER, MIN_ROWS, MAX_ROWS)
            -- only when the size in characters or rows changed, and not more than ~30 times a second
            if (nc ~= api.settings.ui_cols or nr ~= api.settings.ui_rows) and os.clock() - state.last_layout > 0.03 then
                api.settings.ui_cols, api.settings.ui_rows = nc, nr
                render()
            end
        elseif d.kind == 'thumb' and bar_info then
            local top = api.settings.ui_y + (HEADER + 1) * ROW_H     -- first track row
            local frac = (my - top) / (bar_info.track * ROW_H)
            local ns = math.floor(clamp(frac, 0, 1) * bar_info.max_scroll + 0.5)
            if ns ~= state.scroll then state.scroll = ns; layout() end
        end
        return true
    elseif blocked then
        return
    elseif kind == 1 then                                       -- left button down
        local i = row_at(mx, my)
        if i then
            click_row(i, mx, my)
            render()
            state.swallow_up = true
            return true                                         -- keep the click away from the game
        end
    elseif kind == 2 then                                       -- left button up
        if state.drag then
            local was = state.drag.kind
            state.drag = nil
            if was == 'resize' then render() end                -- settle on the final size
            api.settings:save()                                 -- remember the new position and size
        end
        if state.swallow_up then
            state.swallow_up = false
            return true
        end
    elseif kind == 7 then                                       -- wheel
        if row_at(mx, my) then
            state.scroll = state.scroll - (delta > 0 and 3 or -3)
            layout()
            return true
        end
    end
end)

----------------------------------------------------------------------
-- public
----------------------------------------------------------------------
function ui.init(a)
    api = a
    R = rows_mod.new(a, model)
end

function ui.show()
    state.open, state.dirty = true, true
    render()
end

function ui.hide()
    state.open, state.drag = false, nil
    hide_from(1)
end

function ui.toggle()
    if state.open then ui.hide() else ui.show() end
end

function ui.refresh()
    if state.open then state.dirty = true; render() end
end

function ui.destroy()
    for _, t in ipairs(pool) do t:destroy() end
    pool, last, view = {}, {}, {}
end

windower.register_event('unload', function() ui.destroy() end)

return ui
