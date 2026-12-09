# Soul Guide: Engineering Guidelines for Agents

These rules apply to every task in this project. They add to the workspace coding standards,
which stay mandatory (read the requirements twice, comment every function, review before
running, report with evidence).

## 0. Sources of truth

| Topic | Document | Authority |
| --- | --- | --- |
| Mechanics and numbers | `gameplay-report.en.md` | Values marked *report* in the plan. Do not change them without the user's approval. |
| Art direction | `visual_style_guide.md` | Palette, shape language, rendering, motion tone. |
| Architecture and phases | `docs/development_plan.md` | Target folder layout, phase scope, acceptance checks. |
| Behaviour and tuning reference | `../../hks/` (greybox) | Read for logic and values. Port into this structure; never copy its files wholesale. |
| Extra protagonist lore | `../../彼岸医者/art/视觉设计说明.md` | Pot = unfinished Meng Po soup, cinnabar thread = unresolved attachment. |

Decided by the user (2026-12-03): attacks are reskinned with the carried props (lantern pole, copper
pot, cinnabar thread). Spell casts use the held objects (Shield, reused for Single Shot). Card IDs and
numbers stay as in the report. See `docs/soul_guide_rig_and_actions.md`.

The project is under version control. Before rewriting a `.tscn`, `.tres` or script
by more than a small local edit, copy the original to `../soul_guide_backup/<path>`
(outside the project, so Godot doesn't import duplicate UIDs) and mention the backup in the report.

## 1. Coding standards (GDScript, Godot 4.7.2)

### 1.1 Layout and naming
- Follow the target tree in `docs/development_plan.md` §3: `scripts/<system>/`, `scenes/<system>/`,
  data as `.tres` Resources under `data/`, autoloads under `autoload/`.
- Files and nodes: `snake_case.gd`, `snake_case.tscn`, node names `PascalCase`.
  Add `class_name` (PascalCase) for any script another script or test refers to.
- Constants `UPPER_SNAKE_CASE`, private members and helpers prefixed with `_`.

### 1.2 Code style
- Static typing everywhere: typed parameters, return types (`-> void` included), typed
  members. Use `:=` only when the type is obvious from the right-hand side.
- Tunables are `@export` with a `##` doc comment that states the **unit**
  (m, m/s, s, rad, px) and what higher values do. See `player_controller.gd`.
- Function comments use the existing `##` format directly above the function:
  summary line, then `Args:`, `Returns:`, `Side effects:` as applicable.
- Explain non-obvious members and locals with `# name: meaning (unit, range)` blocks,
  as in `soul_guide_visual.gd`. Don't comment self-explanatory lines.
- Put rules that can be tested without a scene in `RefCounted` classes or `static func`s
  (pattern: `BurstAbility`, `PlayerController.compute_move_direction`). Nodes only wire
  input, physics and visuals to that logic.
- Systems communicate through signals (later the `Events` autoload), not by reaching into
  each other's node paths.
- Use `get_node_or_null` plus a clear error when a path is optional; use `@onready var x = $Path`
  only for paths the scene guarantees.
- Frame-rate independence: scale every rate by `delta`; use exponential smoothing
  (`1 - exp(-rate * delta)`) instead of a fixed `lerp` weight in new code.

### 1.3 Files the agent must treat with care
- Never edit `.godot/` or delete `*.uid` files. Keep the `uid=` and `id=` values in `.tscn`/`.tres`
  when editing them by hand; give new sub-resources unique ids.
- `project.godot`: edit only the sections the task needs (e.g. a new `[input]` action) and keep
  the existing actions intact.
- Prefer adding a new `.tres` over changing a shared material that other assets use.

### 1.4 Verification commands
Run commands from the project root and set `GODOT` to the Godot 4.7.2 executable.

| Check | Command | Pass condition |
| --- | --- | --- |
| Parse one script | `$GODOT --headless --path . --check-only --script res://<file>.gd` | No `SCRIPT ERROR` / `Parse Error` in output |
| Unit tests | `$GODOT --headless --path . --script res://tests/run_tests.gd` | Last line `TESTS PASSED (0 failure(s))`, exit 0 |
| Visual capture | `$GODOT --path . --script res://tools/capture_screenshot.gd -- res://scenes/main.tscn /tmp/shot.png [frames=N] [hold=move_right]` | PNG written; then open and inspect it |

- Add tests to `tests/run_tests.gd` as a `_test_<topic>()` group using `_check()`, and call it from
  `_initialize()`. Every new rule from the report gets at least one check, including edge cases.
- Read the full output, including warnings. A capture that saved is not a capture that looks
  right: view the PNG before claiming a visual result.
- The capture tool needs a window (not headless). If it cannot run, say so in the report.

## 2. Character behaviour changes

Covers the player controller, the burst, card actions, enemies and procedural or skeletal motion.

### 2.1 Ownership boundaries
- `PlayerController` (`scripts/player/player_controller.gd`) owns velocity, collision, facing and
  input. It is the only code that moves the character body.
- `SoulGuideVisual` (`scripts/characters/soul_guide_visual.gd`) owns presentation only. It receives
  `set_motion_state(world_velocity, walk_speed, airborne)` and never changes the body's position
  or physics. Once the skeletal model exists, it keeps secondary motion only (lantern, hood tail,
  wrap flap, pot cord); main poses come from animation clips.
- Card actions aim with `get_action_direction()`: current input, else last facing. A roll locks its
  direction, and an attack inserted into the roll uses that locked direction.
- Basic movement, jump and Q burst must keep working without the deck. A card system change that
  can block basic movement is a bug, except during actions the report defines as locked.

### 2.2 Changing numbers
- Report values (costs, damage, timings, distances, burst 1.8x / 3 s / 8 s, energy 10 max and 2/s,
  shield 10 with 1 per 0.2 s decay, pressure meter rules) are fixed unless the user approves a change.
  When a change is approved, update the test and note the old and new value in the report.
- Feel values that the report doesn't specify (acceleration, gravity, turn speed, bob, lean, pendulum
  stiffness) may be tuned. State the old value, the new value and the reason.
