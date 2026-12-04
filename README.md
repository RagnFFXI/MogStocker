# Mog Stocker — auto-restocker for FFXI (Windower)

By RagnAsura.

Walk up to an NPC and the addon quietly does the shopping for you: Curio Moogle supplies, Odyssey and Omen key items, Wildskeeper entry items, phantom gems, Delve planchettes, and Unity NM objectives.

```
 you walk near an NPC ──► addon notices ──► "pokes" the NPC ──► answers the menu for you ──► done
        (5.5 yalms)        (every second)     (no window opens)    (recorded button presses)
```

---

## 1. At a glance

| Feature | NPC | What it keeps topped up | Status |
|---|---|---|---|
| Curio shop | Curio Vendor Moogle | Items on **your stock list** | ✅ Windurst + Bastok · ⚠️ San d'Oria assumed |
| Moglophone | Pilgrim Moogle (`???`), Rabao | 1 Moglophone (21-hour timer) | ✅ tested |
| Moglophone II | Pilgrim Moogle (`???`), Rabao | Up to 3 Moglophone II | ✅ tested |
| Mystical canteen | Incantrix, Reisenjima | The Omen item (21-hour timer, 3 stored) | ✅ tested |
| Wildskeeper Reives | Dimmian, Eastern Adoulin | All 6 entry key items | ✅ tested |
| Phantom gems | Trisvain · Raving Opossum · Mimble-Pimble | Gems **you pick** (merit points) | ✅ Mimble-Pimble · ⚠️ other two assumed |
| Delve planchettes | Anomaly Expert, Eastern Adoulin | Colors **you pick** (trades a Yggrete rock) | ✅ tested |
| Sinister Reign | Malobra, Ra'Kaznar Inner Court | Macabre simulacrum | 🧪 recorded, not tested yet |
| Seals and orbs | Shami, Port Jeuno | Deposits your seals and crests; buys the orbs **you pick** | 🧪 recorded, not tested yet |
| Limbus `???` | Apollyon and Temenos | Clicks the `???` once a week for the Apollyon / Temenos Code | 🧪 built, untested |
| Unity NM objectives | Records of Eminence (no NPC) | Objectives for the Unity NMs in your zone (all 56 ids built in) | 🧪 built, untested |

✅ working · ⚠️ assumed to match a tested one · 🧪 built but untested · ⛔ needs a recording

---

## 2. Setup checklist

- [ ] Put all files in `Windower4/addons/mogstocker/` (see section 9).
- [ ] Upgrading from the old `restock` folder? Copy `stock.lua`, `gems.lua`, `delves.lua`, `unm_ids.lua` and
      `data/settings.xml` from `addons/restock/` into `addons/mogstocker/`, then delete the old folder and run
      `//lua unload restock` so only one copy is loaded.
- [ ] In game: `//lua load mogstocker` (add `lua load mogstocker` to `init.txt` to load it automatically).
- [ ] `//ms check` → should say *All names resolve.*
- [ ] `//ms gem verify` → should say *Slots match the recordings.*
- [ ] `//ms delve verify` → should say *Matches the recorded trades.*
- [ ] `//ms ui` opens the window: switch on what you want fetched (see 6.9). Or use the commands: `//ms add ...`, `//ms gem add ...`, `//ms delve add ...`

Chat messages from the addon start with `[Mog Stocker]`. Short command: `//ms` (also `//mogstocker`; the old `//rs` and `//restock` still work).

---

## 3. Cheat sheet

```
 THE WINDOW          //ms ui        (click to switch things on and off)
 ON / OFF            //ms on        //ms off
 WHY NOTHING?        //ms why       (explains what it sees near each NPC)
 TRY AGAIN NOW       //ms now       (clears wait timers and any pause)
 CONTINUE            //ms resume    (after a pause, e.g. a full bag)

 CURIO STOCK         //ms add Grape Daifuku 2     (keep 2 stacks)
                     //ms remove Grape Daifuku
                     //ms list
 PHANTOM GEMS        //ms gem add avatar      //ms gem list
 DELVE               //ms delve add celadon   //ms delve list
 UNITY NMs           //ms unm status     //ms unm mode zone
 TIMERS              //ms timer                    (Moglophone / canteen cooldowns)
 SHAMI ORBS         //ms orb add atropos    //ms orb seals
 RECORD AN NPC       //ms record  ...do it by hand...  //ms record off
```

