# Models built in code (Blender)

Same pipeline as Exhibit A and Ferrymen: every model is a Python build script run by Blender
in the background, so models are reviewable text, rebuildable and tweakable by the AI.

- `kit.py`: the shared kit (from Exhibit A): parts with UVs (box, cylinder, lathe, tube, loft,
  torus, plates, decals), materials, merging with `finish()`, GLB `export()`, `preview()` renders,
  and `run(builders, out_dir)` to build models named on the command line.
- `textures.py`: procedural textures in numpy (noise, wood, painted steel, stamps). Stamp text
  uses macOS system fonts.

Axes: Blender is Z-up; the exporter converts to Godot's Y-up. A Godot size (x, y, z) is (x, z, y)
here, and Godot's +Z is Blender's -Y.

Run a build script (none yet; they come with the art pass, build order step 8):
```
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
  --python tools/blender/build_<thing>.py -- [names] [--preview /tmp/previews]
```

Planned scripts: `build_slide.py` (ramp, ledge, camp, ridge, lip, wall kit pieces per map
theme), `build_props.py` (inflatables, sprinklers, items), `build_climber.py` (the character).
