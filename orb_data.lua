-- Shami (Port Jeuno, H-8): stores Beastmen's Seals, Kindred's Seals and the three kinds of crest,
-- and sells orbs for them.
--
-- From record.log:
--   * Depositing is one trade (several stacks at once); the NPC answers with menu 321, which the
--     client closes with option 0.
--   * Shami's menu is 322. Choosing an orb is a single dialog choice (option = its position in the
--     list), and the NPC's menu parameters carry the stored balances:
--       parameter 1: low 16 bits = Beastmen's Seals, high 16 bits = Kindred's Seals
--       parameter 2: low 16 bits = Kindred's Crests, high 16 bits = High Kindred's Crests
--       parameter 3: Sacred Kindred's Crests
--   * The four recorded purchases each lowered exactly the expected balance by the expected amount,
--     which confirms the layout and that the options follow the wiki's orb order:
--       option 1  Cloudy Orb      20 Beastmen's Seals
--       option 6  Atropos Orb     30 Kindred's Seals
--       option 10 Phobos Orb      30 Kindred's Crests
--       option 15 Macrocosmic Orb 20 Sacred Kindred's Crests
-- The other options come from the same order (BG Wiki's Shami table) but were not recorded.
return {
    menu_id = 322,
    -- the five stores, in the order of the balances above
    stores = {"Beastmen's Seal", "Kindred's Seal", "Kindred's Crest",
              "High Kindred's Crest", "Sacred Kindred's Crest"},
    -- store = index into `stores`
    orbs = {
        {name = 'Cloudy Orb',      option = 1,  cost = 20, store = 1},
        {name = 'Sky Orb',         option = 2,  cost = 30, store = 1},
        {name = 'Star Orb',        option = 3,  cost = 40, store = 1},
        {name = 'Comet Orb',       option = 4,  cost = 50, store = 1},
        {name = 'Moon Orb',        option = 5,  cost = 60, store = 1},
        {name = 'Atropos Orb',     option = 6,  cost = 30, store = 2},
        {name = 'Clotho Orb',      option = 7,  cost = 30, store = 2},
        {name = 'Lachesis Orb',    option = 8,  cost = 30, store = 2},
        {name = 'Themis Orb',      option = 9,  cost = 99, store = 2},
        {name = 'Phobos Orb',      option = 10, cost = 30, store = 3},
        {name = 'Deimos Orb',      option = 11, cost = 50, store = 3},
        {name = 'Zelos Orb',       option = 12, cost = 30, store = 4},
        {name = 'Bia Orb',         option = 13, cost = 50, store = 4},
        {name = 'Microcosmic Orb', option = 14, cost = 10, store = 5},
        {name = 'Macrocosmic Orb', option = 15, cost = 20, store = 5},
    },
}
