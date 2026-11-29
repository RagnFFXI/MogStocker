-- Mog Stocker's clickable window (Windower `texts` library).
--
-- Two tabs: Automation (what to fetch automatically) and Curio shop (the catalog, with how many
-- stacks of each item to keep). Open it with //ms ui. Everything here only edits the same lists,
-- toggles and settings that the //ms commands edit; mogstocker.lua loads this file inside pcall,
-- so a problem in the window cannot stop the automation.
--
-- Layout: one text object per row, in a monospace font. A click is mapped to a character column, and
-- each row lists which column ranges do what.
local texts = require('texts')

local ui = {}
local api
local state = {open = false, tab = 'auto', scroll = 0, expanded = {}, cat = 1, page = 1, swallow_up = false,
             drag = nil, cw = 7}
local pool, view = {}, {}

local HEADER, ROW_H, PAD = 2, 18, 3
local MIN_COLS, MAX_COLS, MIN_ROWS, MAX_ROWS = 44, 130, 6, 40

-- the window's size is the player's to change (drag the grip in the bottom corner): the rows of body
-- text it shows and the characters per row, both kept in settings
local function body_rows() return math.max(MIN_ROWS, math.min(MAX_ROWS, api.settings.ui_rows or 18)) end
local function cols() return math.max(MIN_COLS, math.min(MAX_COLS, api.settings.ui_cols or 66)) end
local C = {
    on   = {130, 255, 150},
    off  = {175, 175, 175},
    head = {255, 220, 120},
    dim  = {130, 130, 150},
    warn = {255, 150, 120},
}

local function new_row()
    return texts.new('', {
        pos = {x = 0, y = 0},
        text = {font = 'Consolas', size = 10, stroke = {width = 1, alpha = 160, red = 0, green = 0, blue = 0}},
        bg = {visible = true, alpha = 175, red = 10, green = 10, blue = 28},
        padding = PAD,
        flags = {draggable = false},
    })
end

