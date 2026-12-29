# ⚠️ WARNING: THIS PROJECT WAS VIBE CODED ⚠️

> **This mod was built almost entirely by an AI coding assistant, directed and play-tested by a
> human.** It has a lot of automated tests and has been checked in the real game, but nobody has
> reviewed every line by hand. Expect rough edges, back up your save before you use it, and
> report what breaks: on GitHub or to `@gnome` on the Crab Champions Discord.

---

# Crab Trials

- **36 challenges**, each rated 1-5 stars for difficulty.
- **The rules are enforced, not just tracked.** A locked item can't be picked up, a locked portal
  won't open, and the prompt tells you why ("CAN'T PICK UP (NINJA)"). You can't fail a
  challenge by accident: dying is the only way to lose.
- **A medal per difficulty** (Bronze up to Prismatic), plus **Full Flex** for a full flex Prismatic win
  (Prismatic with all 8 flex modifiers on).
- **Stats per difficulty** for every challenge: wins, attempts, best island reached and fastest
  win. Challenges you've beaten show up green in the list.
- **Practice in the lobby:** the damage and control challenges also work on the lobby's target
  dummies while they're switched on.

**Single-player only.** It isn't made for multiplayer. As the host, its rules would also apply
to your guests (the menu warns you when someone else is in your game).

---

## Requirements

