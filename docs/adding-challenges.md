# Adding a challenge to Crab Trials

Crab Trials is a UE4SS Lua mod for Crab Champions. It offers toggleable challenges and records
which ones you've won, and on which difficulty. This guide is for anyone, person or AI, adding a
new challenge.

**In most cases a challenge is one small Lua file.** The mod already enforces everything through
shared building blocks: item locks, world locks, damage blocks, key changes, start requirements,
gifts and counters. Your challenge only says which of them it wants.

Before you start, read the design rules in section 1. They are not optional.

---

## 1. Design rules

- **There is no "challenge failed" state.** Dying is the only way to lose. A rule is never
  checked and then failed; it is enforced so that breaking it is impossible:
  - **Locked:** the thing can't be used at all. For an item, that means you can't take it and
    can't salvage it.
  - **Salvage-only:** you can't take the item, but X still sells it.
  - **"X first" (priority):** while an X is on offer, the alternatives are locked.
  - **Limits** (like Teflon's damage limit) are enforced by killing the player.
- **Loadout restrictions are start requirements.** If your weapon, melee or ability isn't
  allowed, the New Run portal won't open and the prompt says why. The mod never swaps your
  loadout for you. The exception is Lady Luck, which is meant to randomise it. Declare them with
  the `loadout` field (section 3), which also gives you the pickup lock and the Lady Luck rule.
- **The goal is the normal win** on each difficulty. That's island 28, or 56 on Diamond and
  Prismatic (`config.VictoryIsland`). A full-flex Prismatic win (all 8 flex modifiers) also
  earns the Full Flex medal.
- **Restrictions explain themselves.** The chat message and the item's prompt say which
  challenge blocks what. You get this for free (section 5) as long as you give labels and
  reasons.

---

## 2. Quick start

1. Create `CrabTrials/Scripts/challenges/my_challenge.lua`:

```lua
-- My Challenge: what it does, in one line (for the next person reading this file).
local worldrules = require("core.worldrules")   -- only if you use world locks

return {
    id = "my_challenge",        -- records are saved under this: never change it later
    name = "My Challenge",      -- shown in the menu, chat messages and prompts
    description = "No weapon mods (salvage only).",   -- the restrictions, as short as possible
    scope = "whole_run",        -- or "active_islands" (only while fighting an island)
    stars = 2,                  -- difficulty 1-5, shown as diamonds; the menu can sort by it

    activate = function(ctx)    -- switch the effect on
        ctx.services.items:add(ctx.challenge.id, ctx.challenge.name, function(item)
            if item.category == "WeaponMod" then return "salvage", "no weapon mods" end
        end)
    end,
    deactivate = function(ctx)  -- switch it off again (required whenever activate exists)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
```

2. That's all the wiring there is: every file in `challenges/` is picked up automatically
   (`game/challengefiles.lua`), and the menu sorts it in by its stars (or A-Z). Two optional extras:
   - add its name to `challenges/index.lua`, the fallback list the mod loads if it can't scan the
     folder (it logs when that happens);
   - once it ships, add the id to `KNOWN_IDS` in `tests/test_challenges.lua`, which makes sure an
     id players have records for never disappears.

3. Run the unit tests. Then deploy, start the game, press F5 and try it (section 8).

A file with an unknown field, a bad `scope` or `stars`, or an `activate` without a `deactivate`
is skipped. The reason goes to `ue4ss/UE4SS.log`; search for `CrabTrials`.

---

## 3. The challenge file, field by field

| Field | Required | Meaning |
|---|---|---|
| `id` | yes | Stable unique id; records are keyed by it. |
| `name` | yes | Display name. It's also the label in messages: "Ninja: …". |
| `description` | yes | The restrictions only, short. |
| `scope` | yes | `"whole_run"`, or `"active_islands"` (on only while an island is being fought). |
| `stars` | no | Difficulty, 1-5. |
| `goal` | no | `{ island = 10 }` = complete by reaching island 10; leave out for "win the run". |
| `activate(ctx)` / `deactivate(ctx)` | no | Switch the effect on / off. Always a pair. |
| `describe()` | no | Returns the description each time it's shown, for text that follows a setting (Grounded names the current unstuck key). `description` is still required. |
| `onIsland(ctx)` | no | Called while active whenever the island number changes (not for the run's first island). |
| `onSwitch(ctx, on)` | no | The lobby switch was flipped. Return `false` to refuse switching on. Used to hand out items in the lobby. |
| `loadout` | no | Required starting weapon / ability / melee (core/startloadout.lua). Gives the start requirement, the pickup lock and the Lady Luck conflict in one go. See section 6. |
| `canStart(ctx)` | no | Any other start requirement: return `true`, or `false, "Name: turn on Locked Slots to start the run"`. For weapon / ability / melee use `loadout`. |
| `lobby` | no | `true`: also in effect in the lobby while switched on, so you can practise on the target dummies. |
| `incompatible` | no | Ids of challenges this one can't be combined with, e.g. `{ "other_id" }`. Listing it on one side is enough; it works both ways. Use it when one challenge would undo another. |
| `rerollsLoadout` | no | `true`: this challenge changes the loadout after the New Run portal checked it (Lady Luck), so it can't be combined with any challenge that has `loadout`. That conflict is automatic. |

**When things are called**
- **In the lobby:** `onSwitch` runs when the switch is flipped. With `lobby = true`, `activate`
  also runs when it's switched on (`ctx.run.lobby == true`) and `deactivate` when it's switched
  off, or when the run starts.
- **Each time a lobby map loads** (back from a run, or "Quit to lobby" while already in the lobby):
  the game has reset your items, so every switched-on challenge starts over. Its lobby `deactivate`
  runs, then `onSwitch(ctx, true)` again, then its lobby `activate`. `onSwitch` must therefore cope
  with being switched on again while already on (`core/gift.lua` does: it gives back only what's
  missing). If it returns `false` or errors, the challenge is switched off and chat says so.
- **During a run:**
  - `whole_run` challenges activate once, at the start.
  - `active_islands` challenges activate each time a fight starts and deactivate when it ends.
  - Everything deactivates when the run ends: death, win, or back to the lobby.
- **Continued runs:** a continued run restores its challenges, and `ctx.run.isNew` is `false`.
  Give items or roll loadouts only when `ctx.run.isNew` is true.
  `ctx.run.keep` is a table of your own that's saved with the run and handed back when it's
  continued. It starts empty; change it in place (only strings, numbers, booleans and tables). It's
  written at the start and end of every island. Continue Run can go back up to three islands, so
  what you keep may be ahead of the run. See Teflon (`core/damagelimit.lua`).

**What `ctx` contains** depends on the callback. Every `ctx` has `ctx.challenge` (your table),
`ctx.log(text)` (writes to UE4SS.log), `ctx.notify(text)` (in-game chat) and `ctx.services`
(section 4). On top of that:

| Callback | Also has |
|---|---|
| `onSwitch`, `canStart` | nothing else: no `state`, no `run` |
| `activate` / `deactivate` in the lobby (`lobby = true`) | `state = {}` and `run = { isNew = false, restored = false, lobby = true }` (no `difficulty`) |
| `activate` / `deactivate` / `onIsland` in a run | the polled `state` (`state.island`, `state.matchState`, `state.islandType`) and `run = { isNew, restored, difficulty, keep }` |

**Always use `ctx.challenge.id` as the owner.** Every service remembers what each owner asked
for, so `deactivate` can remove exactly that with `remove(id)` or `release(id)`:
- `items:add`, `items:addPriority` and `watch:add` **replace** that owner's earlier entry of the
  same kind. Rules and priorities are separate lists, so one owner can have one of each.
- `world:add` **appends**, so one owner can add several world rules (Greedy does).
- A test checks that every challenge leaves every service empty after `deactivate`
  (`tests/test_challenge_contract.lua`), so a leak is caught as soon as you run the tests.

**Settings belong in `config.lua`.** Lists of names and numbers you might want to tune, such as
Realist's weapon list or Teflon's limit, go there rather than in the challenge file.

---

## 4. Building blocks: `ctx.services`

### 4.1 Items: `services.items` (core/itemrules.lua)

Decides whether you may take or salvage an item.

```lua
items:add(owner, label, function(item) return verdict, reason end)
items:addPriority(owner, label, prefer, opts)
items:remove(owner)
```

**Rules**
- Keys are always allowed and key chests are never locked, whatever your rules return
  (`core/keys.lua`), so you don't need an exception for them.
- The verdict is `"salvage"` (salvage-only), `"locked"`, or `nil` (allowed). The strictest rule
  across all challenges wins.
- `reason` is optional and short, e.g. `"no weapon mods"`. Messages and prompts become
  "Ninja: no weapon mods (salvage OK)" and "CAN'T PICK UP (NINJA)".
- **Weapons, abilities and melees can't be salvaged in the game**, so `"salvage"` on one of them
  automatically becomes `"locked"`.

**Priorities ("X first")**
- `label` should say why, e.g. `name .. ": healing items first"`.
- `prefer(item)` returns true for the X items.
- `opts.appliesTo(item)` limits which items the priority may lock.
- `opts.ground = true` also groups loose items with everything else lying on the island, not
  just items from the same chest.
- Items any priority prefers are never locked by a priority, so two priorities can't deadlock a
  chest.

**What `item` contains**

| Field | Values |
|---|---|
| `name` | e.g. `"Big Shot"` |
| `category` | `Weapon`, `Ability`, `Melee`, `WeaponMod`, `AbilityMod`, `MeleeMod`, `Perk`, `Relic`, `Consumable` |
| `rarity` | `Common`, `Epic`, `Legendary`, `Greed` |
| `lootPool` | `ECrabLootPool`: `Health`, `Speed`, `Economy`, `Elemental`, `Greed`, … This is the label (word and icon) shown on the item, so use it for "Speed items", "Health items" and so on. |
| `tag` | `ECrabPickupTag`: `Healing`, `Speed`, `Fire`, `Ice`, … A hidden game value: most items have none (Fast Shot has the Speed label but no tag), so don't use it for item classes. |
| `description` | the game's own text (Fragile looks for "max health" in it) |
| `enhanceable` | weapon mods only: `NotEnhanceable`, `Enhanceable`, … |
| `island` | the current island type, e.g. `"Shop"` |

**What you get for free:** E is refused with a chat message, X is refused on locked items, the
prompt reads "CAN'T PICK UP (NAME)", and auto-loot respects the rule.

### 4.2 World: `services.world` (core/worldrules.lua)

Locks things that aren't items: portals, totems, chests and shop items. A rule is a function:

```lua
world:add(owner, function(target, world) return "Name: why" end, opts)
world:remove(owner)
```

The rule returns a lock message, or `nil` when the target is allowed.

**Start the message with the challenge name and a colon** ("Spiritualist: use up the totems
first"). The part before the colon goes into the prompt: "CAN'T ENTER (SPIRITUALIST)".

**What `target` contains**

| `kind` | Other fields |
|---|---|
| `portal` | `dest` (ECrabIslandType), `pool` (ECrabLootPool, the reward) |
| `totem` | `totemType` (ECrabTotemType), `cost`, `exploded` |
| `chest` | `cost`, `lootPool` (ECrabLootPool) |
| `pickup` | `cost` (more than 0 means a shop item), `currency` (ECrabCurrencyType), `lootPool` |

**What `world` offers.** Each list is built only if your rule asks for it:
- `world.island`
- `world.portals()`
- `world.groundItems()`: free items lying around, as item facts
- `world.totems()`
- `world.shopItems()`
- `world.crystals()`

**`opts.manualOnly = true`** applies the rule only to what the player does by hand, not to the
mod's own auto-loot.

**Ready-made rules** (`local worldrules = require("core.worldrules")`)

| Helper | Effect |
|---|---|
| `worldrules.portalPriority(msg, prefer)` | While a portal `prefer(p)` likes exists, the others are locked. |
| `worldrules.holdPortals(msg, need)` | Portals stay locked while an item `need(item)` lies on the island. A `%s` in `msg` becomes the items' names (`"Greedy: pick up %s first"`). |
| `worldrules.totemsFirst(msg, except)` | Portals stay locked while an unused totem exists (`except = { Reroll = true }`). |
| `worldrules.spendFirst(label)` | On shops, portals stay locked while you can afford a shop item or paid totem. The message is "`label`: you can still afford ... - spend it first". |
| `worldrules.lockKinds(msg, kinds, opts)` | Locks whole kinds: `{ totem = true, chest = true, pickup = true }`. Use `opts.exceptIslands = { Shop = true }` to exempt islands. |
| `worldrules.lockPaid(msg)` | Locks shop items and totems priced in crystals, and chests with any price (also ones that cost keys). Health-priced shop items stay allowed. |

**Action flags and wishes**

```lua
world:block(owner, action, message)   -- action: "drop", "slots" (buy slots) or "salvage"
world:want(owner, wish)               -- wish: "rocks" (unbreakable health rocks),
                                      -- "autoloot" (auto-loot chests and ground items once a non-shop island is cleared),
                                      -- "emptychests" (see below) or "deathwish" (every portal but
                                      -- shops gets the Death Wish blessing, in the lobby only New Run;
                                      -- the blessing's bonus Legendary chest is locked)
```

Both are undone by `world:remove(owner)`.

### 4.3 Damage: `services.damage` (core/blocklist.lua + game/damage.lua)

```lua
damage:block("weapon" | "melee" | "ability", opts)
damage:unblock(source, opts)    -- pass the same opts you blocked with
```

- A blocked source deals no damage to enemies. That includes everything it spawns (damage areas,
  beams, ground strikes, and the poison, ice or fire stacks they apply) and the effects of that
  source's mods: weapon mods for the gun, ability mods for the ability, melee mods for melee.
  A mod effect several sources could have made (e.g. Spike Strike on both the gun and the
  ability) is only blocked when all of them are.
- Perks and items are never affected.
- `opts.exceptWhenOnlyShielded = true` (melee) lets it work again when every enemy left is
  shielded, since shields need melee.
- Usually paired with `scope = "active_islands"` and `lobby = true`.

### 4.4 Controls: `services.controls` (core/controls.lua)

```lua
controls:blockAction(owner, "Jump")      -- an input action does nothing ("Reload", "Jump", …)
controls:setMovement(owner, spec)        -- spec fields below
controls:setUnstuck(owner, { action = "Jump", uses = 3, seconds = 3, label = name })
controls:resetUnstuck(owner)             -- refill the uses (e.g. in onIsland)
controls:release(owner)                  -- undo everything this owner asked for
controls:keyNames()                      -- the key names, for describing a layout
```

**Movement `spec` fields**
- `layout`: `rebind.inverted()` or `rebind.shuffle(rng)` (core/rebind.lua). Show it to the player
  with `rebind.describe(layout, controls:keyNames())`.
- `blocked = { forward = true }`: that direction does nothing.
- `stick = true`: the gamepad stick follows the layout too.

Changes are made in memory only; your saved key bindings are never written.

### 4.5 Loadout and gifts

**`services.loadout`** (game/loadout.lua)
- `current()` returns `{ weapon, ability, melee }`, or `nil` when there's no player yet. Each is an
  entry `{ name, key, unlocked, speed, da }`.
- `candidates(slot)` lists the entries available for a slot.
- Weapon mods: `weaponMods()`, `freeWeaponModSlots()`, `giveWeaponMod(name)`,
  `removeWeaponMod(name)`.
- Perks: `perks()`, `freePerkSlots()`, `givePerk(name)`, `removePerk(name)`.
- Relics: `relics()`, `freeRelicSlots()` (relics cap at 10, no duplicates), `giveRelic(name)`,
  `removeRelic(name)`. See Dragon's Hoard.
- Items are found by name. One the game hasn't loaded yet is found from its name too
  (core/assetpaths.lua follows the game's file naming), so there's no path list to edit.

**Gifts: `core/gift.lua`.** To hand the player items, use the gift helper. It gives them when the
challenge is switched on in the lobby (all or nothing, with a chat message), takes back only what
it gave when switched off, and tops up on a new run:

```lua
local gift = require("core.gift")
local hoard = gift.new { kind = "relic", names = config.DragonsHoard.Relics }  -- "weaponMod" | "perk" | "relic"

onSwitch = function(ctx, on) return hoard:switch(ctx, on) end,
activate = function(ctx)
    if ctx.run.isNew and (tonumber(ctx.state.island) or 0) <= 1 then hoard:topUp(ctx) end
    if not ctx.run.lobby then hoard:forget() end   -- the run owns them now
end,
```

Optional `noRoom(name, missing)` and `gotText(name, got)` change the chat texts. See Dragon's
Hoard, Aura Rizzler (`no_attacks.lua`) and Spin Cycle.

**`services.equip`** (core/loadoutjob.lua): the run-start loadout.

```lua
equip:want(id, name, { announce = "loadout", slots = { weapon = rule, … } })
equip:release(id)
```

Only Lady Luck uses this.

**`services.lobby.modifiers()`** returns the difficulty modifiers selected in the lobby. Use it
in `canStart`; Specialist requires `LockedSlots`.

### 4.6 Run counters and on-screen bars

```lua
watch:add(owner, function(state) … end)   -- called every poll while the run is going;
                                          -- return true to stop
watch:remove(owner)
```

- **`services.player`:** `damageTaken()` (the game's counter, armor included), `isDead()`,
  `onHit(owner, fn)` / `offHit(owner)` (`fn(damageTaken, armor)` after every hit on you, `armor` is
  true when a plate absorbed it), `kill()` (kills through armor and one-shot
  protection), `stopKill()`.
- **`services.meter`:** `show(left, limit)` and `hide()` for a health-style bar above the game's
  own.

See Teflon for all three together.

### 4.7 Other

- `services.rng` is `math.random`, swappable in tests.
- `services.randomizer:trigger()` uses the game's own Randomizer totem for the player
  (game/randomizer.lua): it rerolls every mod, perk and relic; the weapon, ability and melee stay.
  It returns `false` when the game isn't ready (no player yet), so call it from a watcher and try
  again on the next poll. See Randomizer.

**The game won't open the portals until every reward chest has been opened** (measured; taking
the items isn't needed). So a challenge that locks chests must also `world:want(id, "emptychests")`:
once a non-shop island is cleared, the mod opens the reward chests itself and switches their
items off, so nobody gets anything from them. See Looter Shooter.

---

## 5. What every challenge gets for free

- **Enforcement:** the game's own actions are cancelled. That covers take, buy, salvage, drop,
  opening chests, using totems, entering portals, buying slots, and auto-loot.
- **Chat messages** when a blocked action is tried, e.g. "Ninja: no weapon mods (salvage OK)".
- **Prompts:** the E part of a blocked item's, chest's, totem's or portal's prompt becomes
  "CAN'T PICK UP / BUY / OPEN / USE / ENTER (CHALLENGE)". Salvage-only items keep "X HOLD TO
  SALVAGE". The prompt switches back as soon as the thing is allowed again.
- **Auto-loot (L)** behaves exactly like the game's own, measured in the game
  (`core/autoloot.lua`), but only over the items your rules allow.
- **The F5 menu:** switch, description, stars, sorting, and unmet start requirements in red.
  Challenges that can't be combined (`incompatible`, or `loadout` against `rerollsLoadout`) are
  named in the detail panel ("Can't be combined with …"), greyed out while a clashing one is on,
  and switching one on is refused with a message.
  Once a run starts, the selection is locked in.
- **Records and medals,** once the run is won.

---

## 6. Recipes

**An item ban**

```lua
items:add(id, name, function(item)
    if item.rarity ~= "Common" and item.category ~= "Consumable" then
        return "salvage", "Common items only"
    end
end)
```

**A required weapon** (Gangster)

```lua
loadout = {
    weapon = { allow = function(w) return w.name == "Minigun" end, reason = "Minigun only" },
    need = "equip the Minigun to start the run",
},
```

That one field gives three things:
- New Run stays locked with "Gangster: equip the Minigun to start the run" until it's equipped;
- other weapons are locked during the run ("Gangster: Minigun only");
- Lady Luck can't be combined with it.

Details:
- Slots are `weapon`, `ability` and `melee`. `allow(entry)` is used twice:
  - for the equipped item at the New Run portal, where it gets the full loadout entry;
  - for pickups during the run, where it gets only `{ name, speed }` (speed when the game lists
    the weapon).

  So base it on `name` (and `speed`) only.
- `need` can be a function of the slots that failed. `bad` has only those slots, so check each
  one before using it. A check that throws is logged and does **not** block the start. Teflon's:

  ```lua
  need = function(bad)
      local using = {}
      for _, slot in ipairs({ "weapon", "ability", "melee" }) do
          if bad[slot] then using[#using + 1] = bad[slot].name end
      end
      return "unequip " .. table.concat(using, " and ") .. " to start the run"
  end,
  ```
- `lockPickups = false` on a slot bans only the start (Teflon).
- An unknown loadout or speed never blocks.

**Prefer a portal type**

```lua
world:add(id, worldrules.portalPriority(name .. ": Health portals first",
    function(p) return p.pool == "Health" end))
```

**Lock totems everywhere except shops**

```lua
world:add(id, worldrules.lockKinds(name .. ": no totems", { totem = true },
    { exceptIslands = { Shop = true } }))
```

**No spending and no dropping**

```lua
world:add(id, worldrules.lockPaid(name .. ": no spending"))
world:block(id, "drop", name .. ": no dropping")
```

**A custom world rule** (Chaos: shops locked while an Enhancement totem is unused)

```lua
world:add(id, function(target, world)
    if target.kind == "pickup" and (target.cost or 0) > 0 then
        for _, tt in ipairs(world.totems()) do
            if tt.totemType == "Enhancement" and not tt.exploded then
                return name .. ": use the Enhancement totem first"
            end
        end
    end
end)
```

**Practice in the lobby:** add `lobby = true`. Your `activate` then also runs in the lobby, with
`ctx.run.lobby == true`.

---

## 7. Where things live

| Path | What |
|---|---|
| `Scripts/challenges/` | One file per challenge (all picked up automatically), plus `index.lua` (a fallback list if the folder can't be scanned). |
| `Scripts/config.lua` | Settings: hotkey, damage types, per-challenge lists and limits, victory islands, medals. |
| `Scripts/core/` | Pure logic, no game access, unit-tested: session (run lifecycle), registry, itemrules, worldrules, startloadout (the `loadout` field), gift (lobby gifts), assetpaths, autoloot, controls, rebind, blocklist, prompttext, mapchange, viewmodel (menu data), records, store, datadir (where records are saved) and settings (the Settings tab). |
| `Scripts/game/` | Everything that touches the game: `world.lua` (hooks that cancel actions, prompts, auto-loot, rocks), `items.lua` (item facts and verdicts), `damage.lua`, `controls.lua` / `input.lua` (key bindings), `loadout.lua`, `player.lua`, `state.lua` (game state and enums). Development only: `devtools.lua` (reads the `debug_*.txt` flag files), `selftest.lua` (in-game tests), `damagelog.lua` (hit logging). |
| `Scripts/ui/` | The F5 menu, popups and the Teflon bar (UMG widgets built from Lua). |
| `Scripts/main.lua` | Wiring: builds every service, registers hooks, runs the game-thread tick. |
| `tests/` | Lua unit tests: `.venv/Scripts/python tests/run.py` (lupa, Lua 5.4). |
| `tools/` | `deploy.sh` (copy the mod into the game) and `ingame_check.sh` (launch, wait for a log line, screenshot). |

**The rule of the architecture:** `core/` never touches the game, so every decision is
unit-testable. `game/` is kept thin, and anything it does in the game is checked with a self-test.

---

## 8. Testing

**1. Unit tests (always, fast)**
- Run `.venv/Scripts/python tests/run.py`.
- Challenge tests live in files like `tests/test_world_challenges.lua` and
  `tests/test_challenges_loadout.lua`. They load the real challenge, give it fake services
  (`tests/lib/fakeloadout.lua` for the loadout), and check verdicts: `env.items:verdict(item{...})`,
  `env.world:check(target, world)`, and so on.
- Switch a challenge on and off the way the session does, which includes its `loadout`:
  `session.activateEffect(c, ctx)`, `session.deactivateEffect(c, ctx)` and
  `session.startCheck(c, ctx)` (`local session = require("core.session")`).
- `tests/test_challenge_contract.lua` checks every challenge automatically: whatever it sets up,
  it must take down again.
- Copy the nearest existing test.
- Write the test first and watch it fail.

**2. In the game (whenever game-side behaviour is involved)**
- `bash tools/deploy.sh` copies the mod into
  `…/Binaries/Win64/ue4ss/Mods/CrabTrials`. The records, the saved run and the settings aren't in
  that folder: they're in `%LOCALAPPDATA%/CrabChampions/Saved/CrabTrials/`.
- Don't run a test while you're playing: `ingame_check.sh` refuses to start if the game is
  already running.
- Back up `%LOCALAPPDATA%/CrabChampions/Saved/SaveGames` and `…/Saved/CrabTrials` before any test
  that plays a run, and restore both afterwards. Tests change inventories, crystals and the
  saved run.
- `game/selftest.lua` runs scripted tests in a real game when a flag file is in the mod folder.
  Examples:
  - `debug_selftest.txt`: the full suite, about 15 minutes; run it only now and then;
  - `debug_selftest_prompt.txt`: prompts;
  - `debug_selftest_continue.txt`: continuing a run (needs a run the lobby offers to continue);
  - `debug_selftest_lobbycontrols.txt`: key bindings;
  - `debug_selftest_sidefx.txt`: damage side effects;
  - `debug_selftest_hoard.txt`: giving relics (gifts);
  - `debug_selftest_assets.txt`: looking up items by name, including ones that don't exist.

  Two modes, `debug_selftest_controls.txt` and `debug_selftest_dmgkeys.txt`, log
  `selftest: KEY <name>` lines and wait for real key presses. Press the keys yourself, or have
  a small script press them while the game window is in front.

  Results are logged as `SELFTEST PASS/FAIL` lines. **Test only what you changed.** Add a small
  mode for your mechanic, following the existing ones: a block of steps in `selftest.lua`'s
  `buildSteps` behind an option, and its flag name in `SELFTEST_MODES` in `game/devtools.lua`.
- Never leave flag files behind in the game folder: the test would run again the next time
  you play. `ingame_check.sh` removes the ones it creates.

---

## 9. When the building blocks aren't enough

New game-side behaviour (a new action to block, a new kind of object to read) goes in `game/`,
with its decisions in `core/`. These are hard-won rules for UE4SS 4.0 Lua in this game.

**Threads**
- Never use `LoopAsync` or `ExecuteWithDelay`. They run on a background thread that shares Lua
  with game-thread hooks, and they crashed the game mid-run.
- Use `LoopInGameThreadWithDelay`, `ExecuteInGameThread` and `ExecuteInGameThreadWithDelay`.
- Don't touch game objects at mod load. Start from the `ClientRestart` hook; main.lua already
  does.

**Hooks**
- Pre-hooks can rewrite parameters, and `param:set(nil)` on an object parameter turns the call
  into a harmless no-op. That's how every lock works.
- Hooks only fire for UFunctions. Much of the game's logic is native C++ that calls nothing
  hookable:
  - the host's own damage, apart from ServerDealDamage;
  - auto-loot's take;
  - damage areas and strikes.

  When a hook can't see something, the workaround is data: zero a data-asset or class-default
  value while the challenge is on, and restore it afterwards. Melee damage and damage side
  effects work this way.
- Calling a game function from Lua does nothing if it needs a cooldown or a charge, e.g.
  ServerAbility. Some actions can only be tested by a real player.

**Reading game data safely**
- `obj:GetFName()` on a null object crashes the whole game, and `pcall` can't catch it. Always
  check `valid(x)` (`x and x:IsValid()`) before using an object.
- Packed bool properties, such as `bIsChestOpened`, come back as a "TrivialObject". You can't
  read or write them.
- Every enum read builds a new table, so read enums sparingly. `game/state.lua` caches
  `enumName`.
- Item facts are cached per actor (`game/items.lua`), so the game isn't re-read every tick.

**How the game behaves (measured)**
- Portals appear only after a reward is taken.
- Health rocks are spawned by game mechanics, not placed on islands.
- The game buys a priced chest if you can afford it.
- Relics cap at 10.
- Big Chests spawn their items over several seconds.

**Finding out what the game does**
- Write a self-test or research mode that logs before and after, then let the game act.
- `CrabPC:ClientNotifyDamageDealt` reports every hit the player lands, which is handy for damage
  questions.
- The temporary diagnostic `debug_damage_log.txt` (`game/damagelog.lua`) logs hits and the
  player's damaging objects. Switch it on and play to collect data the mod can't produce by
  itself.
- If the game crashes, the crash reports are in `%LOCALAPPDATA%/CrabChampions/Saved/Crashes`.
  UE4SS's debug build ships symbols (`.pdb`) that turn their addresses into source lines.
