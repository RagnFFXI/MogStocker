_addon.name     = 'mogstocker'
_addon.author   = 'RagnAsura'
_addon.version  = '0.2.2'
_addon.commands = {'mogstocker', 'ms', 'restock', 'rs'}

require('luau')
packets = require('packets')
res     = require('resources')
config  = require('config')

local npcs = require('npc_data')
local gem_data = require('gem_data')
local delve_data = require('delve_data')
local unm_data = require('unm_data')
local orb_data = require('orb_data')
local ui_ok, ui = pcall(require, 'mogstocker_ui')        -- the clickable window, plain (texts library); optional
local nui_ok, nui_ui = pcall(require, 'mogstocker_nui')  -- the same window in the game's own style; needs libs/_mogstocker.dll

local defaults = {
    enabled    = true,
    range      = 5.5,   -- yalms
    retry      = 900,   -- seconds before re-trying the same job
    step_delay = 0.7,   -- seconds between menu choices
    bags       = {0},   -- bags counted toward stock (0 inventory, 5 satchel, 6 sack, 7 case)
    unm_mode   = 'junction',  -- Unity NM objectives: 'off', 'junction' (near an Ethereal Junction) or 'zone'
    unm_range  = 30,    -- yalms from an Ethereal Junction that counts as near
    unm_cleanup = true, -- cancel objectives this addon set once you leave that NM's zone
    unm_cleanup_all = false, -- also cancel Unity NM objectives you set by hand for other zones
    ui_x = 200,         -- position of the //ms ui window (drag its title bar)
    ui_y = 150,
    ui_rows = 18,       -- the plain window's size: rows of text and characters per row (drag the corner grip)
    ui_cols = 66,
    ui_w = 520,         -- the nui window's size in pixels (drag the corner)
    ui_h = 460,
    ui_backend = 'auto', -- 'auto': the nui window if it is built, else the plain one; 'texts': always the plain one
}
local settings = config.load(defaults)

local busy, recording, paused = nil, false, false
local last_try, warned, reminded = {}, {}, {}

-- Stock list lives in its own file: the config library writes XML, and item
-- names with spaces/apostrophes cannot be XML element names.
-- stock[name] = {enabled = true, stacks = 2}
local stock_path = windower.addon_path .. 'stock.lua'
local stock = (function()
    local f = loadfile(stock_path)
    return f and f() or {}
end)()

