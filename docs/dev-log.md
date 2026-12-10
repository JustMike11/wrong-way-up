# Wrong Way Up — dev log

## 2026-12-08 — 0.4.1: smooth turns, clouds instead of pillars

- **Smooth turns:** each turn is one swept mesh (24 samples) instead of 10 rotated boxes, so curves are smooth instead of stepped. The bank eases in and out (sin curve) so turns meet straight ramps without a seam. Tube turns get vertical sides and a roof. Curved sides have inner and outer faces plus a rim, and white panels get a little self-glow so shaded sides don't go murky.
- **Collision on turns:** solid overlapping blocks per sample for the floor, barriers and tube roof. A thin triangle-mesh floor was tried first; blocks are the robust option for fast slides.
- **Pillars removed** (the long thin sticks into the clouds looked like scaffolding). The pool, rest ledges, camps and summit now sit on clusters of cloud puffs. Puffs use their own random stream, so dressing never changes the layout.
- **Platforms get invisible side barriers:** a fast slide coming off a turn onto a rest ledge was skating sideways off its edge.
- **Tests:** long-slide and camp tests now reset the checkpoint first (sliding 30 m below a checkpoint counts as falling off, by design). All 10 layouts pass, maptest passes, net test 15/15.

## 2026-12-08 — 0.4: route rework

- **SlideBuilder v2:** the course follows a heading that turns, built from pieces each zone picks by weight (`ZoneDef.pieces`):
  - **straight**: a ramp, maybe with foothold ridges.
  - **turn**: a banked curve of 10 pieces (60–110°), steering back once the route swings past 110° from the start; `spiral` zones always turn the same way (helter-skelter).
  - **step**: a run-up, then a sheer wall (`step_height`, 1.9–3.2 m) with a lip on top: jump and grab, boost, or get hauled. The lip pulls you forwards onto the top (`GrabLine.climb`).
  - **split**: fork ledge → a steep chute (slime / ice / wet, no holds) beside a ridged lane with a step in the middle → merge ledge.
- **Look:** ramps are U-shaped troughs with leaning sides; `tube` zones (the Flumes) get straight sides and a roof; support pillars drop into the clouds (skipped wherever another part of the route runs underneath). Platforms and triggers follow the heading.
- **Invisible upright barriers** along every ramp: a fast slide was riding up the leaning sides like a ramp and flying off at turns.
- **Big Slide zones** now: Kiddie Pool (turns, low steps), Sprinkler Fields (+ splits), Flumes (spiral tube), Slime Works (steps + slime-chute splits), Storm Summit (tall steps). Frozen Flume: ice chutes, banked glacier turns, tall steps at the peak. Average Big Slide: ~131 ramp pieces, 8 steps, 4 splits, 238 m.
- **Straight-line assumptions removed:** `downhill_at` uses the nearest ramp in 3D; haul puts you beside the hauler across the slope; ramps carry `right` and `kind`; `SlideBuilder.camp_lip(zone)`.
- **Tests:** maptest checks steps are climbable (≤ 3.4 m) and that the route never runs into itself (ramps > 25 m apart along the route, split lanes counted in parallel). Selftest adds "a long out-of-grip slide stays on the course" and faces climbers uphill wherever they're placed. 10 layouts × 27 checks pass; net test 15/15.
- **Screenshots:** whole route, bottom, banked turn, step with teammates, split, spiral tube, first person at a split, chain, boost prompt, camp.

## 2026-12-08 — 0.3: co-op moves

