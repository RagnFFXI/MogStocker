-- NPC / job table for Mog Stocker.
-- kind = 'ki'    : request a key item through the NPC menu
-- kind = 'trade' : trade `item` to the NPC, expecting key item `gives`
-- kind = 'shop'  : standard vendor buy (not implemented yet)
-- steps = { {option = N, unk1 = M}, ... } menu choices, filled in from
--         record.log (//ms record). Empty steps = job is skipped with a notice.

-- Dimmian's first menu choice restocks every missing Wildskeeper entry item.
-- Steps are from record.log. The automated packets in the recordings (13, 14, 12) varied
-- from visit to visit; sending only the confirmed pick (14) worked in testing.
-- `names` only decides WHEN to trigger (any one missing). Run //ms check to confirm
-- every name resolves.
local dimmian = {
    {kind = 'ki_set', name = 'Wildskeeper entry items', toggle = 'wildskeeper',
     names = {'Brier-proof net', 'Compass of transference', 'Magma mitigation set',
              'Resurrection retardant axe', 'Insulator tablet', 'Anti-glaciation gear'},
     steps = {{option = 14}}},
}

return {
    -- item id -> {option, slot, price}, decoded from the Port Bastok shop log (Windurst matched it)
    {name = 'Curio Vendor Moogle', zones = {'Port Windurst', 'Port Bastok'},
     jobs = {{kind = 'shop', toggle = 'curio'}}, catalog = require('curio_catalog')},
    {name = 'Curio Vendor Moogle', zones = {"Port San d'Oria"},
     jobs = {{kind = 'shop', toggle = 'curio'}}, catalog = require('curio_catalog'),
     assumed = 'assumed to have the same catalog and menu as the Port Windurst and Port Bastok ones'},

    -- The Pilgrim Moogle shows up as "???" until examined, so match that name too. Index 151 is the
    -- entity both recordings poked, which keeps this from matching any other "???" in Rabao.
    {name = 'Pilgrim Moogle', names = {'???', 'Pilgrim Moogle'}, index = 151, zones = {'Rabao'},
     -- Both step lists replay a recorded visit exactly, automated packets included: in the
     -- Moglophone II log the key item arrived right after an AUTOMATED packet (268), so
     -- automated choices can carry real actions here.
     jobs = {
         -- Moglophone: recorded as option 1 (auto) then option 4. The log was taken while already
         -- holding one, so what each of the two does is not yet confirmed.
         {kind = 'ki', name = 'Moglophone', toggle = 'moglophone', steps = {{option = 1, auto = true}, {option = 4}}, menu_id = 2001,
          timer = {key = 'moglophone', hours = 21, charges = 1}},
         -- Moglophone II: one key item id per copy held (3234-3236); up to 3, 3,000 segments each.
         -- Recorded purchase: 11 (auto), 268 (auto; key item arrived right after), 267 (auto),
         -- then 0 to close.
         {kind = 'ki', name = 'Moglophone II', toggle = 'moglophone2', want = 3, menu_id = 2001,
          steps = {{option = 11, auto = true, wait = 1.0},
                   {option = 268, auto = true, wait = 1.5},
                   {option = 267, auto = true},
                   {option = 0}}},
     }},

    {name = 'Incantrix', zones = {'Reisenjima'},
     -- record.log: option 2 (auto), then option 3. Replayed in full, since automated
     -- packets can carry real actions (see Pilgrim Moogle).
     jobs = {{kind = 'ki', name = 'Mystical canteen', toggle = 'canteen', steps = {{option = 2, auto = true}, {option = 3}},
              -- Incantrix holds up to 3; each one taken comes back 21 hours later. Menu parameter 8 reads 7 with all
              -- three ready and 3 at an earlier visit, so it looks like a bit mask of the canteens ready (unconfirmed).
              timer = {key = 'canteen', hours = 21, charges = 3, report_param = 8}}}},

    {name = 'Malobra', zones = {"Ra'Kaznar Inner Court"},
     -- record.log: 1 (auto), 2 (auto), then 2; the key item arrived right after the last one
     jobs = {{kind = 'ki', name = 'Macabre simulacrum', toggle = 'sinister',
              steps = {{option = 1, auto = true, wait = 1.0}, {option = 2, auto = true, wait = 1.0}, {option = 2}}}}},

    {name = 'Dimmian', zones = {'Eastern Adoulin'}, jobs = dimmian},

    -- Phantom gem key items for the high-tier battlefields (merit points). The three NPCs sell the
    -- same stock; which gems to buy comes from the player's list (//ms gem add), and the menu slot
    -- for each gem comes from gem_data.lua. Recorded at Mimble-Pimble only, so the other two are
    -- assumed to use the same menu choices.
    {name = 'Trisvain',       zones = {"Northern San d'Oria"}, jobs = {{kind = 'gems', toggle = 'gems'}},
     assumed = 'assumed to use the same menu choices as Mimble-Pimble'},
    {name = 'Raving Opossum', zones = {'Port Bastok'},         jobs = {{kind = 'gems', toggle = 'gems'}},
     assumed = 'assumed to use the same menu choices as Mimble-Pimble'},
    {name = 'Mimble-Pimble',  zones = {'Port Windurst'},       jobs = {{kind = 'gems', toggle = 'gems'}}},

    -- Trades a Yggrete rock for the matching yantric planchette. Which colors to keep stocked comes
    -- from the player's list (//ms delve add <color>); see delve_data.lua for the recorded trades.
    {name = 'Anomaly Expert', zones = {'Eastern Adoulin'}, jobs = {{kind = 'delve', toggle = 'delve'}}},

    -- The "???" NPCs in the Limbus zones are clicked when you walk past (settings.click, //ms click).
    -- Each gives its Code item once a real-life week (only one can be held), so the click is skipped while
    -- the item is held or for a week after receiving it. Only the click itself was recorded (Apollyon index
    -- 649, Temenos index 501); a menu in reply is just closed and anything else is left to the game.
    {name = '???', names = {'???'}, zones = {'Apollyon'}, click = true, toggle = 'limbus', range = 6, item = 'Apollyon Code', jobs = {}},
    {name = '???', names = {'???'}, zones = {'Temenos'},  click = true, toggle = 'limbus', range = 6, item = 'Temenos Code', jobs = {}},

    -- Shami (Port Jeuno, H-8) stores seals and crests and sells orbs for them. Deposits are one trade
    -- answered by menu 321, closed with option 0; orbs come from the player's list (//ms orb add).
    -- See orb_data.lua for the recording.
    {name = 'Shami', zones = {'Port Jeuno'},
     jobs = {{kind = 'seal_deposit', toggle = 'deposit', steps = {{option = 0}}}, {kind = 'orbs', toggle = 'orbs'}}},
}
