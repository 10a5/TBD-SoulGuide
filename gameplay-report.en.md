# Gameplay Report

## Overview

This is a real-time 3D action-card roguelite prototype. The player directly controls movement and jumping while playing cards from a randomized hand to make the character attack, evade, dash, leap, or defend. Cards determine which actions are available in the moment; the player controls their direction and timing in real time.

## Core Design: Cards Drive Character Actions

This is not a turn-based card battler. The battlefield keeps moving, and the player can reposition, observe enemies, and manage distance at any time. Tap cards resolve when selected. A ground-target card enters cursor mode and resolves when the player clicks a world point. Directional actions use current movement input or the character's last facing direction if there is no input. An attack played during a roll follows the roll's locked direction, turning an evade and counter into one continuous maneuver.

Each card is constrained by three systems:

1. **The hand limits the available actions.** The starting deck has 11 physical cards: 3 Punch cards, 3 Shield cards, 2 Roll cards, 1 Dash Punch, 1 Spinning Kick, and 1 Cursor Blink. Four cards are visible at a time. Slots are not fixed ability keys: a played card leaves the hand and is replaced by a random draw.
2. **Energy limits how frequently cards can be played.** The player starts with a maximum of 10 energy and regenerates 2 per second. Actions cost 1–5 energy. If the player lacks energy or an action is currently locked, the play fails without spending energy or discarding the card.
3. **Action windows shape the combos.** A card may reposition the character, interrupt a previous action, follow an attack, or temporarily lock the character into a move. The player chooses when to play based on enemy telegraphs, facing, distance, and the current hand.

Each successfully played physical card goes to the discard pile and leaves its slot empty. After one second, the slot draws a random card from the draw pile. When the draw pile runs out, the discard pile is shuffled back only when another card needs to be drawn; cards still in hand are kept. Rather than waiting for ability cooldowns, the player manages energy, tempo, and uncertainty about the next available action.

Basic movement, jumping, and the starting mobility ability work independently of the deck. WASD or the arrow keys move relative to the camera, Space jumps, and Q activates a burst-speed effect that lasts 3 seconds, increases movement speed by 1.8x, and has an 8-second cooldown. The player always retains basic control, while the deck provides stronger and more specialized actions.

## Action Cards

There are currently 14 actions. Existing values below reflect the current greybox implementation; Cursor Blink is a new 3-energy card.

| Category | Action | Cost | Character behavior and use |
| --- | --- | ---: | --- |
| Attack | Quick Punch | 1 | Fast close-range attack for 12 damage; useful as a low-cost follow-up or finisher |
| Attack | Punch | 2 | Strong forward punch for 25 damage; its legacy card ID is `slash`, but it currently uses a punching action |
| Attack | Spinning Kick | 2 | Deals 50 damage in a 2-meter radius after 0.8 seconds; card plays are locked for the action. It can be inserted during Roll, which completes its remaining locked-direction movement while the Kick timer continues. |
| Attack | Sweep | 2 | Low sweeping attack in front of the player for 22 damage, with a wider attack arc |
| Attack | Single Shot | 2 | Fires in a straight line in the facing direction for 18 damage, up to 10 meters; walls block the shot |
| Attack | Charged Heavy Strike | 3 | Deals 45 damage after about 0.2 seconds of charge; a movement card can cancel the charge |
| Defense | Generate Shield | 2 | Grants 10 points of separate shield; stacks, but decays by 1 point every 0.2 seconds |
| Movement | Roll | 3 | Moves about 4.1 meters in a locked direction over 0.44 seconds; avoids damage and can include one attack card |
| Movement | Short Blink | 3 | Moves up to 3.5 meters in the input direction; collision prevents passing through walls, and evasion comes from displacement rather than extra invulnerability |
| Movement | Cursor Blink | 3 | Select a ground point with a second click and teleport toward it; collision prevents passing through walls |
| Movement | Jet Jump | 2 | Boosts the character upward with a brief forward movement, creating an opening for aerial attacks |
| Hybrid | Dash Punch | 5 | Dashes in a locked direction; both the path and endpoint can hit for 45 damage |
| Hybrid | Aerial Slash | 4 | Jumps forward into an attack for 20 damage and can lead into Dive Slash |
| Hybrid | Dive Slash | 5 | Dives forward and deals 60 area damage on landing; when used on the ground, it begins with a short hop |