- **Grab a teammate / chains:** teammates are grab targets (reach 1.6 m to their legs, only above you, never someone hanging on you or sliding away). You hang 1.3 m down the slope from them and follow them wherever they go, so if the anchor slips the chain goes too. Each teammate on you drains 5 grip/s (40% of that on flat ground).
- **Climb over (Space while on a teammate):** 14 grip for you, 8 for them.
- **Brace (Q) + boost:** bracing climbers crouch and can't move (3 grip/s on a slope). Jumping within 1.5 m of one launches you 6.5 m/s up and 4 m/s up the slope; it costs them 12 grip.
- **Haul (E on a ledge):** pulls a teammate hanging below you (on the lip or on you, within 3 m) up beside you. 25 grip.
- **Catch a teammate:** holding grab (standing or hanging) while a teammate slides past within 2 m catches them; they hang on you and you hold them, so they don't drop even with no grip (and recover slowly). Costs you grip by their speed; too little and they drag you down.
- **Networking:** moves between climbers are messages to the other climber's owner (`Player._tell`: direct call if simulated here, else `rpc_id`), so every climber keeps one simulator. State packets now carry who you're hanging on (`holding_peer`).
- **Jumping on slopes fixed:** the "holding on" code was overwriting the jump on the next frame; jumps now get 0.15 s of airborne time.
- **Stand-in bodies** lie along the slope while hanging and crouch while bracing. HUD prompts: grab teammate, climb over, jump off, haul, "holding N teammates".
- **Tests:** selftest adds 7 co-op checks with a second climber in the same process (all pass, both maps, seeds 42 / 7 / 3 / 11). Net test adds 3 (client hangs on the lip and the host hauls them up across the network; client hangs on the host and the host feels the load): 15/15.
- **Screenshots:** `--shots` adds chain, boost, first-person boost prompt and haul.
- **Not yet:** carry / drag an exhausted teammate, rope throw (comes with items).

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

## 2026-12-08 — 0.5 Ferrymen water + Blender model pipeline
- Water rewritten in Ferrymen's style: scrolling stretched foam streaks + ripple normals
  (`scripts/slide/water.gdshader`), curved transparent waterfall sheets on wet steps
  (`waterfall.gdshader`), foam/ripple/caustic textures from `tools/water/make_water_textures.py`.
- Ferrymen's Blender kit (`tools/blender/kit.py`, `textures.py`) + the cc-blender skills in
  `.agents/skills/`. New `tools/blender/build_park.py` builds 9 props (duck, swim ring, beach ball,
  parasol, lounger, lifeguard chair, palm, flag pole, sign) → `assets/models/park/<name>/<name>.glb`.
  Workflow: build → Cycles preview render → look at it → fix the script → rebuild.
- `Dressing` loads the GLBs when present and falls back to primitives.
- Tests: maptest, selftest, net test all PASS.
- Known: spray particles still render greyish.

## 2026-12-09 — 0.6 Things on the slide, wider slides (step 5, first pass)
- Wider zones (Kiddie Pool 12 m, Sprinkler Fields 11, Slime Works 10, Storm Summit 9).
- New pieces: `wide` (flares out to 13–16 m, slippery, packed with features: pick a route)
  and `pinch` (narrows to ~4 m, steep, few holds). Swept with per-frame width; barriers follow
  the edge so the flare stays sealed.
- `scripts/slide/features.gd`: bump (inflatable roll, stops a slide, rest on top), grip island
  (pad: no drain, no slip), cargo net (rungs every 0.9 m), pool-noodle handles, side shelf
  (flat ledge in the wall with a lip). Scattered on plain (non-ridged) ramps by
  `ZoneDef.features` / `feature_every`; seeded rng so every peer builds the same course.
- Models: `tools/blender/build_slide.py` → bump, grip_mat, cargo_net, noodle_handle,
  float_towel in `assets/models/slide/`. Bump rebuilt as lathed bands after the first preview
  looked like a stack of coins.
- Selftest: grip island, bump stops a slide, shelf rest, grab a net rung. Shots 16–19.
- Tests: maptest, selftest, net test all PASS.
- Next: moving hazards (rolling rings, sprinklers, wave surges, slime spills) — host-timed,
  needs net test coverage.