- Card values go in `CardData` resources, never as literals inside action scripts.

### 2.3 Actions and state
- Implement actions as states in the action state machine (plan §3, Phase 2). Locking, cancelling
  and chaining are transition rules in one place, not booleans spread across scripts.
- Chaining rules from the report, each needing its own test: Punch → Roll; a movement card cancels
  Charged Heavy Strike; an attack can follow Short Blink immediately; at most one attack per roll;
  Jet Jump and Aerial Slash once each per airborne period, reset on landing.
- A failed card play (no energy, action locked) spends no energy and discards nothing.
- Timings must match the report within one physics tick (1/60 s at the default 60 Hz). Drive
  durations from physics `delta`, not from animation length or wall-clock time.
- Enemy attacks follow wind-up → active → recovery. Every attack must be avoidable with Roll, and
  recovery must leave a punishable window.

### 2.4 Motion tone
- Weighted, deliberate motion with small pauses. No rubbery squash-and-stretch, no constant
  exaggerated motion. Stillness is allowed and expected.
- Keep amplitudes readable at game zoom. Rough current scale: bob 0.03 m, lean 8°, lantern swing
  clamped at 0.6 rad. Larger values need a capture showing they still read as calm.
- Jumps must stay readable through the contact shadow; don't remove or hide it during new airborne states.

### 2.5 Verification for behaviour changes
1. Unit tests for every rule and timing touched (headless).
2. Regression: the full `run_tests.gd` suite passes.
3. A capture of `scenes/main.tscn` with `hold=<action>` when the change affects visible motion,
   inspected before reporting.

## 3. Modeling and assets

### 3.1 Character model conventions
- Units are metres. Origin at the feet (ground contact point). The model faces **−Z**.
- Protagonist about 2.4–2.5 heads tall. Other spirits 2–3 heads, told apart by headwear, garment
  outline and carried object, never by colour alone.
- Readability order from the game camera: head-and-shoulder silhouette > lantern and copper pot >
  cinnabar thread. Merge thin cords and folds into larger shapes if they turn to noise at game zoom.
- Asymmetric hood/shoulder wrap. Rounded, slightly irregular forms over perfect primitives.

### 3.2 Node paths that code and tests depend on
`scenes/characters/soul_guide_rigged.tscn` (the skeletal model) must keep `Rig/Armature/Skeleton3D`
(bones listed in `docs/soul_guide_rig_and_actions.md` §2), `Rig/AnimationPlayer`, `Rig/AnimationTree`,
`Rig/Armature/Skeleton3D/SecondaryMotion` and `Rig/Armature/Skeleton3D/LanternAttach/LanternLight`,
plus the mesh nodes `Thread`, `Pot`, `Lantern` and `Hood` under the skeleton. These are used by
`soul_guide_visual.gd` and `tests/soul_guide_rig_tests.gd`. Rename bones or clips only together with
`SoulGuideClipLibrary`, the Blender scripts and the tests.