local function sorted_stock_names()
    local names = {}
    for name in pairs(stock) do names[#names + 1] = name end
    table.sort(names)
    return names
end

local function save_stock()
    local f = io.open(stock_path, 'w')
    if not f then return end
    f:write('return {\n')
    for _, name in ipairs(sorted_stock_names()) do
        local s = stock[name]
        f:write(('    [%q] = {enabled = %s, stacks = %d},\n'):format(name, tostring(s.enabled ~= false), s.stacks))
    end
    f:write('}\n')
    f:close()
end

-- Phantom gems the player wants kept stocked, in priority order: {'Avatar phantom gem', ...}
local gems_path = windower.addon_path .. 'gems.lua'
local gems = (function()
    local f = loadfile(gems_path)
    return f and f() or {}
end)()

local function save_gems()
    local f = io.open(gems_path, 'w')
    if not f then return end
    f:write('return {\n')
    for _, name in ipairs(gems) do f:write(('    %q,\n'):format(name)) end
    f:write('}\n')
    f:close()
end

-- Delve planchette colors the player wants kept stocked: {'Celadon', 'Zaffre', ...}
local delves_path = windower.addon_path .. 'delves.lua'
local delves = (function()
    local f = loadfile(delves_path)
    if f then return f() end
    local all = {}                                    -- first run: every color is on
    for _, c in ipairs(delve_data.colors) do all[#all + 1] = c end
    return all
end)()

local function save_delves()
    local f = io.open(delves_path, 'w')
    if not f then return end
    f:write('return {\n')
    for _, name in ipairs(delves) do f:write(('    %q,\n'):format(name)) end
    f:write('}\n')
    f:close()
end

-- Records of Eminence objective ids learned for each Unity NM: unm_ids['Emperor Arthro'] = 825
local unm_ids_path = windower.addon_path .. 'unm_ids.lua'
local unm_ids = (function()
    local f = loadfile(unm_ids_path)
    return f and f() or {}
end)()

-- an NM's objective id: a learned/overridden one wins, otherwise the id built into unm_data.lua
local function unm_id_of(u) return unm_ids[u.name] or u.id end

local function save_unm_ids()
    local names = {}
    for name in pairs(unm_ids) do names[#names + 1] = name end
    table.sort(names)
    local f = io.open(unm_ids_path, 'w')
    if not f then return end
    f:write('return {\n')
    for _, name in ipairs(names) do f:write(('    [%q] = %d,\n'):format(name, unm_ids[name])) end
    f:write('}\n')
    f:close()
end

-- the active Records of Eminence objectives, from the latest Eminence Update packet (0x111)
local roe_active, roe_count, roe_known = {}, 0, false
local learning = nil     -- Unity NM name waiting for the next objective the player sets by hand
-- objectives this addon set itself, per character, kept on disk so cleanup still works after a
-- reload or relog: unm_active_all[character][objective id] = NM name
local unm_active_path = windower.addon_path .. 'unm_active.lua'
local unm_active_all = (function()
    local f = loadfile(unm_active_path)
    return f and f() or {}
end)()

local function save_unm_active()
    local f = io.open(unm_active_path, 'w')
    if not f then return end
    f:write('return {\n')
    for c, ids in pairs(unm_active_all) do
        f:write(('    [%q] = {\n'):format(c))
        for id, name in pairs(ids) do f:write(('        [%d] = %q,\n'):format(id, name)) end
        f:write('    },\n')
    end
    f:write('}\n')
    f:close()
end

-- When timed key items (Moglophone, Mystical canteen) were collected, per character:
-- timers[name][key] = {taken = {unix times}, backoff = unix time}
local timers_path = windower.addon_path .. 'timers.lua'
local timers = (function()
    local f = loadfile(timers_path)
    return f and f() or {}
end)()

local function save_timers()
    local f = io.open(timers_path, 'w')
    if not f then return end
    f:write('-- per character: [name][timer key] = {taken = {unix times collected}, backoff = unix time}\nreturn {\n')
    local chars = {}
    for c in pairs(timers) do chars[#chars + 1] = c end
    table.sort(chars)
    for _, c in ipairs(chars) do
        f:write(('    [%q] = {\n'):format(c))
        local keys = {}
        for k in pairs(timers[c]) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do
            local r = timers[c][k]
            f:write(('        [%q] = {taken = {%s}, backoff = %d},\n'):format(
                k, table.concat(r.taken or {}, ', '), r.backoff or 0))
        end
        f:write('    },\n')
    end
    f:write('}\n')
    f:close()
end

-- Weekly Limbus ??? clicks, per character and zone: limbus[name][zone] = {received = unix, backoff = unix}
local limbus_path = windower.addon_path .. 'limbus.lua'
local limbus = (function()
    local f = loadfile(limbus_path)
    return f and f() or {}
end)()

local function save_limbus()
    local f = io.open(limbus_path, 'w')
    if not f then return end
    f:write('-- per character and zone: when the weekly code was last received, and a retry-after time\nreturn {\n')
    for c, zones in pairs(limbus) do
        f:write(('    [%q] = {\n'):format(c))
        for z, r in pairs(zones) do
            f:write(('        [%q] = {received = %d, backoff = %d},\n'):format(z, r.received or 0, r.backoff or 0))
        end
        f:write('    },\n')
    end
    f:write('}\n')
    f:close()
end

-- On/off switches for each automatic job (set in the //ms ui window), kept in toggles.lua.
-- Everything is on unless switched off, except the Curio shop, which starts off.
local toggles_path = windower.addon_path .. 'toggles.lua'
local toggles = (function()
    local f = loadfile(toggles_path)
    return f and f() or {}
end)()

local function save_toggles()
    local f = io.open(toggles_path, 'w')
    if not f then return end
    f:write('return {\n')
    for k, v in pairs(toggles) do f:write(('    [%q] = %s,\n'):format(k, tostring(v))) end
    f:write('}\n')
    f:close()
end

local function toggle_on(name)
    if not name then return true end
    local v = toggles[name]
    if v == nil then return name ~= 'curio' end
    return v
end

-- Orbs to keep stocked from Shami: {'Cloudy Orb', 'Atropos Orb', ...}
local orbs_path = windower.addon_path .. 'orbs.lua'
local orbs = (function()
    local f = loadfile(orbs_path)
    return f and f() or {}
end)()

local function save_orbs()
    local f = io.open(orbs_path, 'w')
    if not f then return end
    f:write('return {\n')
    for _, name in ipairs(orbs) do f:write(('    %q,\n'):format(name)) end
    f:write('}\n')
    f:close()
end

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
local function say(msg) windower.add_to_chat(207, '[Mog Stocker] ' .. msg) end
local function norm(s) return (s or ''):lower() end
-- uint32 at a 0-based packet offset
local function u32(data, off)
    return data:byte(off + 1) + data:byte(off + 2) * 256 + data:byte(off + 3) * 65536
        + data:byte(off + 4) * 16777216
end
local function in_list(list, v) for _, x in ipairs(list) do if x == v then return true end end end

local ki_ids, item_ids
-- name -> list of key item ids. Some temporary key items share a name across
-- several ids, one per copy held (Moglophone II is 3234, 3235 and 3236).
local function ki_list(name)
    if not ki_ids then
        ki_ids = {}
        for id, k in pairs(res.key_items) do
            local n = norm(k.en)
            ki_ids[n] = ki_ids[n] or {}
            table.insert(ki_ids[n], id)
        end
    end
    return ki_ids[norm(name)]
end
local function item_id(name)
    if not item_ids then
        item_ids = {}
        for id, i in pairs(res.items) do
            item_ids[norm(i.en)] = id
            item_ids[norm(i.enl)] = id
        end
    end
    return item_ids[norm(name)]
end

-- copies of a key item held (nil if the name does not resolve in resources)
local function ki_count(name)
    local ids = ki_list(name)
    if not ids then return nil end
    local wanted, n = {}, 0
    for _, id in ipairs(ids) do wanted[id] = true end
    for _, v in ipairs(windower.ffxi.get_key_items()) do
        if wanted[v] then n = n + 1 end
    end
    return n
end

-- true / false, or nil if the name does not resolve in resources
local function has_ki(name)
    local c = ki_count(name)
    if c == nil then return nil end
    return c > 0
end

-- returns bag slot, count (nil if name unresolved or not held)
local function find_item(name)
    local id = item_id(name)
    if not id then return nil end
    local bag = windower.ffxi.get_items(0)
    for i = 1, bag.max do
        local it = bag[i]
        if it and it.id == id and it.count > 0 then return i, it.count end
    end
end

-- how many of an item are held across the given bags (default: settings.bags)
local function held_count(id, bag_ids)
    local total = 0
    for _, b in ipairs(bag_ids or settings.bags) do
        local bag = windower.ffxi.get_items(b)
        if bag and bag.max then
            for i = 1, bag.max do
                local it = bag[i]
                if it and it.id == id then total = total + it.count end
            end
        end
    end
    return total
end

-- Work out what a shop visit would buy. Gil caps quantities (in list order);
-- if the result needs more free inventory slots than exist, the whole order is
-- cancelled (plan.blocked) rather than partially filled.
local function plan_order(entry)
    local plan = {items = {}, skipped = {}, slots = 0, gil = 0, free = 0, blocked = false}
    local gil = windower.ffxi.get_items().gil
    local inv = windower.ffxi.get_items(0)
    plan.free = inv.max - inv.count

    for _, name in ipairs(sorted_stock_names()) do
        local s = stock[name]
        if s.enabled ~= false then
            local id = item_id(name)
            local cat = id and entry.catalog and entry.catalog[id]
            local price = cat and cat.price
            if not id then
                plan.skipped[#plan.skipped + 1] = name .. ' (unknown item)'
            elseif not price then
                plan.skipped[#plan.skipped + 1] = name .. ' (not sold here)'
            else
                local stack = res.items[id].stack
                local want = s.stacks * stack - held_count(id)
                if want > 0 then
                    local qty = math.min(want, math.floor(gil / price))
                    if qty < want then
                        plan.skipped[#plan.skipped + 1] = ('%s (short %d, not enough gil)'):format(name, want - qty)
                    end
                    if qty > 0 then
                        local inv_have = held_count(id, {0})
                        local slots = math.ceil((inv_have + qty) / stack) - math.ceil(inv_have / stack)
                        plan.items[#plan.items + 1] = {name = name, id = id, qty = qty, price = price, slots = slots, option = cat.option}
                        plan.slots = plan.slots + slots
                        plan.gil = plan.gil + qty * price
                        gil = gil - qty * price
                    end
                end
            end
        end
    end
    plan.blocked = #plan.items > 0 and plan.slots > plan.free
    return plan
end

local function zone_name()
    local z = res.zones[windower.ffxi.get_info().zone]
    return z and z.en
end

-- An entry matches by `names` (or just `name`), and optionally by exact mob `index`.
-- Some NPCs appear under another name first (the Pilgrim Moogle is "???" until examined).
local function find_npc(entry)
    local names = {}
    for _, n in ipairs(entry.names or {entry.name}) do names[norm(n)] = true end
    for _, m in pairs(windower.ffxi.get_mob_array()) do
        if m.name and m.is_npc and m.valid_target and names[norm(m.name)]
           and (not entry.index or m.index == entry.index) then
            return m
        end
    end
end

local function job_label(job) return job.name or job.item or job.kind end

-- Menu slot, key item and merit cost of every phantom gem the three NPCs sell, from gem_data.lua. The
-- menu order is not the key item id order (slots 1 and 2 are swapped), so the table is used as given.
-- Keyed by the key item's name in the game's resources.
local gem_slot_cache, gem_ok
local function gem_slots()
    if not gem_slot_cache then
        gem_slot_cache = {}
        for slot, g in pairs(gem_data.gems) do
            local k = res.key_items[g.ki]
            if k then gem_slot_cache[k.en] = {slot = slot, id = g.ki, cost = g.cost, option = g.oi} end
        end
    end
    return gem_slot_cache
end

local function gem_info(name)
    for n, g in pairs(gem_slots()) do
        if norm(n) == norm(name) then return g end
    end
end

local function gem_slot_of(name)
    local g = gem_info(name)
    return g and g.slot
end

-- true only if every recorded anchor lands on its recorded slot
local function gem_slots_ok()
    if gem_ok == nil then
        gem_ok = true
        for name, want in pairs(gem_data.anchors) do
            if gem_slot_of(name) ~= want then gem_ok = false end
        end
    end
    return gem_ok
end

-- One key item job per designated gem. Each purchase is its own visit, so after one lands
-- the next tick starts the next gem.
local function gem_jobs()
    local jobs = {}
    if #gems > 0 and not gem_slots_ok() then
        if not warned.gems then
            warned.gems = true
            say('Gem slot numbers do not match the recordings, so gem buying is off. Run //ms gem verify.')
        end
        return jobs
    end
    for _, name in ipairs(gems) do
        local info = gem_info(name)
        local slot = info and info.slot
        if slot then
            -- the page size is only known to lie in a range, so a gem whose page depends on
            -- where in that range it falls is skipped rather than guessed
            local lo = gem_data.page_size or gem_data.page_size_min
            local hi = gem_data.page_size or gem_data.page_size_max
            local page = math.floor(slot / hi)
            if page ~= math.floor(slot / lo) or page > 1 then
                if not warned[name] then
                    warned[name] = true
                    say(('%s is slot %d, whose menu page is not confirmed yet; skipping it.'):format(name, slot))
                end
            else
                local steps = {}
                if page > 0 then steps[#steps + 1] = {option = page * 256 + 3, auto = true, wait = 1.0} end
                steps[#steps + 1] = {option = info.option}
                jobs[#jobs + 1] = {kind = 'ki', name = name, steps = steps, gem_cost = info.cost}
            end
        end
    end
    return jobs
end

-- The Yggrete rock for a color: an item whose name has the color and "yggrete" but is not a shard.
local function find_rock(color)
    local c, hits = norm(color), {}
    for id, i in pairs(res.items) do
        local n = norm(i.en)
        if n:find(c, 1, true) and n:find('yggrete', 1, true) and not n:find('shard', 1, true) then
            hits[#hits + 1] = {id = id, name = i.en}
        end
    end
    if #hits == 1 then return hits[1] end
    for _, h in ipairs(hits) do          -- several candidates: take the one we have a recording for
        if delve_data.anchors[h.id] then return h end
    end
end

local function delve_pairs()
    local map = {}
    for _, color in ipairs(delve_data.colors) do
        local ki_name = color .. ' yantric planchette'
        local ids = ki_list(ki_name)
        map[color] = {rock = find_rock(color), ki_name = ki_name, ki_id = ids and ids[1]}
    end
    return map
end

-- true only if the resolved rocks and planchettes reproduce every recorded trade
local delve_ok
local function delve_slots_ok()
    if delve_ok == nil then
        delve_ok = true
        local by_rock = {}
        for _, m in pairs(delve_pairs()) do
            if m.rock and m.ki_id then by_rock[m.rock.id] = m.ki_id end
        end
        for rock_id, ki in pairs(delve_data.anchors) do
            if by_rock[rock_id] ~= ki then delve_ok = false end
        end
    end
    return delve_ok
end

-- One trade job per designated color. The planchette is granted by the trade; the menu that
-- follows is answered with its parameter 2 (the planchette key item id).
local function delve_jobs()
    local jobs = {}
    if #delves > 0 and not delve_slots_ok() then
        if not warned.delves then
            warned.delves = true
            say('Delve rocks and planchettes do not match the recordings, so trading is off. Run //ms delve verify.')
        end
        return jobs
    end
    local map = delve_pairs()
    for _, color in ipairs(delves) do
        local m = map[color]
        if m and m.rock and m.ki_id then
            jobs[#jobs + 1] = {kind = 'trade', item = m.rock.name, gives = m.ki_name,
                               steps = {{option = 'param2'}}}
        end
    end
    return jobs
end

-- the orbs the player chose, as jobs (defined here, before expand_jobs, which calls it)
local function orb_jobs()
    local jobs = {}
    for _, name in ipairs(orbs) do
        for _, o in ipairs(orb_data.orbs) do
            if norm(o.name) == norm(name) then
                jobs[#jobs + 1] = {kind = 'orb', name = o.name, orb = o, menu_id = orb_data.menu_id,
                                   steps = {{option = o.option}}}
            end
        end
    end
    return jobs
end

local function expand_jobs(entry)
    local jobs = {}
    for _, job in ipairs(entry.jobs) do
        if job.kind == 'gems' then
            for _, g in ipairs(gem_jobs()) do g.toggle = job.toggle; jobs[#jobs + 1] = g end
        elseif job.kind == 'delve' then
            for _, d in ipairs(delve_jobs()) do d.toggle = job.toggle; jobs[#jobs + 1] = d end
        elseif job.kind == 'orbs' then
            for _, o in ipairs(orb_jobs()) do o.toggle = job.toggle; jobs[#jobs + 1] = o end
        else
            jobs[#jobs + 1] = job
        end
    end
    return jobs
end

----------------------------------------------------------------------
-- packets  (field names marked VERIFY should be confirmed in game)
----------------------------------------------------------------------
local function send_poke(npc)           -- VERIFY 0x01A fields
    packets.inject(packets.new('outgoing', 0x01A, {
        ['Target'] = npc.id, ['Target Index'] = npc.index,
        ['Category'] = 0, ['Param'] = 0,
    }))
end

local function send_trade(npc, slot, count)   -- VERIFY 0x036 fields
    packets.inject(packets.new('outgoing', 0x036, {
        ['Target'] = npc.id, ['Target Index'] = npc.index,
        ['Item Count 1'] = count, ['Item Index 1'] = slot,
        ['Number of Items'] = 1,
    }))
end

local function send_choice(option, unk1, auto) -- 0x05B fields confirmed by record.log
    local b = busy
    packets.inject(packets.new('outgoing', 0x05B, {
        ['Target'] = b.npc.id, ['Target Index'] = b.npc.index,
        ['Option Index'] = option, ['_unknown1'] = unk1 or 0,
        ['Automated Message'] = auto or false,
        ['Zone'] = b.menu.zone, ['Menu ID'] = b.menu.id,
    }))
end

----------------------------------------------------------------------
-- job logic
----------------------------------------------------------------------
-- labels of the jobs at this NPC that still have nothing recorded to replay
local function unrecorded_jobs(entry)
    local list = {}
    for _, job in ipairs(entry.jobs) do
        local missing
        if job.kind == 'shop' then
            missing = not entry.catalog
        elseif job.kind == 'gems' then
            missing = next(gem_slots()) == nil
        elseif job.kind == 'delve' or job.kind == 'orbs' then
            missing = false
        else
            missing = not (job.steps and #job.steps > 0)
        end
        if missing then list[#list + 1] = job_label(job) end
    end
    return list
end

----------------------------------------------------------------------
-- timers: Moglophone and Mystical canteen come back a fixed time after each collection.
-- `charges` is how many the NPC can hold (Pilgrim Moogle 1, Incantrix 3); each collection
-- frees its charge again `hours` later. Everything is estimated from collections seen here.
----------------------------------------------------------------------
local function char_name()
    local p = windower.ffxi.get_player()
    return p and p.name
end

local function timer_rec(key, create)
    local c = char_name()
    if not c then return nil end
    if create then
        timers[c] = timers[c] or {}
        timers[c][key] = timers[c][key] or {taken = {}, backoff = 0}
    end
    return timers[c] and timers[c][key]
end

-- charges available now, and the unix time the next one returns (nil if none are waiting)
local function timer_state(t)
    local rec = timer_rec(t.key)
    local window = (t.hours or 21) * 3600
    local now, used, soonest = os.time(), 0, nil
    for _, ts in ipairs(rec and rec.taken or {}) do
        if now < ts + window then
            used = used + 1
            soonest = soonest and math.min(soonest, ts + window) or ts + window
        end
    end
    local avail = (t.charges or 1) - used
    if rec and (rec.backoff or 0) > now then
        avail = 0
        soonest = soonest and math.min(soonest, rec.backoff) or rec.backoff
    end
    return math.max(avail, 0), soonest
end

local function timer_defs()
    local defs = {}
    for _, e in ipairs(npcs) do
        for _, j in ipairs(e.jobs) do
            if j.timer then
                defs[#defs + 1] = {key = j.timer.key, t = j.timer, ki = j.name, npc = e.name, zone = e.zones[1]}
            end
        end
    end
    return defs
end

local function fmt_wait(secs)
    secs = math.max(secs, 0)
    return ('%dh %02dm'):format(math.floor(secs / 3600), math.floor((secs % 3600) / 60))
end

-- Notice a collection whenever the held count of a timed key item goes up, however it
-- happened (this addon or by hand), and start that charge's timer.
local timer_seen = {}
local timer_reported = {}   -- [char:key] = what the NPC's menu last said was ready
-- The held counts are not trusted right after the addon loads, a login or a zone change: the key item
-- list can still be filling in, and a list that goes from empty to full must not look like a collection.
local timer_quiet_until = os.time() + 20

-- start the timer for one more charge of a timed key item
local function record_take(d)
    local rec = timer_rec(d.key, true)
    rec.taken[#rec.taken + 1] = os.time()
    rec.backoff = 0
    while #rec.taken > (d.t.charges or 1) do table.remove(rec.taken, 1) end
    save_timers()
    say(('Noted: %s collected. That charge is back in %d hours.'):format(d.ki, d.t.hours or 21))
end

-- true if a collection was already noted in the last minute or so (the job and the watcher can both see it)
local function recent_take(d)
    local rec = timer_rec(d.key)
    local last = rec and rec.taken[#rec.taken]
    return last ~= nil and os.time() - last < 90
end

-- Notice a collection whenever the held count of a timed key item goes up, however it happened
-- (this addon or by hand), and start that charge's timer.
local function observe_timer_kis()
    local c, info = char_name(), windower.ffxi.get_info()
    if not c or not info or not info.logged_in then return end
    local quiet = os.time() < timer_quiet_until
    for _, d in ipairs(timer_defs()) do
        local count = ki_count(d.ki)
        local seen_key = c .. ':' .. d.key
        if count ~= nil and not quiet then
            local prev = timer_seen[seen_key]
            if prev ~= nil and count > prev and not recent_take(d) then record_take(d) end
            timer_seen[seen_key] = count
        end
    end
end

-- Tell the player when a timed key item can be collected again: while online as it happens,
-- and shortly after login if it came due while they were away. Only for items with some
-- history, so a character that has never collected one is not nagged.
local timer_notified, timer_checked, timer_observed, login_time = {}, 0, 0, os.time()
local function timer_reminders()
    local now = os.time()
    -- keep the held counts fresh (every few seconds) so a collection is noticed the moment it happens
    if now - timer_observed >= 5 then
        timer_observed = now
        observe_timer_kis()
    end
    if now - timer_checked < 30 or now - login_time < 20 then return end
    timer_checked = now
    local info, c = windower.ffxi.get_info(), char_name()
    if not info or not info.logged_in or not c then return end
    for _, d in ipairs(timer_defs()) do
        local rec = timer_rec(d.key)
        local held = ki_count(d.ki)
        local avail = timer_state(d.t)
        local k = c .. ':' .. d.key
        if not rec or held == nil or held > 0 or avail == 0 then
            timer_notified[k] = nil
        elseif not timer_notified[k] then
            timer_notified[k] = true
            say(('%s is ready to collect from %s (%s)%s.'):format(
                d.ki, d.npc, tostring(d.zone), avail > 1 and (', about %d waiting there'):format(avail) or ''))
        end
    end
end

windower.register_event('login', function()
    login_time, timer_notified, timer_seen, timer_quiet_until = os.time(), {}, {}, os.time() + 20
end)

windower.register_event('zone change', function()
    timer_seen, timer_quiet_until = {}, os.time() + 20   -- retake the baseline once the new zone has settled
end)

----------------------------------------------------------------------
-- Shami: deposit seals and crests, buy designated orbs with the stored balances
----------------------------------------------------------------------
local seal_balances = {}   -- [character] = {Beastmen's, Kindred's, Kindred's Crest, High, Sacred}

-- see orb_data.lua for how the balances are packed into the menu parameters
local function decode_seals(params)
    return {params[1] % 65536, math.floor(params[1] / 65536),
            params[2] % 65536, math.floor(params[2] / 65536), params[3] % 65536}
end

local seal_item_ids
local function seal_ids()
    if not seal_item_ids then
        seal_item_ids = {}
        for _, name in ipairs(orb_data.stores) do
            local id = item_id(name)
            if id then seal_item_ids[id] = true end
        end
    end
    return seal_item_ids
end

-- inventory stacks of seals and crests, up to the 8 slots one trade can hold
local function deposit_stacks()
    local stacks, ids = {}, seal_ids()
    local bag = windower.ffxi.get_items(0)
    for i = 1, bag.max do
        local it = bag[i]
        if it and ids[it.id] and it.count > 0 then
            stacks[#stacks + 1] = {slot = i, count = it.count}
            if #stacks == 8 then break end
        end
    end
    return stacks
end

local function send_trade_multi(npc, stacks)
    local fields = {['Target'] = npc.id, ['Target Index'] = npc.index, ['Number of Items'] = #stacks}
    for i, st in ipairs(stacks) do
        fields['Item Count ' .. i] = st.count
        fields['Item Index ' .. i] = st.slot
    end
    packets.inject(packets.new('outgoing', 0x036, fields))
end


local function job_needed(entry, job)
    if job.kind == 'ki' then
        local c = ki_count(job.name)
        if c == nil and not warned[job.name] then
            warned[job.name] = true
            say('Unknown key item name: ' .. job.name .. ' (run //ms check)')
        end
        return c ~= nil and c < (job.want or 1) and (not job.timer or timer_state(job.timer) > 0)
    elseif job.kind == 'ki_set' then
        for _, n in ipairs(job.names) do
            local h = has_ki(n)
            if h == nil and not warned[n] then
                warned[n] = true
                say('Unknown key item name: ' .. n .. ' (run //ms check)')
            end
            if h == false then return true end
        end
        return false
    elseif job.kind == 'trade' then
        local h = has_ki(job.gives)
        local slot = find_item(job.item)
        return h == false and slot ~= nil
    end
    if job.kind == 'shop' then
        return #plan_order(entry).items > 0
    end
    if job.kind == 'seal_deposit' then
        return #deposit_stacks() > 0
    end
    if job.kind == 'orb' then
        local id = item_id(job.name)
        if not id then
            if not warned[job.name] then warned[job.name] = true; say('Unknown orb name: ' .. job.name) end
            return false
        end
        if held_count(id) > 0 then return false end          -- orbs are Rare/Ex: one at a time
        local bal = seal_balances[char_name()]
        return not bal or bal[job.orb.store] >= job.orb.cost  -- balances are learned at the first visit
    end
    return false
end

local function finish(b)
    if busy == b then busy = nil end
end

local function run_steps()
    local b = busy
    if not b then return end
    local steps = b.job.steps
    if steps and #steps > 0 then
        for _, s in ipairs(steps) do
            send_choice(s.option == 'param2' and b.menu.p2 or s.option, s.unk1, s.auto)
            coroutine.sleep(s.wait or settings.step_delay)
        end
    else
        say(('No recorded menu steps for %s yet. Use //ms record.'):format(job_label(b.job)))
        last_try[b.key] = os.time() + 3600  -- do not nag
        send_choice(0, 16384)  -- nothing recorded: close the menu (values confirmed by record.log)
    end
    local job, key, before, dep_n = b.job, b.key, b.before, b.deposit_n
    finish(b)
    -- multi-copy jobs (e.g. Moglophone II, want = 3): if that purchase added a copy and we
    -- are still short, clear the retry timer so the next tick buys another. No progress
    -- (out of segments, say) leaves the normal retry delay in place.
    if job.want and before and steps and #steps > 0 then
        coroutine.sleep(1.5)
        local now = ki_count(job.name)
        if now and now > before and now < job.want then last_try[key] = 0 end
    end
    -- A timed key item: the NPC answers a moment before the key item list updates, so wait for it (up to
    -- ~8 s) instead of judging after a fixed pause. Arrived: start its timer. Not arrived: it is probably
    -- still on cooldown, so wait an hour.
    if job.timer and before and steps and #steps > 0 then
        local got = false
        for _ = 1, 16 do
            coroutine.sleep(0.5)
            local now = ki_count(job.name)
            if now and now > before then got = true; break end
        end
        if got then
            for _, d in ipairs(timer_defs()) do
                if d.key == job.timer.key then
                    if not recent_take(d) then record_take(d) end
                    timer_seen[(char_name() or '') .. ':' .. d.key] = ki_count(job.name)
                end
            end
        else
            local rec = timer_rec(job.timer.key, true)
            rec.backoff = os.time() + 3600
            save_timers()
            say(('%s was not received, so it is probably still on cooldown. Trying again in an hour. '
                .. 'If you know the time left: //ms timer set %s <hours>'):format(job.name, job.timer.key))
        end
    end
    if job.kind == 'seal_deposit' and dep_n then
        coroutine.sleep(2)
        local left = #deposit_stacks()
        seal_balances[char_name()] = nil   -- the stored balances changed: re-read them at the next visit
        for k in pairs(last_try) do
            if k:find('^Shami:') and k ~= key then last_try[k] = nil end
        end
        if left > 0 and left < dep_n then last_try[key] = 0 end   -- more stacks waiting: go again
        say(left < dep_n and 'Deposit done.' or 'The deposit does not seem to have gone through.')
    end
    if job.kind == 'orb' and steps and #steps > 0 then
        coroutine.sleep(2)
        local id = item_id(job.name)
        if id and held_count(id) > 0 then
            local bal = seal_balances[char_name()]
            if bal then bal[job.orb.store] = bal[job.orb.store] - job.orb.cost end
            say('Bought ' .. job.name .. '.')
        else
            say(job.name .. ' did not arrive. Try //ms why, or record it with //ms record.')
        end
    end
end

----------------------------------------------------------------------
-- shop flow: one pass per category (menu option) that holds items we need.
-- poke -> menu (0x034) -> choose category -> shop list (0x03C) -> buy (0x083)
-- Both the menu and the shop list are suppressed, so no UI opens on screen.
----------------------------------------------------------------------
local shop_next_group

local function arm_timeout(b, what)
    b.token = (b.token or 0) + 1
    local t = b.token
    coroutine.schedule(function()
        if busy == b and b.token == t then
            say(what .. ' Aborting. Re-run //ms record if this keeps happening.')
            busy = nil
        end
    end, 10)
end

local function shop_choose()
    local b = busy
    if not b or not b.group then return end
    send_choice(b.group.option)
    arm_timeout(b, 'Shop list never arrived.')
end

local function shop_buy()
    local b = busy
    if not b or not b.group then return end
    b.buying = true
    for _, it in ipairs(b.group.items) do
        local live = b.live[it.id]
        if not live then
            say(('%s is not in this shop list; skipped.'):format(it.name))
        else
            local stack = res.items[it.id].stack
            local left = it.qty
            while left > 0 do
                local n = math.min(left, stack)
                packets.inject(packets.new('outgoing', 0x083, {
                    ['Count'] = n, ['Shop Slot'] = live.slot,
                }))
                left = left - n
                coroutine.sleep(settings.step_delay)
            end
            say(('Requested %dx %s.'):format(it.qty, it.name))
        end
    end
    coroutine.sleep(1)
    if busy == b then shop_next_group() end
end

shop_next_group = function()
    local b = busy
    if not b then return end
    local g = table.remove(b.groups, 1)
    if not g then
        say('Restock finished.')
        busy = nil
        return
    end
    b.group, b.menu, b.live, b.buying = g, nil, {}, false
    send_poke(b.npc)
    arm_timeout(b, 'Shop did not respond.')
end

local function begin(entry, npc, job, key)
    last_try[key] = os.time()
    if job.kind == 'shop' then
        local plan = plan_order(entry)
        for _, s in ipairs(plan.skipped) do say('Skipped: ' .. s) end
        if plan.blocked then
            paused = true
            say(('Order cancelled: needs %d free slot(s), only %d free. Make space, then //ms resume.')
                :format(plan.slots, plan.free))
            return
        end
        local groups, by, parts = {}, {}, {}
        for _, it in ipairs(plan.items) do
            local g = by[it.option]
            if not g then
                g = {option = it.option, items = {}}
                by[it.option] = g
                groups[#groups + 1] = g
            end
            g.items[#g.items + 1] = it
            parts[#parts + 1] = ('%dx %s'):format(it.qty, it.name)
        end
        table.sort(groups, function(a, b) return a.option < b.option end)
        say(('Buying %s for about %d gil. Hold still for a moment.')
            :format(table.concat(parts, ', '), plan.gil))
        windower.ffxi.run(false)
        busy = {npc = npc, job = job, entry = entry, key = key, shop = true, groups = groups, token = 0}
        shop_next_group()
        return
    end
    busy = {npc = npc, job = job, entry = entry, key = key,
            before = (job.kind == 'ki') and ki_count(job.name) or nil}
    windower.ffxi.run(false)
    if job.kind == 'seal_deposit' then
        local stacks = deposit_stacks()
        busy.deposit_n = #stacks
        say(('Depositing %d stack(s) of seals and crests with %s. Hold still for a moment.'):format(#stacks, npc.name))
        send_trade_multi(npc, stacks)
    elseif job.kind == 'trade' then
        local slot, count = find_item(job.item)
        say(('Trading %s to %s. Hold still for a moment.'):format(job.item, npc.name))
        send_trade(npc, slot, math.min(job.count or 1, count))
    else
        say(('Requesting %s from %s. Hold still for a moment.'):format(job_label(job), npc.name))
        send_poke(npc)
    end
    local b = busy
    coroutine.schedule(function()
        if busy == b then say('Timed out waiting for ' .. npc.name); busy = nil end
    end, 15)
end

local function tick()
    if busy or recording or paused or not settings.enabled then return end
    local info, player = windower.ffxi.get_info(), windower.ffxi.get_player()
    if not info.logged_in or not player or player.status ~= 0 or info.mog_house then return end
    local zone = zone_name()
    for _, entry in ipairs(npcs) do
        if in_list(entry.zones, zone) then
            local npc = find_npc(entry)
            if npc and math.sqrt(npc.distance) <= settings.range then
                local todo = unrecorded_jobs(entry)
                if #todo > 0 and os.time() - (reminded[entry.name] or 0) >= 600 then
                    reminded[entry.name] = os.time()
                    say(('%s has nothing recorded yet for: %s. Run //ms record, do it by hand once, '
                        .. 'then //ms record off and share addons/mogstocker/record.log.')
                        :format(entry.name, table.concat(todo, ', ')))
                end
                if entry.assumed and os.time() - (reminded[entry.name .. ':assumed'] or 0) >= 600 then
                    reminded[entry.name .. ':assumed'] = os.time()
                    say(('%s is untested here: %s. If it misbehaves, run //ms record, do it by hand once, '
                        .. 'then //ms record off and share addons/mogstocker/record.log.')
                        :format(entry.name, entry.assumed))
                end
                for _, job in ipairs(expand_jobs(entry)) do
                    local key = entry.name .. ':' .. job_label(job)
                    if toggle_on(job.toggle) and os.time() - (last_try[key] or 0) >= settings.retry
                       and job_needed(entry, job) then
                        begin(entry, npc, job, key)
                        return
                    end
                end
            end
        end
    end
end

-- Walk-up clicking for NPCs marked `click = true` in npc_data (the "???" in Apollyon and Temenos).
-- Each one gives an item (Apollyon Code / Temenos Code) once a week, and only one can be held. So per
-- character and zone: skip if the code is already held, skip for a week after receiving it, and if a
-- click brings nothing back (already clicked this week) wait an hour before trying again. If a menu
-- opens in reply it is closed with option 0; anything else the NPC does is left to the game.
local clicked = {}   -- [mob id] = time of the last click, so one NPC is not clicked twice in a row

local function limbus_rec(zone, create)
    local c = char_name()
    if not c then return nil end
    if create then
        limbus[c] = limbus[c] or {}
        limbus[c][zone] = limbus[c][zone] or {received = 0, backoff = 0}
    end
    return limbus[c] and limbus[c][zone]
end

local function click_tick()
    if busy or recording or paused or not settings.enabled then return end
    local info, player = windower.ffxi.get_info(), windower.ffxi.get_player()
    if not info.logged_in or not player or player.status ~= 0 or info.mog_house then return end
    local zone, now = zone_name(), os.time()
    for _, entry in ipairs(npcs) do
        if entry.click and toggle_on(entry.toggle) and in_list(entry.zones, zone) then
            local rec = limbus_rec(zone)
            local cid = entry.item and item_id(entry.item)
            if entry.item and not cid and not warned[entry.item] then
                warned[entry.item] = true
                say('Unknown item name: ' .. entry.item .. ' (clicks will be limited by time only)')
            end
            local week = (entry.days or 7) * 86400
            local blocked = (rec and (now < (rec.received or 0) + week or now < (rec.backoff or 0)))
                or (cid and held_count(cid) > 0)
            if not blocked then
                local want = {}
                for _, n in ipairs(entry.names or {entry.name}) do want[norm(n)] = true end
                local limit = (entry.range or settings.range) ^ 2
                for _, m in pairs(windower.ffxi.get_mob_array()) do
                    if m.is_npc and m.name and m.valid_target and want[norm(m.name)] and m.distance <= limit
                       and now - (clicked[m.id] or 0) >= 600 then
                        clicked[m.id] = now
                        local b = {npc = m, entry = entry, key = zone .. ':click',
                                   job = {kind = 'click', name = m.name, steps = {{option = 0}}}}
                        busy = b
                        local before = cid and held_count(cid) or 0
                        say(('Clicking %s in %s.'):format(m.name, zone))
                        send_poke(m)
                        coroutine.schedule(function() if busy == b then busy = nil end end, 6)
                        coroutine.schedule(function()
                            local r = limbus_rec(zone, true)
                            if not cid then
                                r.received = os.time()
                            elseif held_count(cid) > before then
                                r.received, r.backoff = os.time(), 0
                                say('Received ' .. entry.item .. '.')
                            else
                                r.backoff = os.time() + 3600
                                say(('No %s received (probably already clicked this week). Trying again in an hour.')
                                    :format(entry.item))
                            end
                            save_limbus()
                        end, 7)
                        return
                    end
                end
            end
        end
    end
end

local unm_tick   -- defined in the Unity NMs section below

local last = 0
windower.register_event('prerender', function()
    local now = os.clock()
    if now - last < 1 then return end
    last = now
    tick()
    click_tick()
    unm_tick()
    timer_reminders()
end)

----------------------------------------------------------------------
-- packet events + record mode
----------------------------------------------------------------------
local function log(dir, id, data)
    local f = io.open(windower.addon_path .. 'record.log', 'a')
    if not f then return end
    local p, parts = packets.parse(dir, data), {}
    if p then
        for k, v in pairs(p) do
            if type(v) ~= 'table' then parts[#parts + 1] = k .. '=' .. tostring(v) end
        end
    end
    f:write(('%s %s 0x%03X zone=%s %s\n    %s\n'):format(
        os.date('%H:%M:%S'), dir, id, tostring(zone_name()), table.concat(parts, ' '), data:hex()))
    f:close()
end

windower.register_event('incoming chunk', function(id, data, modified, injected)
    if injected then return end
    if id == 0x111 then
        local p = packets.parse('incoming', data)
        local set, n = {}, 0
        for i = 1, 30 do
            local q = p['RoE Quest ID ' .. i]
            if q and q ~= 0 then set[q] = true; n = n + 1 end
        end
        roe_active, roe_count, roe_known = set, n, true
    end
    if id == 0x055 then coroutine.schedule(observe_timer_kis, 1) end
    -- 0x055 key items, 0x113/0x118 currencies, 0x110/0x111 Records of Eminence, and the NPC event
    -- packets (0x032, 0x033, 0x036, 0x052, 0x05C) so whatever an NPC does in reply is captured
    if recording and (id == 0x034 or id == 0x03C or id == 0x055 or id == 0x110 or id == 0x111
                      or id == 0x113 or id == 0x118
                      or id == 0x032 or id == 0x033 or id == 0x036 or id == 0x052 or id == 0x05C) then
        log('incoming', id, data)
    end
    if id == 0x034 and busy and not busy.menu then
        local p = packets.parse('incoming', data)
        if p['NPC'] == busy.npc.id then
            -- parameters 1 and 2 (uint32 at packet offsets 0x08 and 0x0C; Lua strings are 1-indexed)
            local params = {}
            for i = 0, 7 do params[i + 1] = u32(data, 8 + i * 4) end
            busy.menu = {id = p['Menu ID'], zone = p['Zone'],
                         p1 = data:byte(9) + data:byte(10) * 256,
                         p2 = data:byte(13) + data:byte(14) * 256, params = params}
            local report = busy.job and busy.job.timer and busy.job.timer.report_param
            if report and char_name() then
                -- parameter `report_param` looks like a bit mask of the canteens ready (7 = three, 3 = two)
                local mask, n = params[report], 0
                for i = 0, 15 do
                    if math.floor(mask / 2 ^ i) % 2 == 1 then n = n + 1 end
                end
                timer_reported[char_name() .. ':' .. busy.job.timer.key] = {ready = n, at = os.time()}
            end
            if busy.job and busy.job.timer then
                -- keep the NPC's menu parameters for timed key items: they may encode what is left
                local f = io.open(windower.addon_path .. 'visits.log', 'a')
                if f then
                    local ps = {}
                    for i = 0, 7 do ps[#ps + 1] = ('%X'):format(u32(data, 8 + i * 4)) end
                    f:write(('%s %s menu=%d held=%s params=%s\n'):format(
                        os.date('%Y-%m-%d %H:%M:%S'), tostring(busy.npc.name), p['Menu ID'],
                        tostring(ki_count(busy.job.name)), table.concat(ps, ' ')))
                    f:close()
                end
            end
            local want_menu = busy.job and busy.job.menu_id
            if want_menu and p['Menu ID'] ~= want_menu then
                -- not the recorded menu (e.g. the "???" examine dialog before the Pilgrim Moogle
                -- spawns): close it and poke again, at most three times
                local b = busy
                b.tries = (b.tries or 0) + 1
                if b.tries <= 3 then
                    coroutine.schedule(function()
                        if busy ~= b then return end
                        send_choice(0)
                        coroutine.sleep(2.5)
                        if busy ~= b then return end
                        b.menu = nil
                        send_poke(b.npc)
                    end, 0.3)
                else
                    say(('Got menu %d from %s but expected %d. Aborting.'):format(
                        p['Menu ID'], tostring(b.npc.name), want_menu))
                    busy = nil
                end
                return true
            end
            if busy.job and busy.job.gem_cost then
                -- the gem NPCs' menu shows the merit points (parameter 3): do not try a gem we cannot pay for
                local b, merits = busy, busy.menu.params[3]
                if merits < busy.job.gem_cost then
                    say(('Not enough merit points for %s (have %d, need %d).'):format(
                        busy.job.name, merits, busy.job.gem_cost))
                    coroutine.schedule(function()
                        if busy == b then send_choice(0); finish(b) end
                    end, 0.3)
                    return true
                end
            end
            if busy.job and busy.job.kind == 'orb' then
                -- Shami's menu carries the stored balances: read them, and do not try what we cannot pay
                local b, o = busy, busy.job.orb
                local bal = decode_seals(busy.menu.params)
                seal_balances[char_name()] = bal
                if bal[o.store] < o.cost then
                    say(('Not enough stored %ss for %s (have %d, need %d).'):format(
                        orb_data.stores[o.store], o.name, bal[o.store], o.cost))
                    coroutine.schedule(function()
                        if busy == b then send_choice(0); finish(b) end
                    end, 0.3)
                    return true
                end
            end
            coroutine.schedule(busy.shop and shop_choose or run_steps, 0.3)
            return true  -- suppress the menu; we answer it ourselves
        end
    end
    if id == 0x03C and busy and busy.shop and busy.menu and not busy.buying then
        -- the list can arrive in several packets; collect them, then buy once they stop
        local p = packets.parse('incoming', data)
        local i = 1
        while p['Item ' .. i] and p['Item ' .. i] ~= 0 do
            -- only the low byte of the slot field is real; the high byte is noise
            busy.live[p['Item ' .. i]] = {slot = p['Shop Slot ' .. i] % 256, price = p['Price ' .. i]}
            i = i + 1
        end
        local b = busy
        b.token = b.token + 1
        local t = b.token
        coroutine.schedule(function()
            if busy == b and b.token == t then shop_buy() end
        end, 1.0)
        return true  -- suppress the shop window
    end
end)

windower.register_event('outgoing chunk', function(id, data, modified, injected)
    if id == 0x10C and learning and not injected then
        local q = packets.parse('outgoing', data)['RoE Quest']
        unm_ids[learning] = q
        save_unm_ids()
        say(('Learned %s = objective %d.'):format(learning, q))
        learning = nil
    end
    if not recording or injected then return end
    -- log everything but the constant position updates, so we can spot a shop-close packet
    if id ~= 0x015 then log('outgoing', id, data) end
end)

----------------------------------------------------------------------
-- Unity NMs
----------------------------------------------------------------------
local function unms_in(zone)
    local list = {}
    for _, u in ipairs(unm_data) do
        if zone and norm(u.zone) == norm(zone) then list[#list + 1] = u end
    end
    return list
end

local function describe_unms(list)
    local parts = {}
    for _, u in ipairs(list) do
        parts[#parts + 1] = ('%s (lv %d, %d accolades, Wanted %d, junctions %s, Unity Warp %s)'
            ):format(u.name, u.level, u.accolades, u.category, u.junctions, u.warp or '?')
    end
    return table.concat(parts, '; ')
end

local function unm_ours()
    local c = char_name()
    if not c then return {} end
    unm_active_all[c] = unm_active_all[c] or {}
    return unm_active_all[c]
end

-- Cancel Unity NM objectives that do not belong to this zone: the ones this addon set, and, with
-- 'cleanup all', any Unity NM objective. Run inside a coroutine (it pauses between cancels).
local function unm_cleanup(zone_en)
    if not settings.unm_cleanup or not roe_known then return end
    local keep = {}
    for _, u in ipairs(unms_in(zone_en)) do
        if unm_id_of(u) then keep[unm_id_of(u)] = true end
    end
    local ours, victims = unm_ours(), {}
    for id, name in pairs(ours) do
        if not keep[id] then victims[#victims + 1] = {id = id, name = name} end
    end
    if settings.unm_cleanup_all then
        for _, u in ipairs(unm_data) do
            local id = unm_id_of(u)
            if id and not keep[id] and not ours[id] then victims[#victims + 1] = {id = id, name = u.name} end
        end
    end
    for _, v in ipairs(victims) do
        ours[v.id] = nil
        if roe_active[v.id] then
            packets.inject(packets.new('outgoing', 0x10D, {['RoE Quest'] = v.id}))
            say('Cleared the objective for ' .. v.name .. ' (not in this zone).')
            coroutine.sleep(0.5)
        end
    end
    save_unm_active()
end

-- On entering a zone that has Unity NMs, say so, and remind about recording while their
-- Records of Eminence objective ids are still unknown.
windower.register_event('zone change', function(new_zone)
    coroutine.schedule(function()
        local z = res.zones[new_zone]
        local list = unms_in(z and z.en)
        unm_cleanup(z and z.en)
        if #list == 0 then return end
        say(('Unity NMs in %s: %s'):format(z.en, describe_unms(list)))
        local missing = {}
        for _, u in ipairs(list) do
            if not unm_id_of(u) then missing[#missing + 1] = u.name end
        end
        if #missing > 0 then
            say(('Objective id not learned yet for: %s. Run //ms unm learn <name>, then set that Wanted '
                .. 'objective by hand in the Records of Eminence menu (Unity, Wanted).')
                :format(table.concat(missing, ', ')))
        end
    end, 5)
end)

local function set_objective(id)
    packets.inject(packets.new('outgoing', 0x10C, {['RoE Quest'] = id}))
end

local function nearby_junction()
    for _, m in pairs(windower.ffxi.get_mob_array()) do
        if m.is_npc and m.name and norm(m.name):find('ethereal junction', 1, true)
           and m.distance < settings.unm_range ^ 2 then
            return true
        end
    end
    return false
end

-- Keep the zone's Unity NM objectives set: on a timer, in 'zone' mode anywhere in the zone, in
-- 'junction' mode only near an Ethereal Junction. One packet per tick, at most one try a minute
-- per objective, and nothing once all 30 objective slots are used.
local unm_last_set, unm_full_warned, unm_startup_done = {}, 0, false
windower.register_event('login', function() unm_startup_done = false end)
unm_tick = function()
    if recording or paused or busy or not settings.enabled or settings.unm_mode == 'off' then return end
    if not unm_startup_done and roe_known and char_name() then
        -- once per login, once the objective list has arrived: clear leftovers from another zone
        unm_startup_done = true
        coroutine.schedule(function() unm_cleanup(zone_name()) end, 5)
    end
    local player, info = windower.ffxi.get_player(), windower.ffxi.get_info()
    if not player or not info.logged_in or info.mog_house then return end
    local list = unms_in(zone_name())
    if #list == 0 then return end
    if settings.unm_mode == 'junction' and not nearby_junction() then return end
    local now = os.time()
    for _, u in ipairs(list) do
        local id = unm_id_of(u)
        if id and not roe_active[id] and now - (unm_last_set[id] or 0) >= 60 then
            if roe_known and roe_count >= 30 then
                if now - unm_full_warned >= 300 then
                    unm_full_warned = now
                    say('All 30 Records of Eminence slots are in use, so ' .. u.name .. ' was not set.')
                end
                return
            end
            unm_last_set[id] = now
            unm_ours()[id] = u.name
            save_unm_active()
            say(('Setting the Records of Eminence objective for %s.'):format(u.name))
            set_objective(id)
            return
        end
    end
end

----------------------------------------------------------------------
-- commands
----------------------------------------------------------------------
local function refresh_ui()
    for _, b in ipairs({ui, nui_ui}) do
        if type(b) == 'table' and b.refresh then pcall(b.refresh) end
    end
end

-- The commands, in groups: one function may only refer to 60 outer variables, and a single
-- handler for every command went over that. Each group returns true if it handled the command.
local command_groups = {}

command_groups[#command_groups + 1] = function(cmd, args)
    if cmd == 'on' or cmd == 'off' then
        settings.enabled = (cmd == 'on'); settings:save()
        say('Auto-restock ' .. cmd)
    elseif cmd == 'record' then
        recording = (norm(args[1]) ~= 'off')
        say('Recording ' .. (recording and 'ON (automation paused). Do the transaction by hand.' or 'OFF')
            .. ' Log: addons/mogstocker/record.log')
    elseif cmd == 'check' then
        local bad = 0
        for _, e in ipairs(npcs) do
            for _, j in ipairs(e.jobs) do
                if j.kind == 'ki_set' then
                    for _, n in ipairs(j.names) do
                        if not ki_list(n) then bad = bad + 1; say('Unresolved: ' .. n) end
                    end
                elseif (j.kind == 'ki' and not ki_list(j.name))
                or (j.kind == 'trade' and (not ki_list(j.gives) or not item_id(j.item))) then
                    bad = bad + 1; say('Unresolved: ' .. e.name .. ' / ' .. job_label(j))
                end
            end
        end
        for name in pairs(gem_data.anchors) do
            if not ki_list(name) then bad = bad + 1; say('Unresolved gem name: ' .. name) end
        end
        say(bad == 0 and 'All names resolve.' or (bad .. ' unresolved name(s).'))
    elseif cmd == 'resume' then
        paused = false
        say('Resumed.')
    elseif cmd == 'now' then
        last_try = {}
        paused = false
        say('Retry timers cleared; jobs will run again when you are near their NPCs.')
    elseif cmd == 'stock' or cmd == 'add' or cmd == 'remove' or cmd == 'list' then
        if cmd ~= 'stock' then table.insert(args, 1, cmd) end
        local sub = norm(args[1])
        if sub == 'add' and #args >= 3 then
            local n = tonumber(args[#args])
            local name = (table.concat(args, ' ', 2, #args - 1):gsub('"', ''))
            if not n or n < 1 then
                say('Usage: //ms stock add <item name> <stacks>')
            elseif not item_id(name) then
                say('Unknown item: ' .. name)
            else
                name = res.items[item_id(name)].en  -- store the proper in-game name
                stock[name] = {enabled = true, stacks = math.floor(n)}
                save_stock()
                say(('Keeping %d stack(s) of %s.'):format(math.floor(n), name))
                if not toggle_on('curio') then
                    say('The Curio shop is switched off, so nothing is bought yet: //ms toggle curio on (or the Curio tab of //ms ui).')
                end
            end
        elseif sub == 'remove' and args[2] then
            local want = norm((table.concat(args, ' ', 2):gsub('"', '')))
            for k in pairs(stock) do
                if norm(k) == want then stock[k] = nil end
            end
            save_stock()
            say('Removed ' .. want)
        elseif sub == 'list' then
            local names = sorted_stock_names()
            if #names == 0 then say('Stock list is empty.') end
            for _, name in ipairs(names) do
                say(('[%s] %s: %d stack(s)'):format(stock[name].enabled ~= false and 'x' or ' ', name, stock[name].stacks))
            end
        else
            say('//ms stock add <item name> <stacks> | remove <item name> | list')
        end
    elseif cmd == 'ki' and args[1] then
        local want = norm((table.concat(args, ' '):gsub('"', '')))
        local found = 0
        for _, id in ipairs(windower.ffxi.get_key_items()) do
            local k = res.key_items[id]
            if k and norm(k.en):find(want, 1, true) then
                found = found + 1
                say(('Held key item %d: %s'):format(id, k.en))
            end
        end
        if found == 0 then say('No held key item matches "' .. want .. '"') end
    else
        return false
    end
    return true
end

command_groups[#command_groups + 1] = function(cmd, args)
    if cmd == 'gem' then
        local sub = norm(args[1])
        local text = norm((table.concat(args, ' ', 2):gsub('"', '')))
        if sub == 'add' and text ~= '' then
            local hits = {}
            for name in pairs(gem_slots()) do
                if norm(name):find(text, 1, true) then hits[#hits + 1] = name end
            end
            table.sort(hits)
            if #hits == 0 then
                say('No known gem matches "' .. text .. '". //ms gem known lists them.')
            elseif #hits > 1 then
                say('Several match, be more specific: ' .. table.concat(hits, ', '))
            elseif in_list(gems, hits[1]) then
                say(hits[1] .. ' is already on the list.')
            else
                gems[#gems + 1] = hits[1]
                save_gems()
                say('Keeping stocked: ' .. hits[1])
            end
        elseif sub == 'remove' and text ~= '' then
            for i = #gems, 1, -1 do
                if norm(gems[i]):find(text, 1, true) then say('Removed ' .. table.remove(gems, i)) end
            end
            save_gems()
        elseif sub == 'list' then
            if #gems == 0 then say('No gems designated. //ms gem add <name>') end
            for i, name in ipairs(gems) do
                say(('%d. %s [%s]'):format(i, name, has_ki(name) and 'held' or 'missing'))
            end
        elseif sub == 'known' then
            local list = {}
            for name, g in pairs(gem_slots()) do list[#list + 1] = {name = name, slot = g.slot, id = g.id, cost = g.cost} end
            table.sort(list, function(a, b) return a.slot < b.slot end)
            say(#list .. ' phantom gems the NPCs sell, in menu order (slot: name, merit cost):')
            for _, g in ipairs(list) do say(('%d: %s, %d merits'):format(g.slot, g.name, g.cost)) end
        elseif sub == 'verify' then
            for name, want in pairs(gem_data.anchors) do
                local got = gem_slot_of(name)
                say(('%s: table slot %s, recorded slot %d -> %s'):format(
                    name, tostring(got), want, got == want and 'OK' or 'MISMATCH'))
            end
            local bad = 0
            for slot, g in pairs(gem_data.gems) do
                if g.oi ~= slot * 256 + 2 then bad = bad + 1; say(('Slot %d: option %d is not slot*256+2'):format(slot, g.oi)) end
                if not res.key_items[g.ki] then bad = bad + 1; say(('Slot %d: key item id %d is not in resources'):format(slot, g.ki)) end
            end
            if bad > 0 then say(bad .. ' problem(s) in gem_data.lua.') end
            say(gem_slots_ok() and 'Slots match the recordings.'
                or 'Slots do NOT match the recordings; gem buying stays off.')
        else
            say('//ms gem add|remove <name> | list | known | verify')
        end
    elseif cmd == 'delve' then
        local sub = norm(args[1])
        local text = norm((table.concat(args, ' ', 2):gsub('"', '')))
        if sub == 'add' and text ~= '' then
            local hits = {}
            for _, c in ipairs(delve_data.colors) do
                if norm(c):find(text, 1, true) then hits[#hits + 1] = c end
            end
            if #hits ~= 1 then
                say('Pick one color: ' .. table.concat(delve_data.colors, ', '))
            elseif in_list(delves, hits[1]) then
                say(hits[1] .. ' is already on the list.')
            else
                delves[#delves + 1] = hits[1]
                save_delves()
                say('Keeping stocked: ' .. hits[1] .. ' yantric planchette')
            end
        elseif sub == 'remove' and text ~= '' then
            for i = #delves, 1, -1 do
                if norm(delves[i]):find(text, 1, true) then say('Removed ' .. table.remove(delves, i)) end
            end
            save_delves()
        elseif sub == 'list' then
            if #delves == 0 then say('No colors designated. //ms delve add <color>') end
            local map = delve_pairs()
            for i, color in ipairs(delves) do
                local m = map[color]
                local rocks = 0
                if m.rock then
                    local _, c = find_item(m.rock.name)
                    rocks = c or 0
                end
                say(('%d. %s planchette [%s], rocks in inventory: %d'):format(
                    i, color, has_ki(m.ki_name) and 'held' or 'missing', rocks))
            end
        elseif sub == 'verify' then
            local map = delve_pairs()
            for _, color in ipairs(delve_data.colors) do
                local m = map[color]
                say(('%s: rock %s, planchette key item %s'):format(color,
                    m.rock and ('%s (%d)'):format(m.rock.name, m.rock.id) or 'NOT FOUND',
                    m.ki_id and tostring(m.ki_id) or 'NOT FOUND'))
            end
            say(delve_slots_ok() and 'Matches the recorded trades (rock 8755 to 2529, rock 8756 to 2530).'
                or 'Does NOT match the recorded trades; delve trading stays off.')
        else
            say('//ms delve add|remove <color> | list | verify')
        end
    else
        return false
    end
    return true
end

command_groups[#command_groups + 1] = function(cmd, args)
    if cmd == 'unm' then
        local sub = norm(args[1])
        local text = norm((table.concat(args, ' ', 2):gsub('"', '')))
        if sub == 'here' then
            local list = unms_in(zone_name())
            say(#list == 0 and ('No Unity NMs in ' .. tostring(zone_name()) .. '.')
                or ('Unity NMs here: ' .. describe_unms(list)))
        elseif sub == 'find' and text ~= '' then
            local n = 0
            for _, u in ipairs(unm_data) do
                if norm(u.name):find(text, 1, true) or norm(u.zone):find(text, 1, true) then
                    n = n + 1
                    say(('%s: %s, %d accolades, objective id %s'):format(
                        u.name, u.zone, u.accolades, tostring(unm_id_of(u))))
                end
            end
            if n == 0 then say('No Unity NM or zone matches "' .. text .. '".') end
        elseif sub == 'learn' or sub == 'set' or sub == 'unset' then
            local hits = {}
            for _, u in ipairs(unm_data) do
                if text ~= '' and norm(u.name):find(text, 1, true) then hits[#hits + 1] = u end
            end
            if #hits ~= 1 then
                say('Name one Unity NM, e.g. //ms unm ' .. sub .. ' Emperor Arthro')
            elseif sub == 'learn' then
                learning = hits[1].name
                say(('Now set the Wanted objective for %s by hand in the Records of Eminence menu; '
                    .. 'I will remember its id.'):format(learning))
            elseif not unm_id_of(hits[1]) then
                say('No objective id learned for ' .. hits[1].name .. ' yet. Use //ms unm learn.')
            elseif sub == 'set' then
                set_objective(unm_id_of(hits[1]))
                say('Set ' .. hits[1].name .. '.')
            else
                packets.inject(packets.new('outgoing', 0x10D, {['RoE Quest'] = unm_id_of(hits[1])}))
                say('Cancelled ' .. hits[1].name .. '.')
            end
        elseif sub == 'mode' then
            if text == 'off' or text == 'junction' or text == 'zone' then
                settings.unm_mode = text
                settings:save()
                say('Unity NM objectives: ' .. text)
            else
                say('//ms unm mode off | junction | zone')
            end
        elseif sub == 'cleanup' then
            if text == 'on' or text == 'off' or text == 'all' then
                settings.unm_cleanup = (text ~= 'off')
                settings.unm_cleanup_all = (text == 'all')
                settings:save()
                say('Objective cleanup after you zone: ' .. text)
            else
                say('//ms unm cleanup on (ones I set) | all (any Unity NM objective) | off')
            end
        elseif sub == 'status' then
            say(('mode=%s, range=%d, active objectives: %s'):format(
                settings.unm_mode, settings.unm_range, roe_known and tostring(roe_count) .. '/30' or 'not synced yet'))
            for _, u in ipairs(unms_in(zone_name())) do
                local id = unm_id_of(u)
                say(('  %s: id %s, %s'):format(u.name, tostring(id),
                    id and (roe_active[id] and 'active' or 'not set') or 'id not learned'))
            end
            say('Ethereal Junction within range: ' .. tostring(nearby_junction()))
            for _, m in pairs(windower.ffxi.get_mob_array()) do
                if m.is_npc and m.name and m.distance < 400 then
                    say(('  nearby: %s (%.0f yalms)'):format(m.name, math.sqrt(m.distance)))
                end
            end
        elseif sub == 'check' then
            local known, bad = {}, 0
            for _, z in pairs(res.zones) do known[norm(z.en)] = true end
            for _, u in ipairs(unm_data) do
                if not known[norm(u.zone)] then bad = bad + 1; say('Zone name not in resources: ' .. u.zone) end
            end
            say(bad == 0 and (#unm_data .. ' Unity NMs; every zone name resolves.') or (bad .. ' zone name(s) unresolved.'))
        else
            say('//ms unm here | find <text> | learn|set|unset <name> | mode off|junction|zone | cleanup on|all|off | status | check')
        end
    else
        return false
    end
    return true
end

command_groups[#command_groups + 1] = function(cmd, args)
    if cmd == 'timer' then
        local sub = norm(args[1])
        local function find_def(key)
            for _, d in ipairs(timer_defs()) do
                if d.key == norm(key) then return d end
            end
        end
        if sub == 'set' and args[2] then
            local d = find_def(args[2])
            local hours = {}
            for i = 3, #args do
                local h = tonumber(args[i])
                if h then hours[#hours + 1] = h end
            end
            if not d then
                say('Timers: moglophone, canteen')
            elseif #hours == 0 then
                say('//ms timer set <name> <hours until a charge is ready> [one number per charge in use]')
            else
                local rec = timer_rec(d.key, true)
                if not rec then
                    say('Log in first.')
                else
                    rec.taken, rec.backoff = {}, 0
                    local window = (d.t.hours or 21) * 3600
                    for _, h in ipairs(hours) do
                        if #rec.taken < (d.t.charges or 1) then
                            rec.taken[#rec.taken + 1] = os.time() + h * 3600 - window
                        end
                    end
                    save_timers()
                    say(d.ki .. ' timer updated.')
                end
            end
        elseif sub == 'clear' and args[2] then
            local d = find_def(args[2])
            local rec = d and timer_rec(d.key, true)
            if rec then
                rec.taken, rec.backoff = {}, 0
                save_timers()
                say(d.ki .. ' marked as ready.')
            else
                say('Timers: moglophone, canteen')
            end
        else
            for _, d in ipairs(timer_defs()) do
                local rec = timer_rec(d.key)
                local avail, soonest = timer_state(d.t)
                local held = ki_count(d.ki)
                local line
                if not rec then
                    line = 'no history yet (assumed ready)'
                elseif avail == 0 then
                    line = 'none ready, next in ' .. fmt_wait((soonest or os.time()) - os.time())
                else
                    line = ('%d of %d ready'):format(avail, d.t.charges or 1)
                    if soonest then line = line .. ', next charge back in ' .. fmt_wait(soonest - os.time()) end
                end
                say(('%s at %s (%s): %s%s'):format(d.ki, d.npc, tostring(d.zone), line,
                    (held or 0) > 0 and ' [you hold one]' or ''))
                local rep = timer_reported[(char_name() or '') .. ':' .. d.key]
                if rep then
                    say(('    last menu reading: %d of %d ready (unconfirmed decoding)'):format(rep.ready, d.t.charges or 1))
                end
            end
            say('Estimates come from collections seen on this character, not read from the NPC.')
        end
    elseif cmd == 'orb' then
        local sub = norm(args[1])
        local text = norm((table.concat(args, ' ', 2):gsub('"', '')))
        if sub == 'add' and text ~= '' then
            local hits = {}
            for _, o in ipairs(orb_data.orbs) do
                if norm(o.name):find(text, 1, true) then hits[#hits + 1] = o.name end
            end
            if #hits == 0 then
                say('No orb matches "' .. text .. '". //ms orb known lists them.')
            elseif #hits > 1 then
                say('Several match, be more specific: ' .. table.concat(hits, ', '))
            elseif in_list(orbs, hits[1]) then
                say(hits[1] .. ' is already on the list.')
            else
                orbs[#orbs + 1] = hits[1]
                save_orbs()
                say('Keeping stocked: ' .. hits[1])
            end
        elseif sub == 'remove' and text ~= '' then
            for i = #orbs, 1, -1 do
                if norm(orbs[i]):find(text, 1, true) then say('Removed ' .. table.remove(orbs, i)) end
            end
            save_orbs()
        elseif sub == 'known' then
            for _, o in ipairs(orb_data.orbs) do
                say(('%d: %s, %d %ss'):format(o.option, o.name, o.cost, orb_data.stores[o.store]))
            end
        elseif sub == 'seals' or sub == 'list' then
            if sub == 'list' then
                if #orbs == 0 then say('No orbs designated. //ms orb add <name>') end
                for i, name in ipairs(orbs) do
                    local id = item_id(name)
                    say(('%d. %s [%s]'):format(i, name, (id and held_count(id) > 0) and 'held' or 'missing'))
                end
            end
            local bal = seal_balances[char_name() or '']
            if bal then
                for i, name in ipairs(orb_data.stores) do say(('  stored %ss: %d'):format(name, bal[i])) end
            else
                say('Stored balances are read when the NPC next opens its menu (not seen yet).')
            end
        elseif sub == 'verify' then
            for _, name in ipairs(orb_data.stores) do
                say(('%s: %s'):format(name, item_id(name) and 'resolves' or 'NOT FOUND'))
            end
            local bad = 0
            for _, o in ipairs(orb_data.orbs) do
                if not item_id(o.name) then bad = bad + 1; say('Orb not found in resources: ' .. o.name) end
            end
            say(bad == 0 and 'All orb names resolve.' or (bad .. ' orb name(s) unresolved.'))
        else
            say('//ms orb add|remove <name> | list | known | seals | verify')
        end
    else
        return false
    end
    return true
end

command_groups[#command_groups + 1] = function(cmd, args)
    if cmd == 'toggle' or cmd == 'toggles' then
        -- every on/off switch the window has, by name
        local names, known = {}, {}
        local function note(n) if n and not known[n] then known[n] = true; names[#names + 1] = n end end
        for _, e in ipairs(npcs) do
            note(e.toggle)
            for _, j in ipairs(e.jobs) do note(j.toggle) end
        end
        local which, state = norm(args[1]), norm(args[2])
        if known[which] and (state == 'on' or state == 'off') then
            toggles[which] = (state == 'on')
            save_toggles()
            say(('%s: %s'):format(which, state))
        else
            for _, n in ipairs(names) do say(('  %-12s %s'):format(n, toggle_on(n) and 'on' or 'off')) end
            say('//ms toggle <name> on|off')
        end
    elseif cmd == 'click' then
        local sub = norm(args[1])
        if sub == 'on' or sub == 'off' then
            toggles.limbus = (sub == 'on')        -- the same switch as the window's Limbus row
            save_toggles()
            say('Clicking the listed "???" NPCs: ' .. sub)
        else
            say(('Clicking "???" NPCs: %s. //ms click on | off'):format(toggle_on('limbus') and 'on' or 'off'))
            for _, e in ipairs(npcs) do
                if e.click then
                    local z = e.zones[1]
                    local rec = limbus_rec(z)
                    local when = 'no click recorded yet'
                    if rec and (rec.received or 0) > 0 then
                        when = os.date('last received %a %d %b %H:%M, next after ', rec.received)
                            .. os.date('%a %d %b %H:%M', rec.received + (e.days or 7) * 86400)
                    end
                    say(('  %s (%s): %s'):format(z, tostring(e.item), when))
                end
            end
        end
    elseif cmd == 'ui' then
        local function backend()
            if settings.ui_backend ~= 'texts' and nui_ok and type(nui_ui) == 'table' and nui_ui.available
               and not nui_ui.dead() then
                return nui_ui, 'nui'
            end
            if ui_ok and type(ui) == 'table' and ui.toggle then return ui, 'texts' end
        end
        local sub = norm(args[1])
        local b, which = backend()
        if sub == 'backend' then
            if args[2] == 'auto' or args[2] == 'texts' then
                settings.ui_backend = args[2]
                settings:save()
                say('Window style: ' .. args[2] .. '. Close and reopen the window (//ms ui) to switch.')
            else
                say('//ms ui backend auto | texts')
            end
        elseif sub == 'status' then
            say(('window: %s (setting: %s)'):format(which or 'none', tostring(settings.ui_backend)))
            if nui_ok and type(nui_ui) == 'table' then
                if nui_ui.available then
                    local st = nui_ui.status()
                    say('  nui: ' .. tostring(st.describe or st.message))
                else
                    say('  nui not available (build libs/_mogstocker.dll, see plugin/README.md): ' .. tostring(nui_ui.reason))
                end
            else
                say('  nui module failed to load: ' .. tostring(nui_ui))
            end
            if not ui_ok then say('  plain window failed to load: ' .. tostring(ui)) end
        elseif not b then
            say('No window could be loaded: ' .. tostring(ui))
        else
            for _, other in ipairs({ui, nui_ui}) do                -- only one window at a time
                if other ~= b and type(other) == 'table' and other.hide then pcall(other.hide) end
            end
            local ok, err
            if sub == 'pos' and tonumber(args[2]) and tonumber(args[3]) then
                settings.ui_x, settings.ui_y = tonumber(args[2]), tonumber(args[3])
                settings:save()
                ok, err = pcall(b.refresh)
            elseif sub == 'off' or sub == 'close' then
                ok, err = pcall(b.hide)
            elseif sub == 'on' or sub == 'open' then
                ok, err = pcall(b.show)
            else
                ok, err = pcall(b.toggle)
            end
            if not ok then say('Window error: ' .. tostring(err)) end
        end
    else
        return false
    end
    return true
end

command_groups[#command_groups + 1] = function(cmd, args)
    if cmd == 'why' then
        local player = windower.ffxi.get_player()
        local zone = zone_name()
        say(('zone=%s status=%s busy=%s paused=%s recording=%s enabled=%s'):format(
            tostring(zone), tostring(player and player.status), tostring(busy ~= nil),
            tostring(paused), tostring(recording), tostring(settings.enabled)))
        for _, e in ipairs(npcs) do
            if in_list(e.zones, zone) then
                local npc = find_npc(e)
                if not npc then
                    say(e.name .. ': NOT FOUND (the name must match exactly). NPCs within 10 yalms:')
                    for _, m in pairs(windower.ffxi.get_mob_array()) do
                        if m.is_npc and m.name and m.distance < 100 then say('  ' .. m.name) end
                    end
                else
                    say(('%s: found at %.1f yalms (range %.1f)'):format(e.name, math.sqrt(npc.distance), settings.range))
                    for _, j in ipairs(expand_jobs(e)) do
                        local key = e.name .. ':' .. job_label(j)
                        local wait = math.max(0, settings.retry - (os.time() - (last_try[key] or 0)))
                        say(('  %s: needed=%s, retry wait %ds'):format(job_label(j), tostring(job_needed(e, j)), wait))
                    end
                end
            end
        end
    elseif cmd == 'status' then
        say(('enabled=%s paused=%s recording=%s range=%.1f zone=%s'):format(
            tostring(settings.enabled), tostring(paused), tostring(recording), settings.range, tostring(zone_name())))
    else
        return false
    end
    return true
end

windower.register_event('addon command', function(cmd, ...)
    local args = {...}
    cmd = norm(cmd ~= nil and cmd or 'status')
    local handled = false
    for _, group in ipairs(command_groups) do
        if group(cmd, args) then handled = true; break end
    end
    if not handled then
            say('//ms on|off|resume|now|status|why|check|ki <name>|record [off]|stock add|remove|list|gem add|remove|list|known|verify|delve add|remove|list|verify|orb add|remove|list|known|seals|verify|click on|off|toggle|ui|timer|unm here|find|check')
    end
    refresh_ui()
end)

-- The clickable windows (//ms ui): the plain one and the nui one share this api. They edit the same
-- lists and settings the commands do.
local ui_api = {
        res = res, norm = norm, say = say, settings = settings,
        toggle_get = toggle_on,
        is_paused = function() return paused end,
        resume = function() paused = false end,
        toggle_set = function(k, v) toggles[k] = v; save_toggles() end,
        stock = stock, save_stock = save_stock,
        curio_catalog = (function()
            for _, e in ipairs(npcs) do
                if e.catalog then return e.catalog end
            end
            return {}
        end)(),
        gems = gems, save_gems = save_gems,
        delves = delves, save_delves = save_delves, delve_colors = delve_data.colors,
        orbs = orbs, save_orbs = save_orbs, orb_list = orb_data.orbs,
        gem_label = function(name)
            local g = gem_info(name)
            return g and ('%s   (%d merits)'):format(name, g.cost) or name
        end,
        gem_names = function()
            local list = {}
            for name, g in pairs(gem_slots()) do list[#list + 1] = {name = name, slot = g.slot} end
            table.sort(list, function(a, b) return a.slot < b.slot end)
            local names = {}
            for _, g in ipairs(list) do names[#names + 1] = g.name end
            return names
        end,
}
for _, backend in ipairs({ui, nui_ui}) do
    if type(backend) == 'table' and backend.init then
        local ok, err = pcall(backend.init, ui_api)
        if not ok then say('Window setup failed: ' .. tostring(err)) end
    end
end