## 2026-12-09 — 0.6.1 Floor skins per zone
- `scripts/slide/floor.gdshader` + `floor.gd` (class Floor): the slide floor is a skin
  (fibreglass panels with seams and bolts / inflatable vinyl tubes / worn fibreglass) with the
  surface layered on top (thin running-water film, slime gloop, frost, pad dimples).
- `MapDef.skin` + `ZoneDef.skin`. Big Slide: yellow fibreglass → orange fibreglass → pink
  vinyl (Flumes) → teal/white vinyl (Slime Works) → worn navy (Storm Summit). Frozen Flume:
  pale blue fibreglass, worn at Blizzard Peak.
- Gotchas: the Compatibility renderer ignored source_color uniform defaults, so Floor sets
  every uniform; yellow under a blue water tint went grey, so water is now a clear film.
- Shots: `20_skin_zoneN_*` per zone.

## 2026-12-09 — 0.7 Total Wipeout: big red balls + sweeper (moving hazards, part 1)
- `scripts/slide/hazards.gd` (class Hazards): moving hazards driven purely by the run clock
  (`Run.elapsed`, host-synced every second), so every machine sees the same swing with no extra
  traffic. Hits only act on the locally owned climber (`Player.knock()`); others see it in sync.
  Hazard layout goes in `Run.state_text()` (`haz=`) for the desync checker.
- `balls` piece: sunken splash pool with three giant bouncy red balls (meta `bounce`; slime
  surface so you can't stand still on them). Near wall has a lip to climb back out; far ledge
  is out of reach from the water without a boost.
- `sweeper` piece: raised arena over a splash moat, padded two-armed sweeper on a post; speed
  rises per zone, random direction. Knocked off = in the moat, climb back via the side lips.
- Player: `knock(impulse)` (lets go, flies, cooldown) and `_bounce()` off bouncy bodies.
- Models (`build_slide.py`): big_ball, ball_post, sweeper_arm, sweeper_hub.
- Wipeout pools are platforms of kind `splash` so the start-pool props don't land in them.
- Tests: selftest bounce / far-ledge reach / sweeper knock into the moat; net test checks the
  hazard clock is in step (and hazards are in the agreed state). Shots 21–22.
- Next: punch wall, wrecking balls in the Flumes, spinning platforms + slime cannons in Slime
  Works, foam cannons / sprinklers, wave surges.
- Net test fix: the new pieces changed seed 4242's layout so camp 1 sits on top of a step; the
  client reached the lip with no grip left from the earlier climb and dropped before the haul.
  The test now gives it fresh grip and puts the hauler at the edge. Net test PASS (x2).

## 2026-12-09 — 0.8 Always slippery; wet/dry gone; bigger UI
- Playtest feedback: too easy, unclear wet/dry, menu tiny.
- Movement: you never stand still on the slide. Keep pushing uphill to keep your footing
  (walking ≈ holds your ground at 20°, loses it steeper or on ice); stop for 0.35 s, run out of
  grip, hold Slide or hit slime and you slide. No digging in: only grabbing (E), a safe spot
  (grip mat / bump / shelf / ledge / camp) or a teammate stops a slide. Shift scramble = full
  speed uphill for ~4–5 s of grip. Brace digs you in (costs grip). You can jump mid-slide.
- Wetness removed (meter, WET_RATE, max-grip penalty). Surfaces are now how slippery:
  wet 1.0 / ice 1.4 / slime 2.0 (no hold); pad = footing; dry = solid ground off the slide
  (ledges, steps, walls). Maps' "dry" ramps became wet; split lanes are wet and ridged.
- UI: stretch mode canvas_items/expand, window opens maximised (not for tests / shots), menu
  and pause panel at font size 26, bigger title.
- Selftest: stand still = slide, scramble climbs burning grip, no digging in (replaces brake).
  All tests PASS.

## 2026-12-10 — 0.8.1 Steps: pull-up re-grab bug, walking speed
- Playtest: couldn't get up a Sprinkler Fields step; walking felt slow.
- Bug: pulling up over a ledge lip threw you straight up, and with E still held you re-grabbed
  the same lip and pulled up again and again (12 grip each) until you ran dry and fell.
  Fix: pull-up over a lip moves you onto the top (`climb`), the line you just climbed can't be
  grabbed for 1 s, and you never grab a lip you're standing on top of.
- Walking: WALK_SPEED 4.5 → 5.5, FOOT_MULT 0.42 → 0.5. Scramble drain scales with √steepness
  (was linear) and SCRAMBLE_DRAIN_MULT 4.5 → 3.5, so a steep run-up leaves grip to jump.
- Steps lowered so they're all soloable: Slime Works 2.0–2.5 m, Storm Summit / Blizzard Peak
  2.2–2.7 m (were up to 3.2).
- New `--stepprobe` (scripts/tests/step_probe.gd): tries every step solo, walking then
  scrambling, with retries. Zones 1–2 steps: all OK both ways; zones 4–5 need Shift.
- All tests PASS.

## 2026-12-10 — 0.9 First-person arms and climber bodies
- `tools/blender/build_climber.py`: Ferrymen's chunky cartoon hand (finger / thumb proportions
  from its hands.py) rebuilt without a skeleton as fixed poses: hand_open / hand_grip (left) and
  *_r (right, mirrored in Blender: a negative scale in Godot renders inside out). Limb segments
  (upper_arm with a vest sleeve, forearm with a sweatband, thigh with shorts, shin with a foot)
  run along +Z from their joint; body = torso in a rash vest, shorts, head, swim cap, goggles.
  MAT-tint_* materials take the player's colour (Climber.tint).
