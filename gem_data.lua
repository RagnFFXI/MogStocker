-- Phantom gem menu data for the three gem NPCs (Trisvain, Raving Opossum, Mimble-Pimble).
--
-- From record.log (Mimble-Pimble, Port Windurst, menu 895): a purchase is one dialog choice
-- whose option is slot * 256 + 2, and gems on a later page need an automated page choice
-- first: page * 256 + 3.
--   Avatar phantom gem:     slot 14, option 3586, no page step  (so page 1 holds slot 14)
--   Feared One phantom gem: slot 18, option 4610, after automated option 259 (page 2)
--
-- The menu lists only gems the player does not already hold, but the option numbers use the
-- gem's fixed slot. Slots for every gem are derived from key item ids (gem_slots in
-- mogstocker.lua): slot = rank by key item id among all "... phantom gem" key items, from 0.
-- The anchors below are the two recorded purchases; gem buying stays off unless the derived
-- slots reproduce them (//ms gem verify).
--
-- Page size is not known exactly. Slot 14 is on the first page and slot 18 on the second, so
-- it is between 15 and 18. Gems whose page depends on the exact size (slots 15 to 17, and 30
-- upward) are skipped. Set page_size once it is confirmed, e.g. by counting the entries on
-- the first page for a character that is missing many gems.
return {
    page_size = nil,
    page_size_min = 15,
    page_size_max = 18,
    anchors = {
        ['Avatar phantom gem']     = 14,
        ['Feared One phantom gem'] = 18,
    },
}
