# Wrong Way Up — dev log

## 2026-12-08 — Screenshots + sky

- `--shots=<dir>` (`scripts/tests/shots.gd`): solo run with two stand-in teammates, saves PNGs from fixed viewpoints (whole slide, bottom, a teammate hanging, first person hanging / climbing, a camp). Renders on a headless box with Xvfb + `--rendering-driver opengl3`.
- Sky: a sea of cloud below the slide (unshaded plane), sky-coloured ground and distance haze, so the slide stands in the sky.
- HUD: grab prompt moved to bottom centre, announcements top centre, team list top right.

## 2026-12-08 — 0.2: online + Steam (ported from Exhibit A)

- **From Exhibit A:** `addons/godotsteam` 4.23.2 (Mac + Windows libraries), `scripts/net/snapshot_buffer.gd` (as is), `scripts/net/net.gd` (adapted: co-op roster with colours instead of teams, max 4, host sets map + seed, late joiners turned away), the desync checker pattern, the two-process net test pattern, and the Blender kit (`tools/blender/kit.py`, `textures.py`).
- **Run** (`scripts/game/run.gd`): built from the host's config. One climber per roster entry (`P<peer>`), team list, clock. Host-authoritative progress: camp / summit requests are checked against the climber's newest position (retried for 1 s), then broadcast as `_ev_camp` / `_ev_summit`. Team camp = the lowest camp everyone has reached; it's where you respawn if you fall off. Run complete when everyone summits.
- **Climber sync:** owner simulates and sends 20 Hz state (pos, vel, yaw, look, flags, grip, teleport epoch); others play back through the SnapshotBuffer. Remote climbers get a coloured capsule body with goggles and a name tag. Players are on collision layer 2 and don't collide with each other yet.
- **Desync check:** hash of `Run.state_text()` every 2 s; two mismatches in a row = desync (warning + HUD).
- **Menu / lobby** (`scripts/ui/menu.gd`): name, map, seed, Play solo, Host on Steam, Host LAN, Join IP, roster, Invite Steam friends, Start. In-run pause panel (Esc): resume, back to lobby (host), leave.
- **Tests:** tests moved to `scripts/tests/`. Maptest and selftest pass on both maps. Net test passes 12/12 (lobby, run start, movement both ways 25 m / 94 m, client camp request, team camp, 5 hash checks with 0 desyncs, same state, forced desync caught).
- **Not yet:** Steam not tested in a real lobby (needs the Steam client; the code is Exhibit A's working path); player-player contact and co-op moves (build step 2); our own Steam app ID; Linux GodotSteam libraries.

## 2026-12-08 — 0.1: climbing feel

- **Grab lines:** `scripts/slide/grab_line.gd`. The builder puts one on every ridge and on the lip where a ramp meets a ledge, camp or the summit. Ridges no longer have collision: they're handholds, so slides carry on over them.
- **Grab (hold E / right mouse):** reach 1.5 m to lines above your feet; 1.8 m and lines just below you while sliding, diving or airborne (catching yourself). A catch costs grip per m/s of speed, and too little grip means it slips through your fingers.
- **Hanging:** drains 4 grip/s (more when wet). A/D shimmy, Space pulls up over the line (12 grip), C drops into a slide, releasing grab lets go. Zero grip = let go and slide, **exhausted** (no grabbing until grip is back to 15).
- **Scramble (Shift):** 1.6x uphill speed, 2.5x grip drain.
- **Dive (F):** lunge up the slope (~5 m), 15 grip, can catch a ridge mid-air.
- **Slide on purpose (C / Ctrl):** let go and slide down. Releasing it with grip left digs in and brakes (drains grip fast).
- **HUD:** state (HANGING / SLIDING / DIVING / SCRAMBLING / EXHAUSTED), grab prompt, controls.
- **Tests:** selftest adds grab, hang drain, shimmy, pull up, let go at zero grip, catch mid-slide, dive, slide + brake. All pass on both maps, seeds 42 / 7 / 3.
- **Tuning notes:** slides on gentle wet slopes are slow (~2 m/s after 0.75 s); revisit after playtesting.

## 2026-12-08 — 0.0: repo scaffold

- **Project:** Godot 4.7.2, Jolt physics, Forward+. Main scene `scenes/main.tscn`, everything else built in code.
- **Maps framework:**
  - `MapDef` (id, title, colours, sky, gravity, target length, zones) and `ZoneDef` (segments, slope range, width, surface weights, ridge chance, rest-ledge spacing, hazards).
  - `Maps` registry with a per-map daily seed. Two maps: **The Big Slide** (5 zones, launch) and **Frozen Flume** (3 zones, placeholder to prove the system).
  - `Surfaces`: shared slip and wetness rules for dry, pad, wet, ice, slime.
- **SlideBuilder:** any MapDef + seed → greybox course: splash pool, ramps with side walls and optional foothold ridges, rest ledges, a camp between zones, summit. Straight up +Z for now.
- **Player:** first-person CharacterBody3D. Grip drains on slopes (faster when wet or climbing), regenerates on flat ground. Zero grip or slime = slide back with momentum; long flat camps stop slides. Wetness lowers max grip.
- **Checkpoints:** camps set the respawn point; falling off the course returns you to the last camp. Summit trigger.
- **Tests:** `--maptest` (every map × 5 seeds) and `--selftest` (grip drain, slide, stop, regen, camp) both pass on both maps.
- **Not yet:** grabbing, co-op moves, hazards, items, networking.
- **Next:** climbing feel (step 1): grab ridges and edges, scramble, dive, tune the numbers.