- kit.preview now aims at the model's middle (tall models stand on their origin).
- `scripts/climber/`: Limb (two-segment solver bending towards a pole), FirstPersonArms (camera
  child: idle bob, reach for the grab target, hands on the line while hanging, hold a teammate,
  paw when scrambling, flail when sliding / in the air, hands on knees when bracing; no
  shadows), ClimberBody (what others see, posed from the synced flags; lies along the slope
  hanging). Stand-ins with no packets still pose.
- Camera: hanging, it moves to just below and out from the line (PEAK-style, looking up at your
  hands) instead of staying at standing eye height (inside the wall on a step's lip).
- Shots 23–25 (first person hanging / reaching, teammates close up). The tour now takes ~10 min.
- Tests: maptest, selftest, net test PASS.
- Fixes found on screenshots: hands crossed (a line's axis can run either way: each hand now
  takes the point on its own side of the view); the right hand built mirrored in Blender had a
  1 m palm (matrix_world read before the view layer updated: update first).

## 2026-12-10 — 0.9.1 Arms: right way round, with weight
- Playtest: arms the wrong way round, janky, "fake arms attached to you".
- Ferrymen's hand data is a RIGHT hand; we'd used it as the left. Renamed: hand_open_r /
  hand_grip_r (the data as is) and *_l (mirrored in Blender). Thumbs now point in.
- FirstPersonArms is no longer bolted to the camera: a top-level node that follows the eye's
  position and swings round after its rotation (TURN_LAG). Hands trail movement (WEIGHT), bounce
  on landing (spring, sub-stepped: a slow frame blew it up and threw the hands behind your
  head), sway walking, breathe standing, come up open (palms forward) whenever E is held,
  palms out when flailing. Shoulders further out / back so the arms don't fill the corners.
- `--armshots=DIR` (scripts/tests/arm_shots.gd): six first-person pose screenshots in ~1 min.

## 2026-12-10 — 0.9.2 Smoother hands, wider apart
- Playtest: hands turned in, too close together, and looked like a kit of shapes.
- `fuse()` in build_climber.py: voxel remesh (2.8 mm) melts the hand's tubes and balls into one
  surface, a smooth pass blends the joins (knuckles, fingers into the palm), decimate to ~5k
  tris. Thumb sits nearer the plane of the palm; gripping thumb wraps less.
- Arms: shoulders and hands further apart (rest ±0.33, grabby ±0.3, hanging hands 0.6 m apart
  on the line), fingers straight ahead instead of turned in, grabby palms square on.

## 2026-12-10 — 0.9.3 Grip gloves and long sleeves
- Playtest: bare hands still looked off. Gloves (the usual first-person fix, and on theme for
  holding onto a wet slide) + long sleeves (no joins between arm pieces show).
- `glove()` in build_climber.py: the fused hand, 25% fatter, in MAT-tint_glove (player colour),
  palm-facing faces past the wrist in dark grip rubber, and a white cuff (second node).
  glove_open/grip_r/l; Climber.hands uses them (bare hand_* models kept).
- upper_arm / forearm are now rash-vest sleeves (forearm with a ribbed cuff).
- Climber.tint: gloves and cap in the player's colour, vest and sleeves 30% darker.

## 2026-12-10 — 0.10 Rigged hands (like Ferrymen's)
- Looked at Ferrymen's hands (hand_preview.glb): bare, chunky cartoon skin, one smooth mesh
  skinned to finger bones that curl any amount. Ours swapped two fixed models (the fist looked
  odd); gloves didn't land either.
- `rigged_hand()` in build_climber.py: the fused hand, nearly flat, plus an armature (Hand,
  Index/Middle/Ring/Little/Thumb 1-3, rolled so +Z is the back of the hand) and weights from
  each vertex's distance to the bones (sharp falloff; Blender's heat weights are unreliable on a
  remeshed surface). hand_rig_r / hand_rig_l. Checked by curling it in Blender first.
