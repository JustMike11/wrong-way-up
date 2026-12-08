# Wrong Way Up — dev log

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