### 3.3 Blender pipeline (Phase 2 onward)
- Blender: `/Applications/Blender.app/Contents/MacOS/Blender` (not on PATH; use `--background --python <script>` for scripted work).
- Separate meshes for body, hood, shoulder wrap, arms, lantern, pot and thread, as the plan specifies.
- Base skeleton: pelvis, spine, head, upper/lower arms, legs, feet, plus a few helper bones for hood
  edge, wrap, hem, pot cord and lantern tassel. Leave edge loops at shoulders, elbows, wrists, knees
  and hem transitions.
- First clip set: idle, walk, roll, punch, kick, dash, dive; the full Phase 2 set is in `docs/soul_guide_rig_and_actions.md` §5. Clip names in `snake_case`.
- Export glTF 2.0 (`.glb`) into `assets/models/<name>/` with +Y up, scale 1.0, origin at the feet.
  (This format choice is the agents' default; the plan doesn't fix one.) Keep the `.blend` source
  next to it so it can be re-exported.
- After import, replace imported materials with the project materials (§3.4). Don't ship Blender
  Principled materials.
- Low-to-mid poly with broad planes. No high-frequency normal maps or baked paper grain; grain
  comes from the shader.

### 3.4 Materials and shaders
- Solid surfaces use `shaders/paper_toon.gdshader` through a `materials/*.tres`, with an outline
  from `materials/outline/` as `next_pass` where the asset needs one. Water, mist and contact
  shadows use their dedicated shaders (`river_water`, `mist_card`, `contact_shadow`). No
  `StandardMaterial3D` on visible assets.
- Palette only: Night Ink Brown `#332723`, Aged Paper Gray `#E8DDC7`, Cinnabar `#C85E46`,
  Wick Gold `#E5AA61`, Celadon `#82958A`, Dusk Smoke Violet `#81717A`, and tints between them.
  No pure black, no global cold blue, no uniform orange.
- Cinnabar stays rare: wrist knot, gateway thread, damage moments, rare or upgraded cards.
  No large red areas.
- Outline widths: characters 2.6 px, props 1.4–1.6 px, none on floors, distant shapes or foreground
  silhouettes. Keep `grain_strength` below 0.1. Specular stays disabled.
- Keep `wobble_amount` and `wobble_frequency` equal on a surface material and its outline, or the
  outline separates from the mesh. Current pairs: character wobble 0.012 / 4.0 with
  `outline_character`, prop wobble 0.03 / 0.9 with `outline_prop`, and unwobbled (0.0 / 1.0)
  materials with the `*_flat` outlines.

### 3.5 Environment and props
- Module grid: 4 m wall segment and 2 m lantern post. New props fit that grid.
- Anything taller than about 1.8 m on the south side of a walkable area hides the player from this
  camera. Use low parapets on south edges and keep roofs over the back half of buildings only
  (see `scenes/props/shrine.tscn`).
- Distant forms lose contrast and detail. Mist and particles stay sparse.
- Originality: no character silhouettes, masks, creatures, weapons or motifs recognisable from the
  reference games (Hollow Knight, Soul Knight). They are mood and camera references only.

### 3.6 Verification for model and material changes
1. Capture `scenes/debug/character_lineup.tscn` (eight facings at the game camera angle) and check
   that the silhouette, lantern, pot and knot read from every facing.
2. Capture `scenes/main.tscn` at game zoom, idle and with `hold=move_right`. Check outlines, toon
   bands, cinnabar usage and occlusion.
3. Run `run_tests.gd`; the model-path checks in `_test_player_scene_loads` must still pass.
4. Close-up renders alone are not acceptance evidence.

### 3.7 Card artwork
Card art is generated by `tools/card_art/` and rasterised by `tools/render_svg.gd`. See
`assets/cards/README.md` for the commands and text anchors. Change the generator, not the PNGs,
and check the result in `scenes/debug/card_gallery.tscn` at hand size.

## 4. Reporting

Use the delivery list from `coding_standards.md` §6. Also state which report values were touched
(if any), which captures were taken and what was seen in them, any backups made under
`../soul_guide_backup/`, and which checks were not run and why.