- `scripts/climber/hand_rig.gd` (HandRig): curl 0..1 per pose; each joint turns about
  (direction × palm normal) in its own space, so it doesn't care how the exporter rolled the
  bones; fingers follow at different speeds (index first, little last), so a grab ripples shut.
- Poses: relaxed 0.35, ready to grab 0.08 (thumb out), hanging 0.78, holding a teammate 0.85,
  bracing 0.6, scrambling clutches as each hand drags back, flailing loose.
- Bare hands by default again; gloves (glove_*) stay built for a cosmetic.
- Closed hands were pointy (knuckles creased to spikes, skin tore between curled fingers and
  the palm): weights now use a softer falloff, only the vertex's own finger (plus the palm, and
  a second finger for skin that sits between two, like the thumb web) may move it, and are
  smoothed over the surface 8 times; the rig mesh gets more smoothing (22) and 7k tris; knuckle
  bends a little less (70 / 90 / 60°).

## 2026-12-10 — 0.11 Punch wall and foam cannons (moving hazards, part 2)
- `punch` piece: a wet ramp with boxing gloves on springs in both walls, punching 45% of the way
  across in turn on a beat (wind-up, shoot, hold, pull back). Hits while shooting knock you
  across and down. `cannon` piece: a long ramp with a foam cannon at each top corner, bowling
  foam balls diagonally down (the lanes cross), on offset beats; solid base. Both pure
  functions of the run clock (Hazards.punch_out / cannon_ball), in the desync signature.
- Sprinkler Fields gets punch 2 / cannon 2 (sweeper down to 1); Storm Summit punch 1.
- Models (build_slide.py): boxing_glove, punch_spring (stretched), punch_mount, foam_cannon,
  foam_ball (lumps fused into one blob).
- Fixes found by the tests: a teleport now clears the "just climbed this line" lockout and the
  footing timer (a respawned climber could slide instantly); test segments avoid hazard pieces.
- `--hazardshots=DIR`: the first of each hazard caught mid-action, in ~1 min.
- Tests: maptest, selftest (+ punch knocks you, foam ball bowls you over), net test PASS.