- **Crab Champions** on Steam. Tested on early access v2470.
- **UE4SS 4.0.0** ([UE4SS releases](https://github.com/UE4SS-RE/RE-UE4SS/releases)). Older
  versions such as 3.0.1 crashed at startup with this game in testing.

## Install

1. Install UE4SS 4.0.0 into the game's
   `steamapps/common/Crab Champions/CrabChampions/Binaries/Win64` folder. This puts `dwmapi.dll`
   and a `ue4ss` folder there.
2. Download the latest `CrabTrials-<version>.zip` from the
   [Releases page](https://github.com/Enchanted-Garden-Gnome/CrabTrials/releases/latest) and
   unzip it into `Binaries/Win64/ue4ss/Mods/`, so you get
   `.../ue4ss/Mods/CrabTrials/Scripts/main.lua`. The `enabled.txt` file inside switches the mod on.
3. Start the game. In the lobby, press **F5**.

**Update:** delete the old `ue4ss/Mods/CrabTrials` folder and unzip the new one in its place.
Your records and settings aren't in that folder (see [Records and settings](#records-and-settings)),
so they're kept.

**Uninstall:** delete `ue4ss/Mods/CrabTrials`. Your records stay in the game's save folder; delete
`CrabTrials` there too if you want them gone.

## How to play

1. **In the lobby, press F5** to open the menu.
   - **Three tabs:** Challenges, Records and Settings. Click a tab or press Left/Right.
   - **The list** (Challenges tab): click a switch or press Space to turn a challenge on. Up/Down
     picks one, Page Up/Page Down or the arrows under the list turn the page. Challenges you've won
     at least once have a **green** name.
   - **The details** on the right: what the challenge does, its goal, and a chart with a row per
     difficulty (see below).
   - **The Records tab:** a tile per challenge with the best medal you've won with it, its
     difficulty and how many of your runs with it you won. Click a tile to open that challenge
     on the Challenges tab.
   - **The Settings tab:** the menu key, Grounded's unstuck key and the detailed log. Click `<` or
     `>`, or press Space on a setting. Changes work at once and are saved.
   - **Sort button:** by difficulty (stars, easiest first), A-Z, or completed (the challenges
     you've beaten first). It sorts both tabs.
   - The footer shows how many challenges are on and how many you've beaten.
2. **Start a new run.** Your challenges lock in when the run starts and can't be changed until
   you're back in the lobby.
   - Whenever the lobby loads (after a run, or "Quit to lobby"), every challenge you have switched
     on is set up again, so items it gives you (like Aura Rizzler's Damage Aura) come back.
   - Some challenges need a certain loadout (e.g. Gangster needs the Minigun). The New Run portal
     stays closed until you have it, and the menu shows what's missing in red.
   - Some challenges can't be combined (Lady Luck rerolls your loadout, so it can't be combined
     with challenges that require one). The menu says so and won't switch the second one on.
3. **Win the run.** That's island 28, or 56 on Diamond and Prismatic. Every challenge you had on
   gets that difficulty's medal, and a popup tells you.
4. **Continue Run** keeps the challenges the run started with, also when you go on after winning.
   **Dying** ends the run without a medal; nothing is lost.

**The chart** in each challenge's details has a row per difficulty (plus Full Flex), with that
difficulty's medal (lit once you've won it) and:
- **Wins.**
- **Attempts:** new runs started with the challenge on. Continuing a run doesn't count again.
- **Best island:** the highest island you've reached, win or not.
- **Fastest win:** the game's run time at the moment you cleared the final island.

A full flex Prismatic run counts in both the Prismatic and the Full Flex row.

**Keys:** F5 opens and closes the menu. J is Grounded's "unstuck" key, which lets you jump for 3
seconds, 3 times per island. You can change both on the Settings tab.

## Challenges

**Fights only** means it's only active while you're fighting an island (and in the lobby, for
practice). **Whole run** means it's active for the entire run.

**Keys are never blocked:** whatever is switched on, you can open key chests and take the keys.

| Challenge | Stars | Active | What it does |
|---|---|---|---|
| No Shooting | ★ | Fights only | Your gun and its weapon mods can't hurt enemies (no damage, no stacks). |
| No Melee | ★ | Fights only | Your melee and melee mods can't hurt enemies, unless every enemy left is shielded (immortal snails don't count). |
| No Abilities | ★ | Fights only | Your ability and ability mods can't hurt enemies. |
| Aura Rizzler | ★ | Fights only | You get Damage Aura. Your gun, melee and ability, and their mods, can't hurt enemies (melee can when every enemy left is shielded) - only perks and relics can. |
| Ninja | ★★ | Whole run | No weapon mods (salvage only). |
| Peasant | ★★ | Whole run | Common items only: anything rarer is salvage only. Consumables are fine. |
| Tamotoa | ★★ | Whole run | No Common items (salvage only). Consumables are fine. |
| BFF Tony | ★★★ | Whole run | Outside shops, every item except keys is salvage only. Shops work normally. |
| Oh Health | ★ | Whole run | Health first: while a chest holds a health item its other items are locked, and Health portals lock the other portals. |
| Greedy | ★ | Whole run | Greed and Economy first: while a chest holds one its other items are locked, Greed and Economy portals lock the others, and portals stay locked while one is left on the island. |
| Lumbering | ★★ | Whole run | No Speed items (salvage only). Big Shot, Ring of Power and Ring of Tankiness come first in chests, and portals stay locked while one is left on the island. |
| Chaos | ★ | Whole run | Enhancement mods only: other weapon mods are locked while one is on offer, otherwise salvage only. Anvil portals come first, and shops stay locked while an Enhancement totem is unused. |
| Feelin' Lucky | ★ | Whole run | No reload key. Your gun still reloads when it's empty. |
| Grounded | ★★ | Whole run | No jumping. Stuck? Press J (or your unstuck key) to jump for 3 s (3 times per island). |
| Backasswards | ★★ | Whole run | Your forward key does nothing. (Keyboard only.) |
| Rebind Purgatory | ★★★ | Whole run | Movement keys are inverted: forward walks back, left walks right. |
| Rebind Hell | ★★★ | Whole run | Your movement keys are shuffled once per run (shown on screen). (Keyboard only.) |
| Rebind Roulette | ★★★★ | Whole run | Your movement keys are reshuffled every island (shown on screen). (Keyboard only.) |
| Lady Luck | ★ | Whole run | You start with a random unlocked weapon, ability and melee. Then play normally. |
| Gangster | ★ | Whole run | Minigun only (needed to start; other weapons locked). Speed items and Speed portals come first. |
| Spin Cycle | ★★ | Whole run | You get Spiral Shot and Chaotic Shot. Slow weapons only (needed to start; fast ones locked). Those shots come first in chests, and portals stay locked while one is left on the island. |
| Crab Bender | ★★ | Whole run | Elemental weapon mods only (you need one to start; others are salvage only). Elemental portals come first. |
| Teflon | ★★★ | Whole run | Taking 1000 damage to your health in total kills you (bar above it). Armor hits don't count. Can't start with Lightning Scepter, Grappling Hook or Hammer; Ring Of Gravity is salvage only. |
| Spiritualist | ★ | Whole run | Use up every totem (except Reroll) before the portals open. |
| Spendthrift | ★ | Whole run | On shop islands, portals stay locked while you can still afford a shop item or paid totem. |
| Specialist | ★★ | Whole run | Needs the Locked Slots modifier, and you can't buy slots. |
| Miser | ★★ | Whole run | No spending: crystal-priced shop items and totems and all paid chests (also ones that cost keys) are locked, and no dropping items. |
| Fragile | ★★ | Whole run | Health rocks can't be broken, and anything that changes your max health is salvage only. |
| Iridia's Pain | ★★★ | Whole run | Outside shops, every item except keys is salvage only. Totems are locked and health rocks can't be broken. |
| Iridia's Hell | ★★★★ | Whole run | Nothing except keys can be taken, salvaged or bought, chests and totems are locked (reward chests are emptied for you), and health rocks can't be broken. |
| Button-Masher | ★ | Whole run | Reward chests and items on the ground are auto-looted the moment an island is cleared. Shops are left alone. |
| Realist | ★★ | Whole run | Military weapons only (needed to start; others locked). Enhancement and extra-projectile mods are salvage only, and Enhancement totems are locked. |
| Dragon's Hoard | ★★★ | Whole run | You start with every Greed relic. |
| Looter Shooter | ★★★ | Whole run | You start with Rare Treasure, Bounty Hunter and Driller. Chests except key chests are locked (reward chests are emptied for you). |
| Randomizer | ★★★ | Whole run | At the start of every island your mods, perks and relics are randomized, like using a Randomizer totem. |
| Death Wish | ★★★★★ | Whole run | Every island is a Death Wish island (the game's blessing): an elite enemy and 10 random challenge modifiers, but without the blessing's bonus Legendary chest. Shops are left alone. |

**Salvage only** means you can't take the item, but you can still salvage it (X) for crystals.
**Locked** means you can't do either.

**Can't be combined:** Randomizer can't be on together with Looter Shooter, Dragon's Hoard, Spin
Cycle or Aura Rizzler (its first roll would take away the items they give you), and Lady Luck
can't be on with a challenge that needs a particular weapon, ability or melee.

## Records and settings

- **Records** (medals, attempts, wins and personal bests), a run you can continue and your menu
  settings are saved in the game's save folder:
  `%LOCALAPPDATA%\CrabChampions\Saved\CrabTrials\` (paste that into the Explorer address bar).
  The Settings tab shows the full path. Updating or reinstalling the mod doesn't touch them.
  - Versions before 1.4.0 kept them in `ue4ss/Mods/CrabTrials/data/`. The first start of 1.4.0
    copies them over and leaves a note in the old folder. That happens only once:
    `old data copied.txt` in the save folder marks it as done.
  - The mod never writes over a records file it can't read; it moves it aside as
    `records.bad.lua` instead.
- **Settings:** the Settings tab in the menu covers the menu key, Grounded's unstuck key and the
  detailed log. Everything else is in `CrabTrials/Scripts/config.lua` (restart the game after
  editing it). What you set in the menu wins over `config.lua`.
  - `Teflon.DamageLimit`, `Realist.Weapons`, `DragonsHoard.Relics`: per-challenge lists and limits.
  - `LogState` (the detailed log): write a line to `ue4ss/UE4SS.log` on every island and state
    change (off by default). Turn it on for bug reports.
- **Logs:** everything the mod does goes to `ue4ss/UE4SS.log`, in lines starting with `[CrabTrials]`.
  Include them when you report a problem.

---

## Making your own challenges

A challenge is **one Lua file** in `CrabTrials/Scripts/challenges/`. Drop a file in, restart the
game, and it's in the menu. You don't need to edit anything else.

This section is the short version. The full reference, with every building block and field, is
[docs/adding-challenges.md](docs/adding-challenges.md).

### The rules every challenge follows

- **No "you failed" state.** Don't check a rule and fail the player; make breaking it impossible.
  Lock the item, lock the portal, block the damage. If a limit is broken (like Teflon's damage
  limit), the player dies.
- **Loadout restrictions are start requirements.** Don't swap the player's weapon; keep the New
  Run portal closed until they equip the right one.
- **Say why.** Give every rule a short reason, and the mod shows it in chat and on the prompt.

### A first challenge

`CrabTrials/Scripts/challenges/no_perks.lua`:

```lua
-- No Perks: perks are salvage only.
return {
    id = "no_perks",              -- records are saved under this: never change it
    name = "No Perks",            -- shown in the menu, in chat and on prompts
    description = "Perks are salvage only.",
    scope = "whole_run",          -- or "active_islands" (only while fighting)
    stars = 2,                    -- difficulty, 1 to 5

    activate = function(ctx)      -- the challenge switches on
        ctx.services.items:add(ctx.challenge.id, ctx.challenge.name, function(item)
            if item.category == "Perk" then return "salvage", "no perks" end
        end)
    end,
    deactivate = function(ctx)    -- the challenge switches off: undo everything activate did
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
```

That's a complete challenge. In the game, perks now say "CAN'T PICK UP (NO PERKS)", and pressing
E posts "No Perks: no perks (salvage OK)" in chat. Auto-loot skips them too. The menu sorts it
in by its stars.

### The fields

| Field | What it's for |
|---|---|
| `id`, `name`, `description`, `scope` | Required. |
| `stars` | Difficulty, 1-5. |
| `activate(ctx)` / `deactivate(ctx)` | Switch your rules on and off. Always both. |
| `loadout` | Required starting weapon / ability / melee (see below). |
| `canStart(ctx)` | Any other start requirement: return `true`, or `false, "Name: what to do"`. |
| `onSwitch(ctx, on)` | Runs when the menu switch is flipped. Return `false` to refuse. Used for gifts. |
| `describe()` | Returns the description when it's shown, for text that follows a setting (see Grounded). |
| `onIsland(ctx)` | Runs each time the island number changes during the run (not for the first island). |
| `lobby = true` | Also active in the lobby while switched on, for practice. |
| `incompatible = { "other_id" }` | Can't be switched on together with these. |
| `goal = { island = 10 }` | Complete it by clearing island 10 instead of winning the run. |

### The building blocks (`ctx.services`)

Always pass `ctx.challenge.id` as the owner, and remove it again in `deactivate`.

**Items:** lock or salvage-only items.

```lua
ctx.services.items:add(id, name, function(item)
    if item.rarity ~= "Common" then return "salvage", "Common items only" end   -- or "locked"
end)
-- "X first": while a chest holds a health item, its other items are locked
ctx.services.items:addPriority(id, name .. ": health items first", function(item) return item.lootPool == "Health" end)
ctx.services.items:remove(id)
```

`item` has `name`, `category` (Weapon, WeaponMod, Perk, Relic, …), `rarity`, `lootPool`, `tag`
and `description`. `lootPool` is the label shown on the item (e.g. "Speed" with arrows, "Health"
with a heart): use it for "Speed items", "Health items" and so on. `tag` is a hidden game value
most items don't have.

**World:** lock portals, totems, chests and shop items.

```lua
local worldrules = require("core.worldrules")
ctx.services.world:add(id, worldrules.portalPriority(name .. ": Health portals first",
    function(portal) return portal.pool == "Health" end))
ctx.services.world:add(id, worldrules.lockKinds(name .. ": no totems", { totem = true }))
ctx.services.world:block(id, "drop", name .. ": no dropping")   -- also "slots", "salvage"
ctx.services.world:remove(id)
```

Other ready-made rules: `holdPortals`, `totemsFirst`, `spendFirst` and `lockPaid`. Wishes:
`ctx.services.world:want(id, "rocks")` (health rocks can't be broken), `"autoloot"` (auto-loot
after each clear), `"emptychests"` (reward chests are emptied for nothing, so locked chests
don't keep the portals shut) and `"deathwish"` (every portal but shops gets the Death Wish blessing, without its bonus
Legendary chest).

**Damage:** stop your gun, melee or ability from hurting enemies.

```lua
ctx.services.damage:block("weapon")      -- "weapon", "melee" or "ability"
ctx.services.damage:unblock("weapon")
```

**Controls:** disable or remap keys (in memory only; your saved bindings are never touched).

```lua
ctx.services.controls:blockAction(id, "Jump")
ctx.services.controls:setMovement(id, { layout = require("core.rebind").inverted() })
ctx.services.controls:release(id)
```

**A required loadout:** one field does the New Run check, the lock on other weapons during the
run, and the "can't combine with Lady Luck" rule.

```lua
loadout = {
    weapon = { allow = function(w) return w.name == "Minigun" end, reason = "Minigun only" },
    need = "equip the Minigun to start the run",
},
```

**Gifts:** hand the player items when the challenge is switched on.

```lua
local gift = require("core.gift")
local shots = gift.new { kind = "weaponMod", names = { "Spiral Shot" } }   -- or "perk", "relic"

onSwitch = function(ctx, on) return shots:switch(ctx, on) end,   -- give / take back in the lobby
activate = function(ctx)
    if ctx.run.isNew then shots:topUp(ctx) end                   -- a new run: give what's missing
    if not ctx.run.lobby then shots:forget() end                 -- the run owns them now
end,
deactivate = function() end,
```

**The Randomizer totem:** `ctx.services.randomizer:trigger()` uses the game's own Randomizer
totem for the player (it returns `false` if the game isn't ready yet). See Randomizer.

**Counters and limits:** `ctx.services.watch:add(id, fn)` runs `fn(state)` on every game poll
during the run. `ctx.services.player` gives `damageTaken()`, `onHit()` and `kill()`, and
`ctx.services.meter:show(left, limit)` draws a bar. Teflon uses all three.

**Settings** such as lists of names and numbers belong in `config.lua`, not in the challenge file.

### Check your challenge

1. Run the unit tests (see below). They load every challenge file automatically and check that it
   loads cleanly and that `deactivate` undoes everything `activate` did.
2. Start the game, press F5 and try it. If it doesn't show up, search `ue4ss/UE4SS.log` for
   `CrabTrials`: a broken challenge file is skipped with the reason.
3. The easiest way to write a new challenge is to copy the existing one closest to it.

---

## For developers

```
CrabTrials/Scripts/
  main.lua          wiring: builds the services, registers the game hooks, runs the tick
  config.lua        settings
  challenges/       one file per challenge (+ index.lua: fallback list if the folder can't be scanned)
  core/             pure logic with no game access, all unit-tested
  game/             everything that touches the game (hooks, items, damage, loadout, ...)
  ui/               the menu, popups and the Teflon bar
tests/              unit tests (Lua, run through Python + lupa)
tools/              deploy.sh (copy the mod into the game), package.py (build the release zip)
                    and in-game check scripts
trailer/            films the mod in the game and builds the trailer and the Nexus page pictures (see its README)
docs/               adding-challenges.md (the full guide to making challenges)
```

**Unit tests** (Windows; Python 3):

```
python -m venv .venv
.venv/Scripts/pip install -r requirements-dev.txt
.venv/Scripts/python tests/run.py
```

**In-game self-tests:** `game/selftest.lua` plays scripted checks in the real game when a
`debug_selftest*.txt` flag file is in the mod folder (see `game/devtools.lua`). They change your
inventory and save, so back up `%LOCALAPPDATA%/CrabChampions/Saved/SaveGames` first, and never
leave flag files behind. Players never need these files.

## Contributing

Bug reports, new challenges and fixes are welcome.

- **A bug:** either open an
  [issue on GitHub](https://github.com/Enchanted-Garden-Gnome/CrabTrials/issues) or send it to
  `@gnome` on the Crab Champions Discord. Include what you did, what happened, and the
  `[CrabTrials]` lines from `ue4ss/UE4SS.log`. Turning on the detailed log on the Settings tab
  first makes the log more useful.
- **A change or a new challenge:** follow the design rules above and
  [docs/adding-challenges.md](docs/adding-challenges.md), make sure the unit tests pass, and say
  in the pull request how you checked it in the game. The tests also run automatically on every
  pull request.
- **Releases** are automatic: bump the version in `CrabTrials/Scripts/version.lua` and add a
  `## <version>` section to `CHANGELOG.md`. When that reaches `main`, GitHub runs the tests,
  builds the zip (`tools/package.py`), publishes it on the Releases page and uploads it to Nexus Mods.

## Changes

See [CHANGELOG.md](CHANGELOG.md). The version is logged at startup ("Crab Trials 1.0.0: loaded 35
challenges").

## License

[MIT](LICENSE). Crab Champions belongs to its developers; this is an unofficial fan mod.