---

## 4. How a visit works

```
 idle? ──► NPC in range? ──► something needed? ──► wait timer over? ──► GO
  │            │                   │                     │
  │            │                   │                     └─ same job is retried at most every 15 min
  │            │                   └─ you already hold it / you have enough → nothing happens
  │            └─ 5.5 yalms (Unity junctions: 30)
  └─ not fighting, not in a cutscene, not in the Mog House, not recording, not paused
```

When it acts you get a message such as *"Requesting Moglophone from ???. Hold still for a moment."* Trades and requests stop auto-run, but they can't freeze your keyboard, so please stand still for a second or two.

Jobs with nothing recorded wait an hour before trying again, so they never spam.

---

## 5. NPC reference

| NPC | Zone | Notes |
|---|---|---|
| Curio Vendor Moogle | Port Windurst · Port Bastok · Port San d'Oria | 193 known items in 4 menu categories; what you are offered can depend on your progress |
| Pilgrim Moogle | Rabao | Shows as **`???`** until examined; addon matches both names |
| Incantrix | Reisenjima | |
| Malobra | Ra'Kaznar Inner Court | Recorded, not tested yet |
| Shami | Port Jeuno (H-8) | Recorded, not tested yet |
| Dimmian | Eastern Adoulin | One menu pick restocks every missing Wildskeeper item |
| Trisvain | Northern San d'Oria | Phantom gems |
| Raving Opossum | Port Bastok | Phantom gems |
| Mimble-Pimble | Port Windurst | Phantom gems |
| Anomaly Expert | Eastern Adoulin | Delve planchettes |

The 6 Wildskeeper items: Brier-proof net, Compass of transference, Magma mitigation set, Resurrection retardant axe, Insulator tablet, Anti-glaciation gear.

---

## 6. Feature guides

### 6.1 Curio shop (your stock list)

You choose items and how many **stacks** to keep. The addon counts what you hold (inventory only by default), buys the shortfall, and gets it from the right menu category by itself.

```
 //ms add Silent Oil 1        keep 1 stack
 //ms add Grape Daifuku 2     keep 2 stacks
 //ms list                    shows your list
 //ms remove Silent Oil
```

Rules, in order:
1. **Shortfall** = (stacks × stack size) − what you hold.
2. **Gil caps the order** (items are handled alphabetically); anything left out is listed as skipped.
3. **Inventory space check.** If the order needs more free slots than you have, the **whole order is cancelled and the addon pauses**. Make room, then `//ms resume`.
4. Items not sold at the Curio Moogle are skipped with "(not sold here)".
5. **Which submenus are covered.** The Curio Moogle's menu has more submenus than the four the addon knows (menu choices 1 to 4: the everyday supplies such as medicine, ammo and food). The rest, such as keys, are items you buy rarely or once, so they are not in the catalog yet; an item from one of those shows as "not sold here" until that submenu is recorded. All Curio Moogles are expected to stock the same items.

### 6.2 Odyssey key items

Automatic, nothing to configure. At the Pilgrim Moogle it buys **Moglophone** if you hold none, and **Moglophone II** up to 3 copies (3,000 segments each). When a purchase works and you are still short, it immediately buys the next one. Out of segments? The attempt just fails and tries again in 15 minutes.

### 6.3 Phantom gems

```
 //ms gem add stellar       add by any part of the name
 //ms gem list              shows held / missing, in priority order
 //ms gem remove stellar
 //ms gem known             all 24 gems: menu slot and merit cost
 //ms gem verify            safety check on the gem table
```

- Gems are bought in the order of your list, one per visit, at any of the three gem NPCs.
- **The 24 gems** the three NPCs sell come from a table in `gem_data.lua`: each gem's menu slot, key item and merit cost (10, 15 or 20). The menu is **not** in key item id order (Stellar Fulcrum comes before Celestial Nexus), so slots are taken from the table as given. Wyrm God and Orb of Radiance gems are not sold here.
- **Merit check:** when the NPC's menu opens, the addon reads your merit points from it and will not try a gem you cannot afford. It says so (*Not enough merit points for X (have N, need M)*) and moves on.
- **Safety check:** gem buying stays **off** unless the two recorded purchases (Avatar = slot 14, Feared One = slot 18) sit at those slots in the table. `//ms gem verify` also checks the table itself.
- Gems at slots 15, 16 and 17 are skipped for now, because where the menu's page break falls (somewhere from slot 15 to 18) is not confirmed yet. Every other gem works.