## 2026-12-10 — 0.12 Open edges: fall off, back to the checkpoint
- `_ramp(..., open)`: no side walls or invisible barriers, red hazard stripes along the edges.
  Punch-wall and cannon ramps are always open (get knocked off!); plain ramps by
  `ZoneDef.open_chance` (Sprinkler 0.2, Slime 0.35, Storm Summit 0.5; Frozen 0.25 / 0.45).
- Player tracks `air_time` / `last_ground_y`; Run: falling free > 2 s and 12 m below where you
  left = "Wipeout! Back to the checkpoint" (teleport to the team checkpoint). FALL_LIMIT stays.
- Teleport also clears the knock cooldown (a respawn shouldn't carry a hit's immunity).
- Selftest: knocked off an open edge → wipeout → back at the checkpoint.

## 2026-12-10 — 0.13 Messing about: carry and throw mates, beach balls
- Player: Flag.CARRYING / CARRIED. E on flat ground lifts the nearest standing teammate in front
  (or the nearest free beach ball, whichever is closer). Carried climbers ride 2 m up (above the
  carrier's eyes) and jump to wriggle free; the carrier drops them the moment their CARRIED flag
  goes (or if they never say yes). Throw = left-click / R (`throw` action; left mouse added to
  the input setup): THROW_SPEED 9 forwards + 5 up. E again puts them down gently.
- The E press also counts for a few frames after the floor contact flickers (standing still,
  is_on_floor() can drop for a frame and swallow the press).
- `scripts/game/props.gd` (Run/Props): beach balls (r 0.32) as RigidBody3Ds on the host, frozen
  copies gliding to 10 Hz snapshots elsewhere. Hold / throw are request → host check → `_ev_*`;
  holders in `Run.state_text()`. A thrown ball over 5 m/s that touches a climber (not the
  thrower) bonks them via `_bonked` on their owner. Balls that fall off the course come back.
- Looks: FP arms go up under a carried mate and hug a held ball; ClimberBody raises its arms
  when carrying, hugs a ball, and lies flat overhead when carried.
- `--messshots=DIR`: lift / throw / ball shots with stand-in mates, ~1 min.
- Tests: selftest (+ lift, throw, wriggle free, pick up a ball, bonk a mate), net test (+ the
  client picks up a ball, throws it and bonks the host; states agree), maptest. All PASS.

## 2026-12-10 — 0.14 Course kit for every map: rollers, routes, gauntlets; faster slides
- `ZoneDef.course_kit` {rollers 2, routes 1, gauntlet 1} is added to every zone's piece weights
  (tube zones: rollers only), so every map, including future ones, gets them.
- `_profile()`: a trough following a height profile of sections (horizontal length, angle,
  tag) with smoothed bends; ridges up rises over 18°; can be evened out to a set rise. Reports
  feet, crests and valleys.
- Rollers: 2–3 humps (rise at slope max + 4°, clamped 24–34°, crest, 10–13° dip, valley) and a
  last rise. Valley surprise: bump or grip island to one side, handles, or nothing.
- Routes: fork ledge → three lanes (ridges + pad / rollers / steep + tall step) → merge ledge.
  `_edge_walls` close the parts of the wide ledges that don't join a ramp or lane (a fast
  slide off an outer lane went over the edge). Lane segments carry `route_lane` so the
  maptest measures them from the fork.
- Gauntlet: rollers → hazard → rollers (→ hazard), from the zone's own hazard pieces.
- Slides: SLIDE_BOOST 1.6 on downhill acceleration only; wet / ice / slime flats keep momentum
  (decel 25 / (1 + 5 slip)); everything else still stops a slide. A slide down rollers hits
  ~14 m/s and carries over the crests.
- Tests: maptest checks the kit appears on every map; selftest + "can't see over the crest"
  (ray from eye height at the foot of a rise) and "a slide back down flies over the crests";
  scramble grip threshold 90 (course changed). Net test uses the balls at the team checkpoint
  (the pool is now far enough below camp 1 to count as falling off). All PASS.
