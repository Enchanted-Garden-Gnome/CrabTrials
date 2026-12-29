# Changelog

## 1.4.3 (2026-12-29)

- **Keys are never blocked.** Whatever challenges are on, you can open key chests and take the keys.
  Before, BFF Tony and Iridia's Pain made keys salvage only (which the game can't do), and Iridia's
  Hell and Looter Shooter took them away. Those two still open the reward chests for you, but the key
  now stays there for you to take.

## 1.4.2 (2026-12-27)

- **Teflon** only counts damage to your health. Damage absorbed by armor plates no longer uses up
  the bar, also after continuing a run.

## 1.4.1 (2026-12-23)

- **Fix: a continued run could get challenges it never had**, and a false medal with them. After a
  win, the next start of the game copied an old saved run back from the mod's `data` folder. The old
  data is now copied only once, on the first start after updating from a version before 1.4.0.
- **Fix: a won run lost its challenges** when you went back to the lobby and continued it past the
  victory island. It now keeps them, and nothing is counted twice.
- **Continue Run** only restores the saved challenges if the island fits the saved run, so they can't
  end up on a different run of the same difficulty.
- **Watching a replay** (Crab Replay mod) no longer counts as a run.
- **Fix: No Melee** kept melee off while an immortal snail was around, even when every other enemy
  left was shielded. Immortal snails no longer count.

## 1.4.0 (2026-12-20)

- **Your records now live in the game's save folder**
  (`%LOCALAPPDATA%\CrabChampions\Saved\CrabTrials`), so updating or reinstalling the mod by
  replacing its folder keeps them. The first start copies them over from the old `data` folder.
- **New Settings tab** in the menu: change the menu key, Grounded's unstuck key and the detailed
  log without editing `config.lua`. Changes work at once.
- **Multiplayer warning:** the menu tells you when other players are in your game, since the
  challenges' rules apply to them too.
- The release zip now holds just the `CrabTrials` folder (with the readme inside it): unzip it
  straight into `ue4ss/Mods`.
- **Button-Masher** no longer stops you from picking up, salvaging or opening chests, so it's now
  ★. Auto-loot runs the moment an island is cleared (it used to wait 1.5 seconds), and again for
  any reward chest or item on the ground that shows up later.
- **Fix: auto-loot (L)** could take items off the ground that a challenge doesn't allow. Ground
  items now follow the same rules as chest items: locked ones stay, salvage-only ones are salvaged.
- **Fix: Iridia's Hell** could never be won: it locked the reward chests, and the portals only open
  once those are opened. They're now emptied for you once an island is cleared, like Looter
  Shooter's.
- **Greedy, Lumbering and Spin Cycle** name the item that keeps the portals locked ("Greedy: pick
  up Mega Greed first").
- **Fix: Greedy** and other challenges that keep the portals locked while an item lies on the island
  could keep them locked for a while after you had picked it up.

## 1.3.1 (2026-12-15)

- The Records tab's tiles show each challenge's difficulty (its stars).
- The stars in the challenge list line up on the right.

## 1.3.0 (2026-12-14)

- **The Records tab is back** in the menu: a tile per challenge with its best medal and how many
  of your runs with it you won. Click a tile to jump to that challenge.
- **New sort: Completed** puts the challenges you've beaten first. The Sort button now cycles
  Difficulty, A-Z and Completed, on both tabs.
- Left/Right switch tabs again; Page Up/Page Down (or the arrows under the list) turn the page.
- **Fix:** the Prismatic medal in the menu and popups is the game's colourful one (the medal next to
  your name), not the pale plain icon.

## 1.2.2 (2026-12-14)

- **Fix: Death Wish** hid the bonus Legendary chest but left its items lying on the ground, free to
  take. The bonus chest is now locked instead ("Can't open"); auto-loot skips it too.

## 1.2.1 (2026-12-14)

