# Soul Guide: Rig and Action Design

Scope: the protagonist's skeleton, mesh split, attachment points and the first clip set
(locomotion, attacks, roll, jumps, spell casts). Source of the build: `tools/blender/build_soul_guide.py`
(run it to regenerate `assets/models/soul_guide/soul_guide.blend` and `.glb`).

**Decision (user, 2026-12-03):** attacks are reskinned with the carried props. The lantern pole
swings and thrusts, the copper pot is swung on its cord, and the cinnabar thread lashes from the wrist.
"Casting a spell" uses the held objects (lantern raised, wrist knot drawn over the pot). It covers
Generate Shield, and the same cast is reused for the magical attack (Single Shot). Card IDs, costs,
damage and timings stay as in the report.

## 1. Model

Units are metres, origin at the feet, facing −Z in Godot (+Y in Blender). Height 1.21 m, about 2.4 heads.
Proportions are taken from the Phase 0 greybox (`../soul_guide_backup/scenes/characters/soul_guide_model.tscn`).

| Mesh | Contents | Material(s) |
| --- | --- | --- |
| `Body` | robe, hem fold, sash, legs, feet | `char_robe`, `char_ink` |
| `Head` | face, eyes | `char_face`, `char_ink` |
| `Hood` | hood shell, hood tail | `char_wrap` |
| `Wrap` | asymmetric shoulder wrap, flap | `char_wrap` |
| `ArmL`, `ArmR` | sleeves, hands | `char_robe`, `char_face` |
| `Lantern` | pole, caps, paper body, tassel | `char_wood`, `char_lantern`, `char_ink` |
| `Pot` | copper pot, lid, cord | `char_copper`, `char_ink` |
| `Thread` | wrist ring, knot, loose end | `char_cinnabar` |

Blender materials carry the project material names, so the import maps each one to `materials/<name>.tres`
(paper toon plus outline). Low-poly lathe shapes with a small seeded irregularity, smooth normals for the
inverted-hull outline, and no textures.

## 2. Skeleton

Every bone deforms. Helper bones (marked *) are driven by clips where an action needs them and by the
procedural secondary motion on top of every clip.

```
root (feet)
└ pelvis (0.40 m)
  ├ spine ─ chest ─ neck ─ head ─ hood_tail*, hood_edge*
  │                 ├ wrap_flap*
  │                 ├ upper_arm.R ─ lower_arm.R ─ hand.R ─ lantern_pole ─ lantern* ─ lantern_tassel*
  │                 └ upper_arm.L ─ lower_arm.L ─ hand.L
  │                                  └ thread*            (wrist knot loose end)
  ├ thigh.L/R ─ shin.L/R ─ foot.L/R
  ├ hem_front*, hem_back*, hem_L*, hem_R*
  └ pot_cord* ─ pot
```

- Weights: each source primitive lists the bones it may follow, and vertices take normalised
  inverse-distance weights from the two nearest of those bones. Rigid props (pole, pot, lantern body,
  face) follow exactly one bone.
- The robe follows pelvis, spine, thighs and the four hem helpers, so leg poses lift the hem.
- Edge rings sit at shoulders, elbows, wrists, knees and the hem transitions (lathe rings placed at joints).

### Godot scene `scenes/characters/soul_guide_rigged.tscn` (used by `player.tscn` and the lineup)

| Path under `SoulGuideModel` | Purpose |
| --- | --- |
| `Rig/Armature/Skeleton3D` | skeleton; its children are the skinned meshes (`Body`, `Hood`, `Lantern`, `Pot`, `Thread`, ...) |
| `Rig/AnimationPlayer` | imported clips (library only, never plays directly) |
| `Rig/AnimationTree` | layered playback, built by `soul_guide_visual.gd` |
| `Rig/Armature/Skeleton3D/SecondaryMotion` | `SoulGuideSecondaryMotion` modifier (lantern pendulum, cloth follow) |
| `Rig/Armature/Skeleton3D/LanternAttach/LanternLight` | warm omni light on bone `lantern` |

The Phase 0 greybox stays in `soul_guide_model.tscn`, now driven by `soul_guide_greybox_visual.gd`.

Import settings (`soul_guide.glb.import`): 60 fps sampling, loop on `idle`, `walk`, `jump_rise`,
`jump_fall`, `dive_fall`, and each Blender material mapped to `materials/<name>.tres`. The `.blend`
import is set to `skip`. Rebuild with `tools/blender/rebuild.sh`.

Key poses are authored as bone rotations in armature axes (`tools/blender/soul_guide_clips.py`).
The lantern pole is aimed directly with `_aim` (a direction in body axes), so its direction doesn't
depend on the arm chain. The pot follows the left hand in `pot_slam` through `_attach`.

## 3. Playback layers

```
locomotion (idle / walk / jump_rise / jump_fall, 0.15 s cross-fade)
  → full_a → full_b    full-body action, two one-shot slots for cross-fading
  → upper              chest, neck, head, arms, props only; plays over walking or a full-body action
```

- Full-body clips replace the whole pose (movement-owning actions and locks).
- Upper-body clips are for actions that don't take movement away. Walking continues under them, and
  an attack inserted into a roll plays over the roll.
- After a full-body action ends in gameplay, its remaining recovery frames fade out as soon as the
  player moves (0.12 s), so recovery never slides the feet.
- Shield cast during a full-body action plays on the upper layer and leaves the full-body clip running.
- Any action card may be played during Roll using its locked direction. Simple attacks and Shield play
  over Roll; cards with their own movement or charge state finish Roll and take over the action layer.
