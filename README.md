# Wrong Way Up

Climb a massive slide together. Online co-op climbing game (1–4 players) in the spirit of
PEAK, built in Godot 4.7.2.

- Design: [`docs/design.md`](docs/design.md)
- Dev log: [`docs/dev-log.md`](docs/dev-log.md)

## Play the prototype
Open the folder in Godot 4.7.2 and press Play, or run `godot` in this folder. The menu has
**Play solo**, **Host on Steam (friends)** + **Invite Steam friends**, and **Host LAN / IP** /
**Join IP** (UDP port 24690). The host picks the map and seed (blank = daily).

| Control | |
|---|---|
| Mouse / WASD | look / move |
| Shift | scramble (faster uphill, burns grip) |
| Space | jump; pull up when hanging |
| Hold E or right mouse | grab ridges, ledge lips and teammates; catch yourself or a teammate mid-slide; on a ledge, haul up a teammate below |
| Q | brace: a teammate can jump off you |
| F | dive up the slope |
| C / Ctrl | slide down on purpose (let go to brake) |
| Esc | free the mouse / pause panel |

Steam needs the Steam client running (test app ID 480 for now). Skip the menu and climb solo:
`godot -- --map=frozen_flume --seed=42`

## Tests
```
godot --headless -- --maptest
godot --headless -- --selftest
godot --headless -- --nettest-host     # and at the same time:
godot --headless -- --nettest-join=127.0.0.1
```