Card chaining creates action combinations without relying on a separate fixed combo list. Any action card can be played during Roll, using Roll's locked direction. At most one attack or hybrid card can be inserted per Roll; shield cards can still stack. Simple attacks keep Roll moving, while an action with its own movement or charge state takes over and finishes the Roll. Spinning Kick is the exception: its 0.8-second lock starts during Roll, the Roll completes its remaining movement, and further cards stay locked until the Kick resolves. A Punch can be followed by a Roll; a movement card can cancel Charged Heavy Strike; an attack can follow Short Blink immediately; and Jet Jump or Aerial Slash can carry the fight into the air before Dive Slash brings it back down. Jet Jump and Aerial Slash can each be used once per airborne period and become available again after landing.

## How a Fight Plays Out

The player first uses movement and the camera to read the enemy and terrain and choose an engagement distance. At close range, they watch for a wind-up or a ranged-shot warning, then look for an appropriate defensive or movement card in hand. After a successful evade, they attack during the enemy's recovery. If they need to disengage, Roll or Short Blink changes their position. Energy and card-refill timing constrain repeated use of expensive moves, while shields, low-cost attacks, and ordinary movement provide options between bursts.

The tutorial introduces this rhythm in five steps: move, jump, play any card, read the enemy's wind-up and roll, then counter during recovery. Encounters add distinct enemy archetypes: a slow heavy melee fighter, a fast melee fighter, and a concealed stationary sniper. They ask the player to handle long heavy-attack wind-ups, pursuit pressure, or ranged projectiles respectively.

## Exploration, Builds, and Floor Progression

Outside the tutorial, a run takes place across procedurally generated maps. The player explores, handles encounters, and presses E near interactable locations to use facilities. One facility type sells action cards and upgrades; another provides a one-time card or upgrade supply; a health facility restores health; and a card facility restores an action card and grants credits. Clearing an encounter grants credits and one randomized reward: choose one of two cards, take an upgrade, or skip the reward.

Reward cards enter the draw pile and increase the frequency of an action type. Upgrades strengthen the character or deck by adding a hand slot, increasing attack damage, reducing incoming damage, improving movement speed, increasing maximum energy, or improving energy regeneration. Up to five upgrades can be equipped. A hand-size upgrade increases the hand from four slots to a maximum of nine. Build choices therefore shape both which actions are more likely to appear and what the character is better at doing.

An exploration-pressure meter adds a pacing constraint. While exploring, movement adds 1 point per second and standing still adds 1 point every 3 seconds. The meter does not increase during active encounters or locked actions such as rolls, dashes, and dives. Using a health, supply, or shop facility adds 10 points. At 100, the player enters a Boss fight. During the fight, the meter falls by 1 point per second. It stops at zero, but the fight continues; reaching zero does not cause an automatic loss. The player weighs supply stops, encounter clears, and the pace of exploration against the pressure to advance.

There are currently three floors: Floor 1 has a 100-meter map and 8 encounters; Floor 2 has a 160-meter map and 10 encounters; Floor 3 has a 180-meter map and 12 encounters. Enemies and Bosses become more durable and deal more damage on later floors. Defeating each Boss advances the run to the next floor; Floor 3 is the current endpoint.

## Gameplay Identity and Current Scope

The main tension comes from three changing factors: **the hand determines the available actions, energy determines what the player can afford, and the live battle determines which action is appropriate.** Because ordinary movement is always available, a random hand never removes all player control. It does ask the player to adapt instead of repeating the same skill loop. The clearest expression of the design is to read an enemy's attack window, evade with a movement card, and fit an attack into that same sequence.

The current implementation is still a greybox prototype. The deck loop, action hit detection, enemy telegraphs, map exploration, facilities, rewards, and three-floor Boss progression are connected, but balance and combat enjoyment have not yet been validated through formal player testing. For now, floors mainly provide rising difficulty. Entering the next floor reinitializes the character and deck; a persistent build carried across all three floors and a save system are not implemented yet.
