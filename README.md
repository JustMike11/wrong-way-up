# Wrong Way Up

Climb a massive slide together. Online co-op climbing game (1–4 players) in the spirit of
PEAK, built in Godot 4.7.2.

- Design: [`docs/design.md`](docs/design.md)
- Dev log: [`docs/dev-log.md`](docs/dev-log.md)

## Play the prototype
Open the folder in Godot 4.7.2 and press Play, or run `godot` in this folder.
Click to look around, WASD to move, Space to jump, Esc to free the mouse.

Pick a map or seed: `godot -- --map=frozen_flume --seed=42`

## Tests
```
godot --headless -- --maptest
godot --headless -- --selftest
```