- Spinning Kick is timed independently when inserted into Roll: Roll keeps moving for 0.44 s, while
  Kick's 0.8 s lock continues and rejects further card plays.

## 4. Timing rule

Clips are authored at 60 fps, so one frame is one physics tick. Each clip has a **contact time**:
the moment its gameplay event happens (hit lands, roll ends, charge releases). When a card starts, the
clip plays at `speed = contact_s / gameplay_s`, where `gameplay_s` comes from the `CardData` field the
action uses. Retuned card values keep the pose in sync without re-authoring. Clips without a gameplay
duration play at 1.0. Gameplay itself never reads clip lengths.

## 5. Clip set

`len` and `contact` are in 60 fps frames. *Report* timings are the `CardData` values.

| Clip | Card (ID) | Layer | len | contact | Anchor (*report*) | Key poses |
| --- | --- | --- | ---: | ---: | --- | --- |
| `idle` | – | loco | 96 | – | loop | weight on left foot, slow breath in chest, lantern held low-forward |
| `walk` | – | loco | 36 | – | loop, speed × speed ratio | short gliding steps, 0.03 m bob, 8° lean, hem sway |
| `jump_rise` | Space | loco | 24 | – | loop hold | knees tucked, lantern lifted, hood tail trails |
| `jump_fall` | – | loco | 24 | – | loop hold | legs reach down, arms open slightly for balance |
| `land` | – | full | 14 | 2 | – | knee dip, short settle |
| `thread_flick` | Quick Punch (`punch`) | upper | 24 | 5 | `duration_s` 0.09 | left wrist snaps forward, thread whips out (cinnabar flash is the damage moment) |
| `pole_strike` | Punch (`slash`) | upper | 36 | 8 | `duration_s` 0.14 | pole raised back-right, diagonal chop to forward-left, hold, recover |
| `pole_sweep` | Sweep (`sweep`) | upper | 40 | 11 | `duration_s` 0.18 | chest coils right, low wide arc to the left, pole near the ground |
| `lantern_whirl` | Spinning Kick (`front_kick`) | full | 66 | 48 | `duration_s` 0.8 (locked) | crouch and coil, held pause, one full turn with pole level, hit at full extension |
| `pot_slam` | Charged Heavy Strike (`charged_slash`) | full | 40 | 12 | `duration_s` 0.2 (charge) | left hand takes the cord, pot swung overhead, slammed down in front, impact pause |
| `cast_bolt` | Single Shot (`shot`) | upper | 30 | 6 | – | cast pose with lantern thrust forward at chest height, knot hand beside it |
| `cast_ward` | Generate Shield (`shield`) | upper | 36 | 10 | – | lantern raised overhead, knot hand draws over the pot lid, held, released |
| `roll` | Roll (`roll`) | full | 27 | 27 | `duration_s` 0.44 | crouch, tucked forward roll around a 0.32 m pivot, rise in a low crouch |
| `blink` | Short Blink (`blink`) | full | 16 | 4 | – | folds around the lantern, released at the new spot |
| `pole_lunge` | Dash Punch (`dash_slash`) | full | 30 | 14 | `duration_s` 0.24 | low forward lean, pole levelled as a thrust, lantern streams behind |
| `jet_jump` | Jet Jump (`jet_jump`) | full | 24 | 10 | `duration_s` 0.16 | compressed take-off, stretch with lantern up, tuck |
| `aerial_arc` | Aerial Slash (`airborne_slash`) | full | 30 | 11 | `duration_s` 0.18 | legs tucked, pole brought overhead and down in front |
| `dive_hop` | Dive Slash (`dive_slash`), from ground | full | 10 | 10 | `startup_duration_s` 0.16 | short hop, pole raised back |
| `dive_fall` | Dive Slash, descending | full | 12 | – | loop until landing | pitched forward, pole aimed down-forward |
| `dive_land` | Dive Slash, landing | full | 36 | 0 | landing event | deep crouch, pole planted, held pause, rise |

Attacks fire their hit at the start of the action in the current state machine (`attack_requested` on
begin), so the immediate attacks start mid-swing and carry their weight in the follow-through and hold,
not in anticipation. The two locked or charged attacks (`lantern_whirl`, `pot_slam`) are the only ones
with a visible wind-up, and that wind-up is the punish window enemies and players can read.

Spinning Kick remains card-locked through its 0.8 s `CardData.duration_s`. When inserted during Roll,
its 0.8 s timer starts immediately while Roll retains its 0.44 s direction-locked movement. The Kick
hit resolves at the timer end, and the remaining time after Roll ends stays locked.

## 6. Secondary motion (procedural, on top of clips)

- `lantern`: damped pendulum driven by the acceleration of the pole tip in world space. It hangs plumb,
  so the lantern stays upright while the pole swings. Swing clamped at 0.6 rad. Stiffness 38, damping 5.5
  (unchanged from Phase 0).
- `hood_tail`, `wrap_flap`, `pot_cord`: follow the lantern swing at reduced strength (0.6, 0.5, 0.4).
  `lantern_tassel` rides on the lantern.
- Clips may key these bones (`pot_slam` swings the pot). The modifier adds its offset to the clip pose.

## 7. Not in this pass

- VFX (thread flash, lantern bolt, ward ring, landing ink splash) and audio. Contact times above are the hooks.
- Card display names and card art still say Punch / Kick. Renaming them is a separate change for the user to approve.
- Hit-stop and IK foot planting.
