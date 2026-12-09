# Soul Guide: Development Plan

Sources: `gameplay-report.en.md` (mechanics) and `visual_style_guide.md` (Paper Theatre art direction).
Engine: Godot 4.7.2, Forward+, GDScript. Values marked *report* come straight from the gameplay report.

## 1. How the two documents fit together

| Gameplay report | Paper Theatre translation |
| --- | --- |
| Real-time 3D action, camera-relative WASD, jumping | 3D world seen through a fixed orthographic camera, pitched 50°. Jumps are read through the contact shadow. |
| Cards drive actions | Cards are drawn as paper talismans: aged paper with ink type, and a cinnabar mark only on rare or upgraded cards. |
| Enemy telegraphs (wind-up, ranged warning) | Telegraphs use ink-brown ground decals plus a wick-gold edge. Cinnabar is used only for the moment damage lands. |
| Facilities (shop, supply, health, card) | Talisman stall (shop), offering box (supply), shrine with soup bowl (health), lantern altar (card). |
| Exploration-pressure meter → Boss | Mist thickens and lanterns dim as the meter rises, so the pressure shows in the scene as well as on the HUD. |
| Floors 1–3 | Riverside ferry town → misty market / bridges → the far shore. |

**Open question for you:** the report uses punches and kicks. The protagonist carries a lantern, a copper pot and a cinnabar thread. Should the attack names and animations be reskinned (lantern swing, thread lash, pot strike), or should they stay as unarmed martial arts? The plan assumes the **card IDs and numbers stay as in the report** and only the presentation changes.

## 2. What exists now (Phase 0, done)

- `scenes/characters/soul_guide_model.tscn`: the protagonist. About 2.4 heads tall, with an asymmetric hood and tail, a shoulder wrap and flap, an aged-paper robe, a paper lantern on a pole (with a real light), a copper pot at the hip and a cinnabar wrist knot. The model faces −Z and its origin is at the feet.
- `scripts/characters/soul_guide_visual.gd`: procedural secondary motion (breathing, walk bob, lean, lantern pendulum, cloth follow).
- `scenes/player/player.tscn` + `player_controller.gd` + `burst_ability.gd`: camera-relative movement, Space jump, Q burst (1.8x for 3 s, 8 s cooldown, *report*), a contact shadow, and `get_action_direction()` for the card system.
- `scenes/levels/ferry_shrine_courtyard.tscn`: one handcrafted encounter room. It has a shrine (health facility placeholder), a talisman stall (shop placeholder), a gateway with a cinnabar thread, lantern posts, stone lanterns, porcelain jars, banners, a riverbank, a pier, a ferry, distant silhouettes and mist cards.
- `scenes/props/*.tscn`: modular props built from the room's measurements.
- Shaders: `paper_toon` (3 toon bands, warm ambient shadows, rim, hand-made vertex wobble, paper grain), `ink_outline` (screen-space-stable inverted hull), `river_water`, `mist_card`, `contact_shadow`, `paper_overlay`.
- `scenes/debug/character_lineup.tscn`: eight facings of the protagonist at the game camera angle, for silhouette checks.
- `tests/run_tests.gd`: headless unit tests. `tools/capture_screenshot.gd`: renders a scene to PNG for visual review.

## 3. Target architecture

```
autoload/
  GameState      run seed, floor index, credits, upgrades, pressure meter
  Events         signal bus (card_played, damage_dealt, encounter_cleared, ...)
data/            Resources (.tres), no logic
  cards/*.tres   CardData: id, name, category, cost, damage, radius, timings, flags
  upgrades/*.tres, enemies/*.tres, floors/*.tres
scripts/
  cards/  deck.gd (draw/discard/hand slots), energy.gd, card_executor.gd
  actions/ action_state_machine.gd + one script per action (roll, dash_punch, ...)
  combat/ hitbox.gd, hurtbox.gd, health.gd, shield.gd, telegraph.gd
  enemies/ enemy_base.gd, heavy_melee.gd, fast_melee.gd, sniper.gd, boss_*.gd
  world/  map_generator.gd, room.gd, facility.gd, pressure_meter.gd
  ui/     hand_view.gd, energy_bar.gd, reward_panel.gd, shop_panel.gd
```

Rules: card data lives in Resources so it can be tuned without code changes. Actions are states, so locking, cancelling and chaining are state-transition rules instead of scattered flags. Systems talk through signals, which keeps the deck testable without a scene.

`../hks/` already has a greybox of this design (`deck.gd`, `card_catalog.gd`, `player.gd`, `enemy.gd`, `shop_system.gd`, ...). Treat it as a **behaviour reference and a source of tuning values**. Port its logic into the structure above rather than copying files, because `player.gd` there is about 1,400 lines and mixes concerns.

## 4. Phases

Each phase ends playable and has acceptance checks. Unit tests go in `tests/`, and visual checks use `tools/capture_screenshot.gd`.

