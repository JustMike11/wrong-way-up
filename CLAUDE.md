# Wrong Way Up

Co-op climb up a massive slide (Godot 4.7.2, Jolt, GDScript, Steam later).

**Read `docs/design.md` at the start of every session.** Add a dated entry to
`docs/dev-log.md` after each working step.

## Rules
- One feature per session. Keep the game runnable after every step; commit after each working step.
- Build in code / plain-text scenes so changes stay reviewable.
- Never hard-code one map: gameplay reads from the `MapDef`. New maps go in
  `scripts/maps/defs/` and are registered in `scripts/maps/maps.gd`.
- Shared surface rules live in `scripts/maps/surfaces.gd`.

## Run & test
```
godot                                   # play (daily seed, The Big Slide)
godot -- --map=frozen_flume --seed=42   # pick a map / seed
godot --headless -- --maptest           # builds every map with 5 seeds, checks the course
godot --headless -- --selftest          # scripted grip / slide / camp checks
```
Run both tests after gameplay changes. They print PASS/FAIL and exit 0/1.