### 6.4 Delve planchettes

```
 //ms delve add celadon     colors: Alizarin Zaffre Celadon Russet Phlox Aster
 //ms delve list            held / missing and how many rocks you carry
 //ms delve remove celadon
 //ms delve verify          shows the rock and key item found for every color
```

Within range of the Anomaly Expert it trades **one Yggrete rock** for each listed color whose planchette you lack. You get an echo first. Trading stays off unless the rocks and planchettes it finds match the two recorded trades.

### 6.5 Unity NM objectives (Records of Eminence)

Objectives can be set from anywhere in the game; the zone and the junction only decide **when** the addon acts.

```
 you walk up to an Ethereal Junction  ──►  the Unity NMs of THIS zone are set
 (within 30 yalms, default mode)            (for example Emperor Arthro in Jugner Forest)
                      │
 you zone out         ▼
 ──────────────►  those objectives are cancelled again, so the 30 slots stay free
```

```
 //ms unm learn Emperor Arthro     only if an id is ever wrong: set that objective by hand once
 //ms unm status                   mode, objectives, nearby junctions and NPCs
 //ms unm here                     Unity NMs in your current zone
 //ms unm find arthro              search by NM or zone (shows the objective id)
 //ms unm set Emperor Arthro       set one now        //ms unm unset ...  cancel one
 //ms unm mode junction            junction (default) | zone | off
 //ms unm cleanup on               after you zone, cancel what the addon set (default)
 //ms unm cleanup all              ...or any Unity NM objective outside this zone
 //ms unm cleanup off
 //ms unm check                    confirms every zone name resolves
```

- **All 56 objective ids are built in**, so every Unity NM in the zone you are in is handled. `unm learn` is only for overriding an id.
- **junction mode:** acts when you are within 30 yalms of an *Ethereal Junction*. **zone mode:** acts anywhere in the zone.
- It never goes past **30 objectives**; if full it tells you instead.
- **Cleanup** runs a few seconds after you zone, and once after you log in. By default it only cancels objectives the addon itself set (remembered in `unm_active.lua`, so a reload or relog does not lose track). `cleanup all` also cancels any other Unity NM objective that does not belong to your current zone, including ones you set by hand.
- `//ms unm here` also shows each NM's **Unity Warp** square, the staging area a 100-accolade warp drops you in. The fight itself still starts at a junction.
- Accolades are only spent when you actually spawn the NM at a junction.

### 6.6 Cooldown timers (Moglophone and Mystical canteen)

Both come back **21 hours** after you collect them, and you can hold only one of each.

```
 Pilgrim Moogle   holds 1 Moglophone      ──  1 timer
 Incantrix        holds up to 3 canteens  ──  each one has its own 21-hour timer,
                                              starting when you take it
```

- **It waits:** while the timer runs the addon does not ask the NPC, so it never makes a pointless trip.
- **It learns by watching:** whenever your held count goes up (the addon did it, or you did it by hand), it records the time per character in `timers.lua`.
- **It reminds you:** when a timer finishes you get *"Moglophone is ready to collect from Pilgrim Moogle (Rabao)"*, either at that moment if you are online, or shortly after you log in. You are only reminded if you currently hold none, and only for items it has seen you collect at least once.
- **Check or fix it:**

```
 //ms timer                       how many are ready, and when the next one returns
 //ms timer set canteen 3.5 10    two canteens in use: ready in 3.5 h and 10 h
 //ms timer set moglophone 6      ready in 6 hours
 //ms timer clear canteen         mark as ready
```

- **Incantrix's menu may report the count.** Her menu data held 7 with all three canteens ready and 3 at an earlier visit, which looks like a bit mask of the canteens ready. `//ms timer` shows the last reading as *unconfirmed*; it is not used to decide anything yet.
- **Collections are only noticed from a settled key item list.** For 20 seconds after the addon loads, you log in or you zone, no collection is inferred, because the list can still be filling in then. After a request it waits up to 8 seconds for the key item to appear before deciding it did not arrive.
- **Otherwise an estimate:** it does not read the time or the count from the NPC. If a request comes back empty it assumes you are still on cooldown, waits an hour and tells you. `//ms timer set` corrects it if you know the real time left.
- **For me to improve this:** each visit to these two NPCs appends the NPC's menu data and your held count to `visits.log`. Sharing that file (at a few different states: nothing taken, one taken, three taken) would show whether the NPC reports its stored count or time left directly.

