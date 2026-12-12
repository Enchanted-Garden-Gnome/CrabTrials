# Changelog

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
