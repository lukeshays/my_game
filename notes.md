# Game Design Notes

> **Working title:** TBD (ideas: *Sweet Defense*, *Sugar Rush TD*, *Candy Crusade*)
>
> **How to read this doc:** Lines without a tag are decisions already made.
> Lines tagged **[Proposal]** are suggestions to fill gaps; keep, change, or cut them.
> Unresolved choices are listed under [Open Questions](#open-questions).

---

## 1. Elevator Pitch

A cartoon tower defense game where an army of candy defends its land from waves of
invading vegetables. Each run, you pick a candy hero, build a deck of cards between
waves, and use them to strengthen your towers and weaken the incoming veggies.
Waves are semi-random, so no two runs play out the same way.

**Inspirations:** Bloons TD (tower defense feel), Slay the Spire (character choice,
deck building, run structure).

### Design Pillars [Proposal]
1. **Every round brings a choice.** Something meaningful to decide between waves.
2. **Runs feel different.** Randomized waves and card offers keep replays fresh.
3. **Readable at a glance.** Phone-sized screen; clear silhouettes, colors, and paths.
4. **Short sessions.** One run fits a commute (about 15–25 minutes).

---

## 2. Platform & Technical

| Item | Decision |
|---|---|
| Engine | Godot |
| Launch platform | Android |
| Later platforms | iPhone, then PC |
| Orientation | Landscape only on mobile |
| Language | **[Proposal]** GDScript (fastest iteration in Godot) |
| Target hardware | **[Proposal]** Mid-range Android phones from about 2020 onward; 60 fps target |

**[Proposal] Technical notes**
- Use data-driven definitions (Godot `Resource` files) for towers, cards, enemies, and
  waves so content can be added without code changes.
- Build for touch input first; plan the UI so it scales to mouse/keyboard for PC.
- Save runs between rounds so mobile players can quit and resume.
- Set Godot's handheld orientation to *sensor landscape* so the game works with the
  phone rotated either way.
- Keep important UI clear of phone notches and camera cutouts (safe areas).

---

## 3. Core Gameplay Loop

```
Choose character → Start run with 10-card starter deck
      ↓
┌─→ Build phase: place/upgrade towers, play cards
│     ↓
│   Wave phase: enemies follow the path, towers fight automatically
│     ↓
│   Reward phase: pick 1 new card (from a choice of 3 [Proposal])
└─────┘
      ↓
Run ends: win (survive the final wave) or lose (lives reach 0)
```

- Round-based waves of enemies.
- An additional card is awarded between rounds.
- **[Proposal]** Player has a pool of **lives**; each enemy that reaches the end of the
  path removes lives (bigger veggies remove more).
- **[Proposal]** A run is about 20–30 waves, with a boss wave every 10.

---

## 4. Characters (Candy Heroes)

- The player chooses 1 of 3–5 characters at the start of a run.
- **[Proposal]** Each character has:
  - A unique **starter deck** (the 10 predetermined cards)
  - A **passive ability** that shapes their playstyle
  - A **character-exclusive card pool** in addition to shared cards

**[Proposal] Example roster**

| Character | Theme | Playstyle |
|---|---|---|
| Gummy Bear General | Gummies | Many cheap towers, swarm buffs |
| Peppermint Wizard | Mints | Slows and freezes, crowd control |
| Sour Patch Bandit | Sour candy | Poison and damage over time |
| Chocolate Baron | Chocolate | Economy, expensive high-power towers |
| Rock Candy Golem | Hard candy | Few durable towers, heavy single-target damage |

---

## 5. Cards & Deck Building

- The player receives 10 predetermined cards to start.
- Cards are chosen between rounds to **enhance towers** or **nerf enemies**.

**[Proposal] Card types**
- **Tower cards:** place a new tower on the grid.
- **Upgrade cards:** improve one tower or all towers of one type.
- **Sabotage cards:** weaken the next wave (slow it, lower health, remove an enemy type).
- **Spell cards:** one-time effects during a wave (for example, a caramel flood that
  freezes enemies in a zone).
- **Economy cards:** gain currency or extra draws.

**[Proposal] Card mechanics**
- Draw a hand of about 5 cards each build phase; unplayed cards are discarded.
- Cards cost **Sugar** (energy) that refills every round.
- Card rarity: Common / Uncommon / Rare.
- Options to remove or upgrade cards occasionally, to keep the deck lean.

---

## 6. Towers

- One tower occupies one grid square.
- **[Proposal]** Towers are placed by playing tower cards (ties the deck to the board).
- **[Proposal]** Towers attack automatically during waves; the player doesn't aim.
- **[Proposal]** Each tower has a few upgrade tiers, unlocked through upgrade cards.

**[Proposal] Starter tower ideas**

| Tower | Role |
|---|---|
| Jellybean Shooter | Basic single-target ranged attack |
| Lollipop Catapult | Area-of-effect damage |
| Cotton Candy Cloud | Slows enemies in range |
| Gumball Machine | Rapid-fire, low damage |
| Licorice Whip | Short range, high damage |

---

## 7. Enemies & Waves

- Enemies are vegetables.
- Enemies travel along a predefined path.
- Waves are semi-random, not set in stone like in Bloons TD.

**[Proposal] Wave generation**
- Each wave has a **difficulty budget** that grows over the run. The generator "buys"
  enemies from that budget, so waves are random but fairly balanced.
- Hand-designed **boss waves** at set milestones.
- Preview the next wave's enemy types during the build phase so cards like
  "nerf enemies" are a real strategic choice.

**[Proposal] Enemy ideas**

| Enemy | Trait |
|---|---|
| Pea Pod | Weak, comes in large groups |
| Carrot | Fast |
| Potato | Tanky and slow |
| Onion | Splits into smaller layers when defeated |
| Broccoli | Heals nearby veggies |
| Artichoke | Armored; resists weak attacks |
| Pumpkin King (boss) | Huge health, spawns minions |

---

## 8. Maps

- Grid-based, bird's-eye view.
- **[Proposal]** Grid sized for landscape phone screens (for example, 16 wide by 9 tall).
- **[Proposal]** Several maps themed around candy lands (Gingerbread Village,
  Chocolate River, Frosted Peaks), each with a different path layout.
- **[Proposal]** Some squares are blocked (decorations, rocks) to shape tower placement.

---

## 9. Art & Audio

- Cartoonish animation
- Theme: candy vs. vegetables
- The player is candy; enemies are vegetables.

**[Proposal]**
- Bright, saturated candy palette for the player side; earthy greens and browns
  for the veggies so the two sides are easy to tell apart.
- Cute, expressive characters; veggies are grumpy and mischievous rather than scary.
- Upbeat, bouncy music; crunchy and squishy sound effects for hits.
- 2D sprites with skeletal/cutout animation (supported in Godot) to keep the art workload manageable.

---

## 10. Meta-Progression [Proposal]

- Unlock new characters by completing runs.
- Unlock new cards into the reward pool over time.
- Difficulty levels unlocked after winning (similar to Ascension levels in Slay the Spire).

---

## 11. Monetization [Proposal]

Undecided. Options to consider:
- Premium (one-time purchase)
- Free with a one-time "unlock full game" purchase
- Free with cosmetic purchases only (avoid pay-to-win)

---

## Open Questions

1. **How do cards and towers relate?** Are towers only placed by cards, or bought
   with an in-game currency while cards provide upgrades and effects?
2. **Can cards be played during a wave**, or only in the build phase?
3. Is there an in-run currency besides card energy (for example, coins from defeated veggies)?
4. How many waves per run, and is there a branching map between fights (like Slay the Spire)?
5. Can towers be moved or sold?
6. Monetization model?

---

## MVP / First Prototype Scope [Proposal]

The smallest version that tests whether the core idea is fun:
- 1 map, 1 character
- 3 tower types, 4 enemy types
- About 15 cards
- 10 waves with simple semi-random generation
- Placeholder art

Next steps after the prototype: playtest, tune the card and wave balance, then add the
second character to check that characters feel different.
