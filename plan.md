# Implementation Plan: MVP Prototype

Goal: build the MVP prototype described in [notes.md](notes.md): 1 map, 1 character,
3 towers, 4 enemies, about 15 cards and 10 waves, with placeholder art.

Each task lists the tasks it depends on in parentheses.

**Status markers:** `[ ]` to do · `[~]` in progress · `[?]` awaiting sign-off · `[x]` done.
See [ORCHESTRATOR.md](ORCHESTRATOR.md) for how tasks move between states.

**Assumptions for open questions** (revisit if any decision changes):
- Towers are placed by playing tower cards.
- Cards are played only during the build phase, not during waves.
- Cards cost Sugar, which refills each round, and there is no other currency. Each round gives 3 Sugar and cards cost 0–3 (decided with T28). Unspent Sugar is lost at the next refill: no carry-over (decided with T31).
- Towers can't be moved or sold.
- Exhausted cards are gone for the rest of the run, not just the current wave (decided with T30).
- Starter deck (decided with T36): 4 Jellybean Shooter, 1 Lollipop Catapult, 2 Sour Coating, 1 Fizzy Pop, 1 Sticky Syrup, 1 Candy Jar.

---

## Phase 0: Project setup
- [x] **T1** Create the Godot 4 project with folders (`scenes/`, `scripts/`, `data/`, `assets/`) and a `.gitignore`.
- [x] **T2** Configure display settings: landscape orientation (fixed, changed from sensor landscape in T3), a 1920×1080 base resolution, and stretch/aspect settings so it scales to different phones. (T1)
- [x] **T3** Set up the Android export (SDK, signing key, export preset) and run the empty project on a real phone. (T2)

## Phase 1: Map & grid
- [x] **T4** Grid model: width and height, a state for each cell (buildable / blocked / path), and conversion between grid and screen coordinates. (T1)
- [x] **T5** Map scene that draws a 16×9 grid with placeholder tiles. (T4)
- [x] **T6** Define the enemy path through the grid and mark path cells as unbuildable. (T5)
- [x] **T7** Camera fits the grid to the screen while respecting the notch/safe area. (T5)
- [x] **T8** Touch input: tapping a cell selects and highlights it. (T5)

## Phase 2: Enemies
- [x] **T9** Enemy data definition: health, speed, and how many lives it costs if it escapes. (T1)
- [x] **T10** Enemy scene: follows the path, takes damage, dies at 0 health. (T6, T9)
- [x] **T11** Health bar shown above enemies. (T10)
- [x] **T12** Lives system: an enemy reaching the end subtracts lives, and the game signals "game over" at 0. (T10)
- [x] **T13** Define Pea Pod, Carrot and Potato. (T9)
- [x] **T14** Onion: splits into smaller onions when defeated. (T10)

## Phase 3: Towers
- [x] **T15** Tower data definition: range, damage, fire rate, projectile type. (T1)
- [x] **T16** Tower placement: put a tower on a valid cell and reject path or occupied cells. (T4, T15)
- [x] **T17** Tower targeting: pick the enemy in range that is furthest along the path. (T10, T16)
- [x] **T18** Projectile: travels to its target and deals damage. (T17)
- [x] **T19** Jellybean Shooter (basic single-target tower). (T18)
- [x] **T20** Lollipop Catapult (area damage). (T18)
- [x] **T21** Slow effect on enemies, then the Cotton Candy Cloud tower that applies it. (T17)

## Phase 4: Waves
- [x] **T22** Wave data definition: groups of enemies, each with an enemy type, count and spawn interval. (T9)
- [x] **T23** Wave spawner: spawns a wave and signals when every enemy is dead or has escaped. (T10, T22)
- [x] **T24** Semi-random wave generator that uses a difficulty budget growing each wave. (T22)
- [x] **T25** Next-wave preview data: which enemy types are coming. (T24)

## Phase 5: Run flow
- [x] **T26** Run controller that cycles Build → Wave → Reward → Build; win after wave 10, lose at 0 lives. (T12, T23)
- [x] **T27** "Start Wave" button that ends the build phase. (T26)

## Phase 6: Cards
- [x] **T28** Card data definition: name, Sugar cost, type, rarity, effect. (T1)
- [x] **T29** Card effect system: each card declares its target (a cell, a tower, the next wave, or none) and applies its effect. (T28)
- [x] **T30** Deck logic: draw, discard and exhaust piles, shuffling, drawing 5 each build phase. (T28)
- [x] **T31** Sugar: refills each round and is spent to play cards. (T26)
- [x] **T32** Hand UI: cards along the screen edge; tap a card, then tap a target. (T8, T30)
- [x] **T33** Tower, upgrade and sabotage cards end to end (T29 already made all three effects work): save tower upgrades in placements, put a floor on stacked speed sabotage, and a card demo that plays them. (T29, T32)
- **T34** *(merged into T33)*
- **T35** *(merged into T33)*
- [x] **T36** Write about 15 card definitions. (T33)

## Phase 7: Rewards & character
- [x] **T37** Reward screen: offer 3 random cards and add the one picked to the deck. (T26, T36)
- [x] **T38** Character data definition: name, starter deck (10 cards), passive ability. (T36)
- [ ] **T39** First character with its passive ability. (T38)
- [ ] **T40** Character select screen, built to hold 3–5 characters but showing one for now. (T38)

## Phase 8: UI, persistence & polish
- [x] **T41** HUD showing lives, Sugar, wave number and the next-wave preview. (T25, T31)
- [ ] **T42** Screen flow: main menu → character select → run → win/lose screen → menu. (T26, T40)
- [x] **T43** Save the run after each round and resume it on relaunch. (T26, T30)
- [ ] **T44** Placeholder art: simple, distinct shapes and colors for candy and veggies. (T13, T19–T21)
- [ ] **T45** Debug tools: skip wave, add any card, 2× game speed. (T26)
- [x] **T48** Bigger tap targets on phones: the hand folds away when no card is selected so the map can use the full height, and taps snap to the nearest valid cell. (T32, T41)
- [x] **T49** Hand raised by default: it folds only while a card that targets a map cell or tower is selected, and rises again when that card is played or cancelled. (T48)

## Phase 9: Playtest
- [ ] **T46** Build to Android and play full runs. (all of the above)
- [ ] **T47** Balance pass: tune card costs, tower stats and the wave budget based on playtesting. (T46)

---

## After the MVP
To break into small tasks once the prototype has been playtested:
- More characters, towers, enemies and maps
- Boss waves
- Card rarity weighting and deck trimming
- Meta-progression
- Real art and animation
- Audio
- iOS and PC ports
- Monetization
