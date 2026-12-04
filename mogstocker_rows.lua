-- What the Mog Stocker window shows, independent of how it is drawn.
--
-- Both backends (mogstocker_ui.lua, drawn with Windower's `texts`, and mogstocker_nui.lua, drawn with
-- the nui library) ask this module for rows and draw them. A row is
--     {s = 'text of the whole row', segs = {{from, to, fn}, ...}, parts = {...}, color = {r, g, b}}
-- `s` and `segs` (character ranges that react to a click) serve the monospace backend. `parts` serve
-- the pixel backend: each part is {text, fn, col = start column, rcol = right-edge column, n = text
-- for the pixel backend}, with columns counted in character cells, so the two backends lay out the
-- same rows. Clicking a part calls fn(); the backend then asks for the rows again.
local M = {}

M.C = {
    on   = {130, 255, 150},
    off  = {175, 175, 175},
    head = {255, 220, 120},
    dim  = {130, 130, 150},
    warn = {255, 150, 120},
}
local C = M.C

local function line(parts, color)
    local s, segs = '', {}
    for _, p in ipairs(parts) do
        local from = #s
        s = s .. p[1]
        if p[2] then segs[#segs + 1] = {from, #s, p[2]} end
    end
    return {s = s, segs = segs, parts = parts, color = color}
end
M.line = line

local function check(on) return on and '[x] ' or '[ ] ' end

-- st: {tab, expanded = {}, cat, page}: what the player has opened or selected in the window
function M.new(api, st)
    local R = {}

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

    ------------------------------------------------------------------
    -- Automation tab
    ------------------------------------------------------------------
    local function toggle_row(key, label)
        local on = api.toggle_get(key)
        local f = function() api.toggle_set(key, not on) end
        return line({{check(on), f}, {label, f}}, on and C.on or C.off)
    end

    -- a master toggle plus a collapsible list of choices (gems, orbs, Delve colors)
    local function list_rows(rows, key, title, names, list, save, label_of)
        local on = api.toggle_get(key)
        local flip = function() api.toggle_set(key, not on) end
        local open = st.expanded[key]
        local expand = function() st.expanded[key] = not open end
        rows[#rows + 1] = line({{check(on), flip}, {title, flip},
            {('  (%d chosen)  '):format(#list)}, {open and '[-] hide' or '[+] choose', expand}},
            on and C.on or C.off)
        if open then
            for _, name in ipairs(names) do
                local chosen = member(list, name) ~= nil
                local f = function() toggle_member(list, name, save) end
                rows[#rows + 1] = line({{'      '}, {check(chosen), f}, {label_of and label_of(name) or name, f}},
                chosen and C.on or C.off)
            end
        end
    end

    function R.auto()
        local rows = {}
        local enabled = api.settings.enabled
        local ef = function() api.settings.enabled = not enabled; api.settings:save() end
        rows[#rows + 1] = line({{check(enabled), ef}, {'Mog Stocker automation (//ms on, //ms off)', ef},
            {enabled and '' or '   (off: nothing is fetched)'}}, enabled and C.on or C.warn)
        if api.is_paused() then
            rows[#rows + 1] = line({{'[Resume]', function() api.resume() end},
                {'  paused (a Curio order needed room in your bag)'}}, C.warn)
        end
        rows[#rows + 1] = line({{'KEY ITEMS: fetched automatically when you are near the NPC'}}, C.head)
        rows[#rows + 1] = toggle_row('moglophone',  'Moglophone: Pilgrim Moogle, Rabao (every 21 h)')
        rows[#rows + 1] = toggle_row('moglophone2', 'Moglophone II: keep 3 (3,000 segments each)')
        rows[#rows + 1] = toggle_row('canteen',     'Mystical canteen: Incantrix, Reisenjima (3 stored)')
        rows[#rows + 1] = toggle_row('sinister',    'Sinister Reign: Macabre simulacrum, Malobra')
        rows[#rows + 1] = toggle_row('wildskeeper', 'Wildskeeper Reives: all six items, Dimmian')
        rows[#rows + 1] = line({{'CHOOSE WHAT YOU WANT (click [+ choose] to open a list)'}}, C.head)
        list_rows(rows, 'delve', 'Delve planchettes (Anomaly Expert)', api.delve_colors, api.delves, api.save_delves)
        list_rows(rows, 'gems', 'Phantom gems (merit points)', api.gem_names(), api.gems, api.save_gems, api.gem_label)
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

    ------------------------------------------------------------------
    -- Curio shop tab
    ------------------------------------------------------------------
    local function set_stacks(name, n)
        n = math.max(0, math.min(99, n))
        if n == 0 then api.stock[name] = nil else api.stock[name] = {enabled = true, stacks = n} end
        api.save_stock()
    end

    -- the catalog by menu category, sorted by name, built once
    local by_cat = {}
    local function category_items(cat)
        if not by_cat[cat] then
            local items = {}
            for id, e in pairs(api.curio_catalog) do
                if e.option == cat then
                    local it = api.res.items[id]
                    if it then items[#items + 1] = {name = it.en, price = e.price} end
                end
            end
            table.sort(items, function(a, b) return a.name < b.name end)
            by_cat[cat] = items
        end
        return by_cat[cat]
    end

    -- per = items per page, or nil to list the whole category (the pixel backend scrolls instead)
    function R.curio(per)
        local rows = {}
        local on = api.toggle_get('curio')
        local flip = function() api.toggle_set('curio', not on) end
        rows[#rows + 1] = line({{check(on), flip}, {'Curio shop: keep the items below stocked', flip},
            {on and '' or '   (off: nothing is bought)'}}, on and C.on or C.warn)

        local parts = {{'Menu category:  '}}
        for c = 1, 4 do
            parts[#parts + 1] = {(st.cat == c and '[*%d*]' or '[ %d ]'):format(c),
                                 function() st.cat = c; st.page = 1 end}
            parts[#parts + 1] = {' '}
        end
        rows[#rows + 1] = line(parts, C.head)

        local items = category_items(st.cat)
        local first, last = 1, #items
        if per then
            local pages = math.max(1, math.ceil(#items / per))
            st.page = math.max(1, math.min(pages, st.page))
            rows[#rows + 1] = line({{'[< prev]', function() st.page = st.page - 1 end},
                {('   page %d of %d, %d items   '):format(st.page, pages, #items)},
                {'[next >]', function() st.page = st.page + 1 end}}, C.head)
            first, last = (st.page - 1) * per + 1, math.min(#items, st.page * per)
        else
            rows[#rows + 1] = line({{('%d items. Scroll for more.'):format(#items)}}, C.dim)
        end

        for i = first, last do
            local it = items[i]
            local entry = api.stock[it.name]
            local n = entry and entry.stacks or 0
            local enabled = entry ~= nil and entry.enabled ~= false
            local function flip_item()
                if entry then entry.enabled = not enabled; api.save_stock() else set_stacks(it.name, 1) end
            end
            local label = it.name
            if #label > 30 then label = label:sub(1, 30) end
            rows[#rows + 1] = line({
                {check(enabled), flip_item, col = 0},
                {('%-31s'):format(label), flip_item, col = 4, n = label, fit = 30},
                {'[-]', function() set_stacks(it.name, n - 1) end, col = 35},
                {('%3d '):format(n), nil, rcol = 41, n = tostring(n)},
                {'[+]', function() set_stacks(it.name, n + 1) end, col = 42},
                {('  stacks   %6d gil'):format(it.price), nil, col = 46, n = ('stacks   %d gil'):format(it.price)},
            }, enabled and C.on or (n > 0 and C.off or C.dim))
        end
        return rows
    end

    return R
end

return M