### 6.7 Shami: seals and orbs

Shami stores your Beastmen's Seals, Kindred's Seals and the three kinds of crest, and sells battlefield orbs for them.

```
 you walk up to Shami ──► seals / crests in your bag?  ──► deposits them (up to 8 stacks per trade)
                     └──► a listed orb missing and affordable? ──► buys it
```

```
 //ms orb add atropos     keep an Atropos Orb (any part of the name)
 //ms orb list            your list: held / missing, plus the stored balances
 //ms orb remove atropos
 //ms orb known           all 15 orbs with their menu choice and cost
 //ms orb seals           the stored balances last read from Shami
 //ms orb verify          checks the seal and orb names resolve
```

- **Deposits are automatic** and cover every seal and crest in your inventory. If you carry more than 8 stacks, it goes again until they are all in.
- **Stored balances are read from Shami's menu** each visit, so the addon knows what you can afford. It will not try an orb you cannot pay for, and says so.
- **Orbs are one at a time** (Rare/Ex): an orb you already hold is skipped.
- **Costs:** Cloudy 20, Sky 30, Star 40, Comet 50, Moon 60 Beastmen's Seals · Atropos, Clotho, Lachesis 30 and Themis 99 Kindred's Seals · Phobos 30 and Deimos 50 Kindred's Crests · Zelos 30 and Bia 50 High Kindred's Crests · Microcosmic 10 and Macrocosmic 20 Sacred Kindred's Crests.
- **What was actually recorded:** four purchases (Cloudy, Atropos, Phobos and Macrocosmic), each of which lowered exactly the expected balance. The other orbs follow the same menu order but are not confirmed yet.

### 6.8 Limbus `???` NPCs (Apollyon and Temenos)

Each `???` gives you a **code item once a real-life week** (Apollyon Code or Temenos Code), and you can hold only one at a time.

```
 you walk within 6 yalms of a "???" ──► already holding the code?        ──► skip
                                     └─► received one in the last 7 days? ──► skip
                                     └─► otherwise: click it once
                                              │
                                              ├─ code arrives ──► remembered for a week
                                              └─ nothing comes ──► probably clicked already this week; retry in 1 hour
```

- It checks for the item before clicking, and records per character and per zone when the code was last received (`limbus.lua`).
- It clicks as you pass and does not stop you. If a menu opens in reply, it is closed with option 0; anything else the NPC does is left to the game.
- `//ms click` shows, for each zone, when the code was last received and when the next click is due. `//ms click on|off` turns it on or off.
- If the item name does not resolve in the game's data, it says so and limits itself by time only (one click a week).
- **Only the click itself was recorded**, not the NPC's reply. If something unexpected happens, `//ms record` a click by hand (record mode now keeps NPC event packets).

### 6.9 The window (`//ms ui`)

A clickable window with two tabs. Everything in it edits the same lists and switches the commands do, so you can mix both.

```
 ┌──────────────────────────────────────────────────────────────────┐
 │ MOG STOCKER   [*Automation*] [ Curio shop ]   [Close]            │
 │ Click a row to switch it on or off.                              │
 │ KEY ITEMS: fetched automatically when you are near the NPC       │
 │ [x] Moglophone: Pilgrim Moogle, Rabao (every 21 h)               │
 │ [x] Mystical canteen: Incantrix, Reisenjima (3 stored)           │
 │ [x] Wildskeeper Reives: all six items, Dimmian                   │
 │ CHOOSE WHAT YOU WANT (click [+ choose] to open a list)           │
 │ [x] Delve planchettes (Anomaly Expert)  (6 chosen)  [+] choose   │
 │ [x] Phantom gems (merit points)         (0 chosen)  [+] choose   │
 │ ...                                                              │
 └──────────────────────────────────────────────────────────────────┘
```

**Automation tab**
- One row per automatic job: click it to switch it on or off. **Everything starts on except the Curio shop.**
- **Delve, phantom gems and Shami orbs** have a master switch and a list you open with `[+] choose`. Delve starts with all six colors chosen; the gem and orb lists start empty, because they spend merit points and seals.
- **Unity NM objectives:** choose `junction`, `zone` or `off`, and whether to cancel them after you zone.