-- a row: parts = {{text, click_function_or_nil}, ...}
local function line(parts, color)
    local s, segs = '', {}
    for _, p in ipairs(parts) do
        local from = #s
        s = s .. p[1]
        if p[2] then segs[#segs + 1] = {from, #s, p[2]} end
    end
    return {s = s, segs = segs, color = color}
end

local function check(on) return on and '[x] ' or '[ ] ' end

local function member(list, name)
    for i, n in ipairs(list) do
        if api.norm(n) == api.norm(name) then return i end
    end
end

local function toggle_member(list, name, save)
    local i = member(list, name)
    if i then table.remove(list, i) else list[#list + 1] = name end
    save()
end

----------------------------------------------------------------------
-- rows for the Automation tab
----------------------------------------------------------------------
local function toggle_row(key, label)
    local on = api.toggle_get(key)
    local f = function() api.toggle_set(key, not on) end
    return line({{check(on), f}, {label, f}}, on and C.on or C.off)
end

-- a master toggle plus a collapsible list of choices (gems, orbs, Delve colors)
local function list_rows(rows, key, title, names, list, save)
    local on = api.toggle_get(key)
    local flip = function() api.toggle_set(key, not on) end
    local open = state.expanded[key]
    local expand = function() state.expanded[key] = not open end
    rows[#rows + 1] = line({{check(on), flip}, {title, flip},
        {('  (%d chosen)  '):format(#list)}, {open and '[-] hide' or '[+] choose', expand}},
        on and C.on or C.off)
    if open then
        for _, name in ipairs(names) do
            local chosen = member(list, name) ~= nil
            local f = function() toggle_member(list, name, save) end
            rows[#rows + 1] = line({{'      '}, {check(chosen), f}, {name, f}}, chosen and C.on or C.off)
        end
    end
end

local function auto_rows()
    local rows = {}
    rows[#rows + 1] = line({{'KEY ITEMS: fetched automatically when you are near the NPC'}}, C.head)
    rows[#rows + 1] = toggle_row('moglophone',  'Moglophone: Pilgrim Moogle, Rabao (every 21 h)')
    rows[#rows + 1] = toggle_row('moglophone2', 'Moglophone II: keep 3 (3,000 segments each)')
    rows[#rows + 1] = toggle_row('canteen',     'Mystical canteen: Incantrix, Reisenjima (3 stored)')
    rows[#rows + 1] = toggle_row('sinister',    'Sinister Reign: Macabre simulacrum, Malobra')
    rows[#rows + 1] = toggle_row('wildskeeper', 'Wildskeeper Reives: all six items, Dimmian')
    rows[#rows + 1] = line({{'CHOOSE WHAT YOU WANT (click [+ choose] to open a list)'}}, C.head)
    list_rows(rows, 'delve', 'Delve planchettes (Anomaly Expert)', api.delve_colors, api.delves, api.save_delves)
    list_rows(rows, 'gems', 'Phantom gems (merit points)', api.gem_names(), api.gems, api.save_gems)
    rows[#rows + 1] = line({{'SHAMI, PORT JEUNO'}}, C.head)
    rows[#rows + 1] = toggle_row('deposit', 'Deposit seals and crests automatically')
    local orb_names = {}
    for _, o in ipairs(api.orb_list) do orb_names[#orb_names + 1] = o.name end
    list_rows(rows, 'orbs', 'Buy orbs with the stored seals', orb_names, api.orbs, api.save_orbs)
    rows[#rows + 1] = line({{'OTHER'}}, C.head)
    rows[#rows + 1] = toggle_row('limbus', 'Limbus ??? : click once a week for the Apollyon / Temenos Code')
    local mode = api.settings.unm_mode
    local parts = {{'Unity NM objectives:  '}}
    for _, m in ipairs({'junction', 'zone', 'off'}) do
        parts[#parts + 1] = {(mode == m and '[*%s*]' or '[ %s ]'):format(m),
                             function() api.settings.unm_mode = m; api.settings:save() end}
        parts[#parts + 1] = {' '}
    end
    rows[#rows + 1] = line(parts, mode == 'off' and C.off or C.on)
    local cleanup = api.settings.unm_cleanup
    local cf = function() api.settings.unm_cleanup = not cleanup; api.settings:save() end
    rows[#rows + 1] = line({{'      '}, {check(cleanup), cf}, {'cancel those objectives again after you zone', cf}},
        cleanup and C.on or C.off)
    return rows
end

----------------------------------------------------------------------
-- rows for the Curio shop tab
----------------------------------------------------------------------
local function set_stacks(name, n)
    n = math.max(0, math.min(99, n))
    if n == 0 then api.stock[name] = nil else api.stock[name] = {enabled = true, stacks = n} end
    api.save_stock()
end

local function curio_rows()
    local rows = {}
    local on = api.toggle_get('curio')
    local flip = function() api.toggle_set('curio', not on) end
    rows[#rows + 1] = line({{check(on), flip}, {'Curio shop: keep the items below stocked', flip},
        {on and '' or '   (off: nothing is bought)'}}, on and C.on or C.warn)

    local parts = {{'Menu category:  '}}
    for c = 1, 4 do
        parts[#parts + 1] = {(state.cat == c and '[*%d*]' or '[ %d ]'):format(c),
                             function() state.cat = c; state.page = 1 end}
        parts[#parts + 1] = {' '}
    end
    rows[#rows + 1] = line(parts, C.head)

    local items = {}
    for id, e in pairs(api.curio_catalog) do
        if e.option == state.cat then
            local it = api.res.items[id]
            if it then items[#items + 1] = {name = it.en, price = e.price} end
        end
    end
    table.sort(items, function(a, b) return a.name < b.name end)

    local per = math.max(4, body_rows() - 3)
    local pages = math.max(1, math.ceil(#items / per))
    state.page = math.max(1, math.min(pages, state.page))
    rows[#rows + 1] = line({{'[< prev]', function() state.page = state.page - 1 end},
        {('   page %d of %d, %d items   '):format(state.page, pages, #items)},
        {'[next >]', function() state.page = state.page + 1 end}}, C.head)

    for i = (state.page - 1) * per + 1, math.min(#items, state.page * per) do
        local it = items[i]
        local st = api.stock[it.name]
        local n = st and st.stacks or 0
        local enabled = st ~= nil and st.enabled ~= false
        local function flip_item()
            if st then st.enabled = not enabled; api.save_stock() else set_stacks(it.name, 1) end
        end
        local label = it.name
        if #label > 30 then label = label:sub(1, 30) end
        rows[#rows + 1] = line({
            {check(enabled), flip_item},
            {('%-31s'):format(label), flip_item},
            {'[-]', function() set_stacks(it.name, n - 1) end},
            {('%3d '):format(n)},
            {'[+]', function() set_stacks(it.name, n + 1) end},
            {('  stacks   %6d gil'):format(it.price)},
        }, enabled and C.on or (n > 0 and C.off or C.dim))
    end
    return rows
end

----------------------------------------------------------------------
-- drawing and clicks
----------------------------------------------------------------------
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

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

local bar_info

local function render()
    if not state.open then return end
    local nbody, ncols = body_rows(), cols()
    local body = (state.tab == 'curio') and curio_rows() or auto_rows()
    local max_scroll = math.max(0, #body - nbody)
    state.scroll = clamp(state.scroll, 0, max_scroll)

    local rows = {}
    rows[1] = line({
        {'MOG STOCKER   '},
        {state.tab == 'auto' and '[*Automation*]' or '[ Automation ]', function() state.tab = 'auto'; state.scroll = 0 end},
        {' '},
        {state.tab == 'curio' and '[*Curio shop*]' or '[ Curio shop ]', function() state.tab = 'curio'; state.scroll = 0 end},
        {'   '},
        {'[Close]', function() ui.hide() end},
    }, C.head)
    local hint = 'Click a row to switch it. Drag the title bar to move.'
    if max_scroll > 0 then
        hint = ('Rows %d-%d of %d. Wheel or bar scrolls. '):format(
            state.scroll + 1, math.min(#body, state.scroll + nbody), #body) .. 'Drag the title bar to move.'
    end
    rows[2] = line({{hint}}, C.dim)
    for i = 1, nbody do
        rows[HEADER + i] = body[state.scroll + i] or line({{''}}, C.dim)
    end
    rows[HEADER + nbody + 1] = line({{'Drag the corner to resize:  '}, {'[<=>]', function() end}}, C.dim)

    local glyphs
    glyphs, bar_info = scrollbar_glyphs(#body, nbody, state.scroll)

    local x, y = api.settings.ui_x, api.settings.ui_y
    for i, r in ipairs(rows) do
        pool[i] = pool[i] or new_row()
        local t = pool[i]
        local text = r.s
        if #text > ncols - 1 then text = text:sub(1, ncols - 1) end
        local bar = (i > HEADER and i <= HEADER + nbody) and glyphs[i - HEADER] or ' '
        local s = text .. string.rep(' ', ncols - 1 - #text) .. bar
        if i == #rows then
            -- the resize grip sits in the right-hand corner of the last row
            local grip = ' [<=>] '
            s = s:sub(1, ncols - #grip) .. grip
        end
        t:text(s)
        t:pos(x, y + (i - 1) * ROW_H)
        local col = r.color or C.on
        t:color(col[1], col[2], col[3])
        t:show()
        view[i] = {segs = r.segs, len = #s}
    end
    for i = #rows + 1, #pool do pool[i]:hide(); view[i] = nil end

    -- the real character width, for turning clicks into columns
    local w = pool[1]:extents()
    if w and w > 2 * PAD then state.cw = (w - 2 * PAD) / view[1].len end
end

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
    local last = HEADER + nbody + 1

    if i == last and col >= cols() - 7 then                    -- the resize grip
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
            api.settings.ui_x = math.max(0, mx - d.ox)
            api.settings.ui_y = math.max(0, my - d.oy)
        elseif d.kind == 'resize' then
            api.settings.ui_cols = clamp(math.floor((mx - api.settings.ui_x - PAD) / state.cw) + 1, MIN_COLS, MAX_COLS)
            api.settings.ui_rows = clamp(math.floor((my - api.settings.ui_y) / ROW_H) - HEADER, MIN_ROWS, MAX_ROWS)
        elseif d.kind == 'thumb' and bar_info then
            local top = api.settings.ui_y + (HEADER + 1) * ROW_H     -- first track row
            local frac = (my - top) / (bar_info.track * ROW_H)
            state.scroll = math.floor(clamp(frac, 0, 1) * bar_info.max_scroll + 0.5)
        end
        render()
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
            state.drag = nil
            api.settings:save()                                 -- remember the new position and size
        end
        if state.swallow_up then
            state.swallow_up = false
            return true
        end
    elseif kind == 7 then                                       -- wheel
        if row_at(mx, my) then
            state.scroll = state.scroll - (delta > 0 and 3 or -3)
            render()
            return true
        end
    end
end)

----------------------------------------------------------------------
-- public
----------------------------------------------------------------------
function ui.init(a) api = a end

function ui.show()
    state.open = true
    render()
end

function ui.hide()
    state.open = false
    state.drag = nil
    for _, t in ipairs(pool) do t:hide() end
end

function ui.toggle()
    if state.open then ui.hide() else ui.show() end
end

function ui.refresh()
    if state.open then render() end
end

function ui.destroy()
    for _, t in ipairs(pool) do t:destroy() end
    pool = {}
end

windower.register_event('unload', function() ui.destroy() end)

return ui
