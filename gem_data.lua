-- Phantom gem menu data for the three gem NPCs (Trisvain, Raving Opossum, Mimble-Pimble).
--
-- The table below was supplied with the project: for each menu slot, the key item it sells, its cost in
-- merit points, and `oi`, the dialog option that buys it. `oi` is slot * 256 + 2, which matches both
-- recorded purchases at Mimble-Pimble (record.log):
--   Avatar phantom gem:     slot 14, option 3586, no page step
--   Feared One phantom gem: slot 18, option 4610, after automated option 259 (page 2)
--
-- The menu order is NOT the key item id order: slot 1 is Stellar Fulcrum (id 2470) and slot 2 is
-- Celestial Nexus (id 2469). Slots come from this table, never from sorting ids. Wyrm God and Orb of
-- Radiance phantom gems (ids 3261 and 3356) are not sold here.
--
-- The NPC menu also shows the player's current merit points (menu parameter 3), so the addon can check
-- the cost before it buys.
--
-- Gem buying stays off unless the two recorded gems sit at their recorded slots (//ms gem verify).
--
-- UNCONFIRMED: where the menu's page break falls. Slot 14 is on the first page and slot 18 needs the
-- "next page" choice, so the page size is between 15 and 18. Gems whose page depends on the exact size
-- (slots 15 to 17) are skipped until it is known. page_size can be set once it is.
return {
    page_size = nil,
    page_size_min = 15,
    page_size_max = 18,
    anchors = {
        ['Avatar phantom gem']     = 14,
        ['Feared One phantom gem'] = 18,
    },
    -- [slot] = {ki = key item id, cost = merit points, oi = purchase option}
    gems = {
        [0]  = {ki = 2468, cost = 10, oi = 2},      -- Shadow Lord
        [1]  = {ki = 2470, cost = 10, oi = 258},    -- Stellar Fulcrum
        [2]  = {ki = 2469, cost = 10, oi = 514},    -- Celestial Nexus
        [3]  = {ki = 2471, cost = 15, oi = 770},    -- Apathy
        [4]  = {ki = 2472, cost = 15, oi = 1026},   -- Arrogance
        [5]  = {ki = 2473, cost = 15, oi = 1282},   -- Envy
        [6]  = {ki = 2474, cost = 15, oi = 1538},   -- Cowardice
        [7]  = {ki = 2475, cost = 15, oi = 1794},   -- Rage
        [8]  = {ki = 2476, cost = 20, oi = 2050},   -- Pentacide Perpetrator
        [9]  = {ki = 2545, cost = 10, oi = 2306},   -- Savage
        [10] = {ki = 2546, cost = 10, oi = 2562},   -- Warrior's Path
        [11] = {ki = 2556, cost = 10, oi = 2818},   -- Puppet in Peril
        [12] = {ki = 2557, cost = 10, oi = 3074},   -- Legacy
        [13] = {ki = 2595, cost = 10, oi = 3330},   -- Head Wind
        [14] = {ki = 2619, cost = 10, oi = 3586},   -- Avatar
        [15] = {ki = 2923, cost = 10, oi = 3842},   -- Moonlit Path
        [16] = {ki = 2924, cost = 10, oi = 4098},   -- Waking the Beast
        [17] = {ki = 2925, cost = 10, oi = 4354},   -- Waking Dreams
        [18] = {ki = 2987, cost = 10, oi = 4610},   -- Feared One
        [19] = {ki = 2988, cost = 10, oi = 4866},   -- Dawn
        [20] = {ki = 3185, cost = 10, oi = 5122},   -- Stygian Pact
        [21] = {ki = 3186, cost = 10, oi = 5378},   -- Champion
        [22] = {ki = 3187, cost = 10, oi = 5634},   -- Divine
        [23] = {ki = 3188, cost = 10, oi = 5890},   -- Maiden
    },
}
