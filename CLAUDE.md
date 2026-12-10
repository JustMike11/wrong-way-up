# Wrong Way Up

Co-op climb up a massive slide (Godot 4.7.2, Jolt, GDScript, Steam via GodotSteam).

**Read `docs/design.md` at the start of every session.** Add a dated entry to
`docs/dev-log.md` after each working step.

## Rules
- One feature per session. Keep the game runnable after every step; commit after each working step.
- Build in code / plain-text scenes so changes stay reviewable.
- Never hard-code one map: gameplay reads from the `MapDef`. New maps go in
  `scripts/maps/defs/` and are registered in `scripts/maps/maps.gd`.
- Shared surface rules live in `scripts/maps/surfaces.gd`.
- Networking follows Exhibit A: each climber is simulated by its owner; only the host decides
  run state, via `request_*` → host check → `_ev_*` (reliable, call_local) events. Anything the
  host decides must be in `Run.state_text()` so the desync checker covers it.
- Models are built in code with Blender (`tools/blender/`), never hand-made binaries.
  Build + preview: `python3.11 tools/blender/build_park.py -- --preview /tmp/prev [names]`
  (or `build_slide.py` for things on the slide, `build_climber.py` for hands / limbs / body,
  `build_cosmetics.py` for outfits / hats / faces / armbands; whole figure in a look:
  `python3.11 tools/blender/preview_climber.py -- /tmp/prev banana_suit,crown,heart_shades,armbands`)
  (pip bpy 4.2 for python3.11). Look at the preview PNGs, fix the script, rebuild, then
  `godot --headless --import`. Blender skills live in `.agents/skills/`.

## Run & test
```
godot                                   # menu: solo, LAN / IP, Steam lobby
godot -- --map=frozen_flume --seed=42   # skip the menu, climb solo
godot --headless -- --maptest           # builds every map with 5 seeds, checks the course
godot --headless -- --selftest          # scripted grip / slide / camp checks
godot --headless -- --nettest-host      # network test: run this...
godot --headless -- --nettest-join=127.0.0.1   # ...and this at the same time
godot --headless -- --map=big_slide --seed=42 --stepprobe   # try every step solo
godot -- --map=big_slide --seed=42 --armshots=/tmp/arms     # first-person arm poses, ~1 min
godot -- --map=big_slide --seed=42 --hazardshots=/tmp/hz    # each moving hazard mid-action, ~1 min
godot -- --map=big_slide --seed=42 --messshots=/tmp/mess    # carry / throw / beach balls, ~1 min
godot -- --map=big_slide --seed=42 --courseshots=/tmp/course  # rollers and a route fork, ~1 min
godot -- --map=big_slide --seed=42 --lookshots=/tmp/looks    # silly looks line-up, hut, wardrobe, ~1 min
godot -- --shots=/tmp/shots                     # screenshot tour, ~10 min (needs a display; headless box:
  # xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --resolution 1600x900 -- --shots=DIR)
```
Send the user screenshots of visible progress as you build (`--shots`, add viewpoints to
`scripts/tests/shots.gd` for new features).
Run the tests after gameplay changes (net test too if it touches networking).
They print PASS/FAIL and exit 0/1. Headless logs GodotSteam "library not found" errors on
Linux (only Mac / Windows libraries are bundled); that's expected.