- `--courseshots=DIR`: rollers (blind, crest, side) and a route fork, ~1 min.

## 2026-12-10 — 0.15 Cosmetics: new body, swimwear, costumes, presents, changing hut
- New climber body (build_climber.py): fused cartoon torso (chest, round belly, hips, bum,
  shoulders), separate big head with a face (eyes, pupils, brows, nose, grin, ears), thicker
  limbs, big feet with toes; bare-arm and bare-leg variants. SHOULDER (0.21, 1.37), HIP
  (0.105, 0.88). Old "body" model removed. `preview_climber.py` renders a whole figure in a look.
- build_cosmetics.py: garments are the torso blobs inflated, fused, then trimmed and painted per
  face (vest + navy shorts, board shorts with side stripes, budgie smugglers, bikini, stripy
  one-piece, banana and shark suits, flamingo float); hoods (banana_top, shark_hood with a
  boolean face hole); 7 hats (propeller is its own node), 5 faces (googly pupils their own
  nodes), 3 armbands (limb space), the present and the changing hut.
- Cosmetics (catalogue, unlocks, saved look, painting MAT-tint_* / MAT-shorts per outfit).
  ClimberBody rebuilt from a look (also used player-less as the hut mirror), propeller spins,
  googly pupils on a loose spring. FirstPersonArms sleeves / armbands follow the look.
- Run: request_look / _ev_look and request_find / _ev_found (host-agreed, in state_text, looks
  in the roster), Prizes, the changing hut (collision, sign, in_hut → E opens Wardrobe).
- Tests: selftest + every item built, presents placed (crown at the summit), grab one → owned and
  worn, a mate changes into the banana suit, the hut opens the wardrobe. Net test + the client
  grabs a present, the host sees them wearing it, states agree. Tests use their own wardrobe
  files. All PASS. `--lookshots=DIR`: a line-up in silly looks, hut, present, wardrobe, ~1 min.

## 2026-12-10 — 0.15b Body fixes after feedback
- Hands hung palms-forward (backs of the hands to the body), which read as back to front:
  relaxed poses now turn the palms in to the legs; gripping poses keep backs of the hands out.
- Elbow and knee knobs on the upper segments, so bent joints stay round (no action-figure gaps).
- Thicker thighs and calves. `--lookshots` adds back and side views of the line-up.