- **Death Wish** is now ★★★★★: it takes away the bonus Legendary chest the blessing gives. One
  Legendary chest goes after each island, so one you'd have had anyway (a boss's) stays.

## 1.2.0 (2026-12-13)

- **New challenge: Death Wish** (★★★). Every island is a Death Wish island, using the game's own
  blessing: an elite enemy and 10 random challenge modifiers on every island, and a bonus Legendary
  chest after each one (Gauntlet islands give their own rewards instead). Island 1 too (the New Run
  portal gets it in the lobby). Shops are left alone.
- **Spendthrift** now says what you can still afford, and its price, when it keeps a portal
  locked.

## 1.1.1 (2026-12-13)

- **Fix: Gangster and Lumbering** missed most Speed items. They went by a hidden game tag that
  only 3 items have, not the Speed label shown on the item (23 items, e.g. Fast Shot, Rapid Fire,
  Stamina, Thrusters). Gangster now puts every item with the Speed label first in chests, and
  Lumbering makes every one of them salvage-only.
- **Crab Bender** now goes by the Elemental label too, so Spore Shot, Arcane Blast and Random Shot
  count as elemental weapon mods (for the run and for its start requirement).
- **Greedy** also counts items with the Greed label, not only Greed-rarity ones.

## 1.1.0 (2026-12-13)

- **New challenge: Looter Shooter** (★★★). You start with Rare Treasure, Bounty Hunter and
  Driller, and every chest is locked, so your loot comes from enemies and rocks. Reward chests are
  emptied for you once an island is cleared (the game won't open the portals until they're
  opened), and you get nothing from them.
- **New challenge: Randomizer** (★★★). At the start of every island the mod uses the game's own
  Randomizer totem for you: your mods, perks and relics are rerolled; your weapon, ability and
  melee stay. It can't be combined with challenges that give you items (Looter Shooter, Dragon's
  Hoard, Spin Cycle, Aura Rizzler).
- **Fix:** switched-on challenges are set up again whenever the lobby loads (after a run, or
  "Quit to lobby" in the lobby). Before, Aura Rizzler stayed on but its Damage Aura was gone, and
  the same went for the other challenges that hand out items.
- **Fix: Oh Health** picked the wrong items in chests. It went by the game's "Healing" tag, which
  most health items (Vitality, Mango, the armor rings, ...) don't have and the Vampire melee mod
  does. It now uses the game's Health loot pool, the same one as Health portals.
- Chat messages that list three or more items now read "A, B and C".

## 1.0.1 (2026-12-11)

- **No Shooting, No Melee, No Abilities and Aura Rizzler now also stop the blocked source's mods.**
  Effects like Bubble Shot's bubbles, Fire Strike, Fire Explosion's fire area, the elemental
  storms and the claw mods' burn / arcane stacks no longer hurt enemies while their gun, ability
  or melee is blocked. Perks are never affected. A shot that hits in the very same frame it's
  fired can still let a tiny mod hit through.

## 1.0.0 (2026-12-11)

First release.

- **33 challenges**, rated 1-5 stars for difficulty. The rules are enforced, not tracked: locked
  items, chests, totems and portals can't be used, and their prompts say why
  ("CAN'T PICK UP (NINJA)").
- **Medals** for winning with a challenge on, per difficulty (Bronze to Prismatic), plus
  **Full Flex** for a full flex Prismatic win.
- **Stats per difficulty** for every challenge: wins, attempts, best island reached and fastest
  win, shown as a chart in the F5 menu. Beaten challenges are green in the list.
- **The F5 menu:** switch challenges on in the lobby, sort by difficulty or A-Z, and see unmet
  start requirements and challenges that can't be combined.
- **Practice in the lobby:** the damage and control challenges also work on the target dummies.
- **Auto-loot (L)** behaves like the game's own but respects the active challenges.
- **Making challenges:** one Lua file per challenge, picked up automatically. See the README and
  `docs/adding-challenges.md`.
- Requires UE4SS 4.0.0. Single-player only.
