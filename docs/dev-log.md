# Wrong Way Up — dev log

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