## 2026-12-10 — 0.16 One smooth skinned body; feet the right way round
- Feet pointed backwards (the shin's foot ended up behind once the segments were turned).
- build_climber.py body_rig: torso, arms (A-pose) and legs fused into one skin, feet built
  pointing forward, + skinned sleeve and shorts-leg layers; armature Hips, Chest, UpperArm /
  ForeArm, Thigh / Shin (.L/.R); distance weights kept to a bone's family, the middle of the
  torso rigid, smoothed over the surface. ~17k tris for all three layers.
- ClimberBody: two-joint reach per limb in skeleton space; each bone turned from its rest frame
  (bend axis: elbows +X, knees -X) to the reached frame; hands (HandRig) sit at the wrists,
  armbands ride the upper arms. Same poses as before. First-person arms are unchanged.
- Tests: maptest, selftest, net test PASS. Line-up and action shots checked front and back.

## 2026-12-10 — 0.17 Skinned clothes, slimmer legs, carry along, ragdoll
- Clothes were rigid torso shells and the bending body poked through in patches. Now every
  outfit is a layer of body_rig: the body's own blobs a little fatter, trimmed per outfit, with
  straight hems (bisect cuts at the waist, legs, sleeves and every stripe), each vertex weighted
  like the nearest skin, so they bend together. Outfit models keep only rigid extras (banana
  peel, shark fin and tail, flamingo ring, bikini straps). Old torso / garment models removed.
- Legs slimmed (thigh 0.098 at the hip). Armbands 0.088 inner radius (sat inside the arm).
- Carry: the carried mate lies along the carrier, face down, held on both hands (one under the
  chest, one under the legs), found on any machine as whoever's CARRYING right underneath.
- Ragdoll: Flag.FLOPPY (1.6 s after a knock / bonk, 1.3 s after being thrown, or falling free
  > 0.9 s) and Flag.AIRBORNE. ClimberBody: hands and feet become loose weights on springs with
  gravity, left behind by the body; in the air the body tumbles head over heels, on the slide
  you lie limp on your back feet first; eases back upright after.
- Tests: maptest, selftest (+ carried mate lies flat along you, knocked = floppy and tumbling,
  then upright) PASS.

## 2026-12-10 — 0.18 Ferrymen's customisation: skin, hair, faces, colours
- Ported from Ferrymen: the Look fields and palettes (10 skins, 12 hair colours, 16 clothes
  colours), FacePainter (copied, credited), the wardrobe layout (pickers, swatches, Randomise,
  Done) and a random look for someone new. Its character pack's models don't fit our skeleton,
  so hairstyles are built here (build_cosmetics.py hair_*: 12 styles; hanging parts are
  separate *_hang nodes so they stay under a hat).
- Head: modelled eyes / mouth replaced by face_eyes / face_mouth plates lifted off the head and
  UV'd from the front (first UV channel, or the game never sees them); brows take the hair
  colour.
- Look = items + skin, hair, hair_colour, eyes, mouth, colours ("outfit:Vest", "hat:Band"...);
  clean() checks everything (saved or received), save_look stores colours as html.
  paint() recolours MAT-skin / MAT-hair / MAT-brow and each item's part materials.
- Tests: selftest + someone new gets their own look (kept), looks save and clean, braids hang
  under a swim cap, painted face on; maptest and net test PASS.

## 2026-12-10 — 0.19 UI groundwork (designs out for review)
- Fonts: Fredoka (display) and Nunito (text), SIL OFL, from Fontsource via npm, in
  assets/fonts/ with their licences.
- scripts/ui/ui_style.gd: palette (ink, sky, pool, sun, coral, cream), fonts, a Theme with
  inflatable buttons (thick base that squashes when pressed), cream cards, fields, HUD glass
  pills and key caps. Not used by any screen yet: the designs (main menu, lobby, HUD, pause,
  brand sheet) are on a design canvas for the user to approve first.
- Run.make_environment() is static now (the menu will show the real slide behind it).
- `--uibgshots=DIR`: clean backgrounds (no HUD) for mockups.

## 2026-12-10 — 0.20 New UI: "Pool Rules" (designed and approved first)
- Design canvas, two rounds of review: water-park signage direction, three logo options (the
  pool-rules sign won), outline options (no outlines won), simpler HUD.
- UiStyle rewritten: flat buttons (hover = ink, focus = sky ring), ink HUD chips, sun key caps,
  spaced capitals, the four-colour stripe, a drawn arrow for buttons.
- HUD rebuilt: zone / time / depth-marker height / progress bar with camp flags; banner;
  teammates with tags only when something's up; key-cap prompts (prompt_pairs); grip in ten
  segments (coral when low); held-item chip; Esc hint; pause with the controls list.
- Name plates moved from Label3D to the HUD (NamePlates), same size on screen.
- Menu: logo (scripts/ui/logo.gd), the map's slide behind it with you in the pool
  (menu_backdrop.gd), map picker with seed, Join by IP opens an inline field, your climber card
  with Change look (wardrobe now works from the menu; Net.update_profile tells the lobby).
- Lobby: roster, map cards, seed, Leave / Change look / Start climb, Invite Steam friends.
- Wardrobe restyled. Player colours now match the palette.
- `--uishots=DIR`: HUD, low grip + ball, pause, menu, lobby, wardrobe.
- Tests: selftest (+ HUD lists teammates with plates and prompts; menu builds and its wardrobe
  saves your look), maptest and net test PASS.

