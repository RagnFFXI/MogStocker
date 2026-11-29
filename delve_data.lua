-- Delve planchette data for the Anomaly Expert (Eastern Adoulin).
--
-- From record.log: trading a Yggrete rock is one 0x036 packet (Item Index 1 = the rock's
-- inventory slot, Item Count 1 = 1). The planchette key item is granted by the trade itself;
-- the NPC then opens a menu (6003) whose parameter 2 is the planchette's key item id, and the
-- client answers with that same number as its dialog option. So the addon reads the option from
-- the menu packet instead of hardcoding it (step option = 'param2').
--
-- Anchors: the two recorded trades, as [rock item id] = planchette key item id. Delve trading
-- stays off unless the rocks and planchettes the addon resolves from the game's resources
-- reproduce both (//ms delve verify).
--   rock 8755 -> key item 2529 (menu parameters 0x2233, 0x09E1)
--   rock 8756 -> key item 2530 (menu parameters 0x2234, 0x09E2)
return {
    colors  = {'Alizarin', 'Zaffre', 'Celadon', 'Russet', 'Phlox', 'Aster'},
    anchors = {[8755] = 2529, [8756] = 2530},
}
