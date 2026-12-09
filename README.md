# Soul Guide

Soul Guide is a real-time 3D action-card roguelite prototype built with Godot 4.7.2. It uses a warm Paper Theatre art style, a card-driven combat system, and emotion-themed ghost enemies.

## Run the game

1. Open this folder in Godot 4.7.2.
2. Import the project assets if Godot prompts you to do so.
3. Run the project or open `scenes/main.tscn`.

## Controls

- Move: `W` / `A` / `S` / `D` or the arrow keys
- Jump: `Space`
- Burst: `Q`
- Play a card: click a card or press its hand slot key (`1`–`9`)
- Ground-target cards: click the card, then click a position in the scene; press `Esc` or right-click to cancel

## Checks

Run the headless test suite from the project root:

```sh
godot --headless --path . --script res://tests/run_tests.gd
```

The project targets Godot 4.7.2. The Blender source for the protagonist and emotion ghosts is under `assets/models/`; editable card art and enemy concept art are under `assets/cards/src/` and `assets/enemies/concepts/`.

See [the gameplay report](gameplay-report.en.md), [the visual style guide](visual_style_guide.md), and [the development plan](docs/development_plan.md) for project details.