### Phase 1: Deck, energy and hand (core loop without combat)
- `CardData` resources for all 13 report actions plus Cursor Blink (new card, 3 energy).
- Deck: 11-card starting deck (3 Punch, 3 Shield, 2 Roll, 1 Dash Punch, 1 Spinning Kick, 1 Cursor Blink), 4 visible slots, 1 s refill per slot, and reshuffle of the discard pile only when a draw needs it.
- Energy: max 10, regenerating 2/s. A failed play spends nothing and discards nothing.
- Input: keys 1–9 and clicking a hand card.
- Hand UI as paper talismans (aged paper on ink brown, wick-gold focus, cost in ink).
- **Accept:** unit tests for draw/discard/reshuffle invariants (cards never duplicated or lost) and for energy edge cases. Hand UI readable at 1600×900.

### Phase 2: Action state machine and the 14 actions
- States: Idle/Move, Locked (e.g. Spinning Kick, 0.8 s), Roll (4.1 m over 0.44 s, one attack insert), Blink (3.5 m, collision-limited), Airborne (Jet Jump and Aerial Slash once per airborne period), Charge (cancellable by movement cards), Dive.
- Direction rule: current input, else the last facing direction. A roll locks its direction for any attack inserted into it.
- Hitboxes, damage and the shield stack (10 points, decaying 1 per 0.2 s).
- First skeletal pass: rebuild the model in Blender (`/Applications/Blender.app`) from the greybox proportions. Use separate meshes for body, hood, wrap, arms, lantern, pot and thread, and an origin at the feet. Rig and add idle, walk, roll, punch, kick, dash and dive clips. Keep `soul_guide_visual.gd` for secondary motion only.
- **Accept:** a test per chaining rule (punch→roll, movement cancels charge, blink→attack, one attack per roll, airborne limits). Action timings match the report within one frame.

### Phase 3: Enemies and telegraphs
- Slow heavy melee (long wind-up), fast melee (pursuit), concealed stationary sniper (ranged warning line, blocked by walls).
- Each enemy design must be readable without color: a distinct headwear, garment outline and carried object.
- Telegraphs as ground decals with a clear wind-up → active → recovery sequence.
- **Accept:** every enemy attack can be avoided with Roll, and the recovery window can be punished.

### Phase 4: Tutorial room
- Five steps from the report: move → jump → play any card → read a wind-up and roll → counter during recovery. Build it from the courtyard props.
- **Accept:** a first-time player finishes it without outside instruction.

### Phase 5: Map generation, facilities, rewards, pressure
- Room-graph generator using handmade room templates (like the courtyard) linked by paths. Map sizes and encounter counts per floor follow the report: 100 m / 8, 160 m / 10, 180 m / 12.
- Facilities with E to interact: shop, one-time supply, health, card restore + credits.
- Encounter reward: choose one of 2 cards, take an upgrade, or skip. Up to 5 upgrades. Hand size from 4 up to 9.
- Pressure meter: +1/s while moving, +1 per 3 s while still, paused in encounters and locked actions, +10 per facility use. At 100 the Boss fight starts. During the Boss fight the meter drains 1/s and stops at 0 with no loss.
- **Accept:** unit tests for the meter rules. A seeded map is reproducible.

### Phase 6: Bosses and floor progression
- One Boss per floor. Enemy durability and damage scale per floor. Defeating the Floor 3 Boss ends the run.
- Entering a new floor resets the character and deck, as the report describes.
- **Accept:** a full run is completable, and run end returns to the title screen.

### Phase 7: Art production and polish
- Replace greybox props with Blender models that follow the same module sizes. The 4 m wall and 2 m lantern post set the module grid.
- Second and third environment palettes (market, far shore) using the same six colors in different proportions.
- Audio, hit feedback (short hit-stop, ink splash), and settings.
- Run a playtest round and tune balance. The report notes that balance has not been validated yet.

### Not planned (report scope)
A persistent build carried across floors and a save system. Both are listed as not implemented. Add them only if you decide to.

## 5. Visual rules to keep while building
- Cinnabar stays rare: the wrist knot, the gateway thread, damage moments and rare cards. No large red areas. The stall awning was changed to paper for this reason.
- Anything taller than about 1.8 m on the south side of a walkable area will hide the player from this camera. Use low parapets on south edges, and keep roofs over the back half of buildings only (see `shrine.tscn`).
- Outline widths: 2.6 px for characters, 1.4–1.6 px for props, none on floors, distant shapes or foreground silhouettes.
- Check every new asset in `character_lineup.tscn` or a capture at game zoom, not only in close-up.

## 6. Known look-dev issues to revisit
- Lantern light pools show visible toon rings on the floor. Consider a separate, softer band setting for the floor material.
- Robes clip toward white where several lights overlap (seen in the lineup scene).
- The river's warm glints read as vertical streaks; they could be shorter and sparser.