**Curio shop tab**
- The master switch at the top is **off by default**: turn it on when you want shopping.
- Pick one of the four menu categories, then page through its items. Click an item to start keeping it stocked, and use `[-]` and `[+]` to set how many **stacks** to hold (each stack is the item's full stack size). Taking an item down to 0 removes it.
- Each row shows the item's price. The same list is what `//ms add` and `//ms list` use.

**Moving, scrolling and resizing**

```
 drag here to MOVE the window ─►  MOG STOCKER  [Automation] [Curio shop]  [Close]
                                  Rows 1-18 of 41. Wheel or bar scrolls.
                                  [x] Moglophone ...                                ^   click: up
                                  [x] Mystical canteen ...                          #   drag the # to scroll
                                  ...                                               :   click the track to page
                                  Drag the corner to resize:               [<=>] ◄──  v   click: down
                                                                          drag this to RESIZE
```

- **Move:** drag the title bar (the top row, away from the buttons). The position is saved.
- **Scroll:** the mouse wheel, or the bar down the right edge: arrows step, the track pages, and the `#` thumb can be dragged.
- **Resize:** drag the `[<=>]` grip in the bottom-right corner. It changes how many rows and characters the window shows (6 to 40 rows, 44 to 130 characters) and is saved too.
- `//ms ui` opens or closes it, and `//ms ui pos 300 200` sets the position by number.
- Clicks on the window do not reach the game.
- The window is optional: if it fails to load, the automation still runs, and `//ms ui` says why.

**Every window row has a command**

The window and the commands change the same switches and lists, and the window redraws after any command, so you can use either.

| In the window | Same thing from chat |
|---|---|
| Top row: automation on / off | `//ms on`, `//ms off` |
| `[Resume]` (shown when paused) | `//ms resume` |
| A key item row (Moglophone, canteen, Sinister Reign, Wildskeeper, Shami deposit, Limbus, Curio shop) | `//ms toggle <name> on\|off`, with `//ms toggle` listing the names |
| Delve colors | `//ms delve add <color>`, `//ms delve remove <color>` |
| Phantom gems | `//ms gem add <name>`, `//ms gem remove <name>` |
| Shami orbs | `//ms orb add <name>`, `//ms orb remove <name>` |
| Unity NM `junction` / `zone` / `off`, and the cleanup tick | `//ms unm mode <mode>`, `//ms unm cleanup on\|all\|off` |
| Curio shop: item rows with `[-]` `[+]` | `//ms add <item> <stacks>`, `//ms remove <item>` |
| The Curio shop's own switch (off by default) | `//ms toggle curio on` |

**Two looks, one window**

```
 plain window (default)                        game-style window (needs one build step)
 ┌─ drawn with Windower's text objects          ┌─ drawn by the nui library with the game's own
 │  monospace rows, text scroll bar             │  window frame, in the style you chose in the
 │  works with nothing extra                    │  game, and the game's own font, with a smooth
 └─ stutters a little less after the fixes      └─ scroll bar; drag and resize cost almost nothing
```

- Both show the same rows and do the same things; only the drawing differs.
- `//ms ui` uses the game-style window if `libs\_mogstocker.dll` is built and loads, and the plain one otherwise.
- **To build the DLL** see `plugin/README.md`: install MSYS2's 32-bit MinGW, run `plugin\build.bat`, reload the addon.
- `//ms ui status` says which window is in use and why; `//ms ui backend texts` forces the plain one.
- The game-style window is sized in pixels (`ui_w`, `ui_h`); the plain one in rows and characters.

---

## 7. Every command

| Command | What it does |
|---|---|
| `//ms on` / `off` | Turn automation on or off (saved) |
| `//ms resume` | Un-pause after a "make room" pause |
| `//ms now` | Clear retry timers and any pause |
| `//ms status` | Zone, status, enabled / paused / recording |
| `//ms why` | For each NPC in this zone: found? distance? job needed? wait left? |
| `//ms check` | Confirms key item, item and gem names resolve |
| `//ms ki <text>` | Lists held key items matching the text, with ids |
| `//ms record` / `record off` | Start / stop logging packets (pauses automation) |
| `//ms stock add <item> <stacks>` | Curio stock list (also `//ms add`) |
| `//ms stock remove <item>` | (also `//ms remove`) |
| `//ms stock list` | (also `//ms list`) |
| `//ms gem add / remove <text>` | Phantom gem list |
| `//ms gem list / known / verify` | Show list · all gems and slots · safety check |
| `//ms delve add / remove <color>` | Delve color list |
| `//ms delve list / verify` | Show list · safety check |
| `//ms unm here / find / status / check` | Unity NM info |
| `//ms unm set / unset <name>` | Set or cancel one objective now |
| `//ms unm learn <name>` | Override an NM's objective id by setting it by hand once |
| `//ms unm mode off\|junction\|zone` | When objectives are set |
| `//ms unm cleanup on\|all\|off` | After you zone: cancel what it set · any Unity NM objective outside the zone · nothing |
| `//ms orb add / remove <name>` | Shami orb list |
| `//ms orb list / known / seals / verify` | Show list and balances · all orbs · stored balances · name check |
| `//ms click on\|off` | Turn the Limbus `???` clicking on or off (the window's Limbus row; no argument: show what it clicks) |
| `//ms toggle` / `toggle <name> on\|off` | List every on/off switch the window has, or set one by name |
| `//ms ui` | Open or close the clickable window (`ui on`, `ui off`, `ui pos <x> <y>`) |
| `//ms ui status` / `ui backend auto\|texts` | Which window is in use and why · choose the game-style or the plain window |
| `//ms timer` | Moglophone and canteen timers: how many are ready, when the next returns |
| `//ms timer set <moglophone\|canteen> <hours> …` | Correct a timer (one number per charge in use) |
| `//ms timer clear <moglophone\|canteen>` | Mark it as ready |

---

## 8. Settings

Saved in `addons/mogstocker/data/settings.xml` (change a few with the commands above; edit the rest by hand while the game is closed).

| Setting | Default | Meaning |
|---|---|---|
| `enabled` | true | Master switch (`//ms on/off`) |
| `range` | 5.5 | Yalms from an NPC before it acts |
| `retry` | 900 | Seconds before the same job is retried |
| `step_delay` | 0.7 | Seconds between menu button presses |
| `bags` | inventory | Bags counted toward your stock (0 inventory, 5 satchel, 6 sack, 7 case) |
| `unm_mode` | junction | `off` · `junction` · `zone` |
| `unm_range` | 30 | Yalms from an Ethereal Junction |
| `unm_cleanup` | true | Cancel objectives the addon set when you leave |
| `unm_cleanup_all` | false | Also cancel Unity NM objectives you set by hand for other zones |
| `ui_x`, `ui_y` | 200, 150 | Where the window sits on screen (drag it, or `//ms ui pos`) |
| `ui_rows`, `ui_cols` | 18, 66 | The plain window's size: rows of text and characters per row (drag the corner grip) |
| `ui_w`, `ui_h` | 520, 460 | The game-style window's size in pixels (drag the corner) |
| `ui_backend` | auto | `auto` uses the game-style window when its DLL is built; `texts` always uses the plain one |

---

## 9. Files

```
 addons/mogstocker/
 ├─ mogstocker.lua       the addon
 ├─ npc_data.lua         which NPCs, zones, and menu steps
 ├─ mogstocker_rows.lua  what the window shows (shared by both looks)
 ├─ mogstocker_ui.lua    the plain window (Windower text objects)
 ├─ mogstocker_nui.lua   the game-style window (nui)
 ├─ plugin/              the native part: nui's source, the glue and the build scripts
 ├─ libs/_mogstocker.dll the built DLL (you build this; see plugin/README.md)
 ├─ curio_catalog.lua    193 Curio items: category, slot, price
 ├─ gem_data.lua         phantom gem menu layout
 ├─ delve_data.lua       Delve rock/planchette recordings
 ├─ orb_data.lua         Shami's orbs, costs and menu layout
 ├─ unm_data.lua         the 56 Unity NMs, with their objective ids
 │
 ├─ stock.lua            YOUR Curio list        (created by //ms add)
 ├─ gems.lua             YOUR gem list          (created by //ms gem add)
 ├─ delves.lua           YOUR Delve colors      (created by //ms delve add)
 ├─ unm_ids.lua          YOUR objective-id overrides (optional; created by //ms unm learn)
 ├─ timers.lua           YOUR cooldown history  (created automatically)
 ├─ unm_active.lua       objectives the addon set, per character (created automatically)
 ├─ orbs.lua             YOUR Shami orb list    (created by //ms orb add)
 ├─ limbus.lua           weekly Limbus code clicks, per character (created automatically)
 ├─ toggles.lua          YOUR on/off switches   (created by the window)
 ├─ record.log           packet log             (created by //ms record)
 ├─ visits.log           NPC menu data for timed key items (created automatically)
 └─ data/settings.xml    settings
```

The "YOUR" files are plain text. Back them up to keep your setup across a reinstall.

---

## 10. Recording a new NPC

This is how every NPC was added. Takes about a minute.

```
 1. //ms record                 automation pauses
 2. do the thing by hand        talk to the NPC, buy / exchange what you want, once
 3. //ms record off
 4. share addons/mogstocker/record.log
```

The log holds the exact menu choices and packets, which get turned into replay steps. If you also want the change in the key item list or shop contents, do the whole transaction while recording.

---

## 11. Messages you may see

| Message | Meaning | What to do |
|---|---|---|
| *X has nothing recorded yet for: …* | Steps for that NPC are missing | Record it (section 10) |
| *X is untested here: …* | Assumed to match a tested NPC | Just use it; record if it misbehaves |
| *No recorded menu steps for …* | Same, shown when it tried | Record it |
| *Order cancelled: needs N free slot(s), only M free* | Bag too full for the Curio order | Make room, `//ms resume` |
| *Gem slot numbers do not match the recordings* | Safety check failed | `//ms gem verify`, report the output |
| *Delve rocks and planchettes do not match…* | Safety check failed | `//ms delve verify`, report the output |
| *… is slot N, whose menu page is not confirmed yet* | Gem near a page boundary | Skipped on purpose |
| *All 30 Records of Eminence slots are in use* | No room to set an objective | Cancel some objectives |
| *Timed out waiting for …* | NPC never answered | `//ms why`, try again |
| *Not enough stored X for Y (have N, need M)* | Shami holds too few seals for that orb | Deposit more, or wait |
| *Deposit done.* / *The deposit does not seem to have gone through.* | Result of a Shami deposit | If it failed, `//ms record` a deposit |
| *Got menu N from X but expected M* | The NPC opened an unexpected menu twice in a row | `//ms record` it and share the log |
| *Noted: X collected. That charge is back in 21 hours.* | A timed key item was collected | Nothing, it is tracked |
| *X is ready to collect from …* | A timer finished and you hold none | Go and collect it |
| *X was not received, so it is probably still on cooldown* | The NPC gave nothing | Waits an hour; `//ms timer set` if you know the time |
| *Unity NMs in <zone>: …* | You entered a zone with Unity NMs | Info only |

---

## 12. Troubleshooting

| Symptom | Try | Usual cause |
|---|---|---|
| Nothing happens | `//ms why` | Recording left on, paused, wrong NPC name, or too far away |
| "NOT FOUND" for an NPC | Read the nearby names it lists | The NPC has a different name (like `???`) |
| Worked once, won't repeat | `//ms now` | The 15-minute wait timer |
| Gem not bought | `//ms gem verify`, `//ms gem list` | Safety check, a page-boundary slot (15-17), or not enough merits (it says so) |
| Nothing with Delve | `//ms delve verify`, `//ms delve list` | No rock in inventory, or you already hold that planchette |
| Objectives not set | `//ms unm status` | Not near a junction (in junction mode), mode is off, or 30 slots full |
| Says ready but nothing is received | `//ms timer` | The estimate is off; `//ms timer set <name> <hours>` |
| Log lines appear twice | `//lua list` | Addon loaded twice; `//lua unload mogstocker` then load once |
| Curio item skipped | read the "Skipped:" line | Not sold there, no price, or not enough gil |

---

## 13. Not done yet

- **Malobra** (Sinister Reign) is recorded but untested.
- **Shami** is recorded but untested; only four of the 15 orb choices were recorded. **Geas Fete** is not started.
- **Limbus `???` NPCs:** the NPC's reply to a click is not recorded; the addon only checks that the code item arrived.
- **Segments and bayld** are not read yet; a shortage means a harmless failed attempt. (Merit points for gems and the stored seals at Shami are read.)
- **Gem page size** is unconfirmed; gems at slots 15–17 are skipped.
- **Timer estimates:** the NPC's real remaining time and stored count are not read yet (see 6.6).
- Curio submenus beyond the first four (keys and similar) are not in the catalog.
- The window is a first version: it is untested in game, and some rows (such as sorting or searching the Curio items) are still plain.
- **The game-style window** is written but untested, and the DLL has not been built or run by anyone yet.
