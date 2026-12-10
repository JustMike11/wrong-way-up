# Wrong Way Up — Design Doc

Read this at the start of every AI coding session. Keep it short and current.

## Pitch
Climb a massive slide together. An online co-op climbing game in the spirit of
PEAK: 1–4 players start at the bottom of a slide so tall it disappears into the clouds,
and have to work together to reach the top. It's too slippery to climb alone. Chain up,
boost, haul each other over ledges, and try not to slide all the way back down.
A full run takes around 60 minutes (tune after playtests). Several maps, each a
different giant slide.

## Platform & tech
- Repo: https://github.com/JustMike11/wrong-way-up (private). Commit after every working step
- Steam (PC, Steam Deck friendly, controller support)
- Godot 4.7.2, Jolt physics, GDScript
- GodotSteam for lobbies, invites, P2P networking, achievements
- Host-authoritative networking, ported from Exhibit A (see Online below)
- Models built in code with Blender (`tools/blender/`, kit from Exhibit A)
- Built by vibe coding: one feature per session, test after every change, commit to git

## Core loop
1. Spawn at the bottom of the slide with your team.
2. **Climb**: scramble up a slide that's always slippery, from hold to hold, while grip drains.
3. **Cooperate**: chain, boost and haul each other through sections one player can't do.
4. **Rest** on safe spots (grip mats, bumps, shelves, ledges) to recover grip.
5. **Reach a camp** together to lock in a checkpoint for the next zone.
6. **Slip**: a fall sends you sliding back down, maybe a long way. Teammates can try to catch you.
7. Everyone at the summit = run complete.

## Movement & grip
- **Always slippery.** You never stand still on the slide. Keep pushing uphill to keep your
  footing: walking about holds your ground (you lose it on steeper bits and ice). Stop pushing
  and your feet go.
- **Grip** is stamina for hanging on, keeping your footing and scrambling. It refills on safe
  spots.
- **Scramble** (Shift): full speed uphill in a burst (~4–5 s of grip).
- **Sliding:** no digging in. Only grabbing something (E: ridges, handles, nets, ledge lips,
  teammates), a safe spot (grip mat, bump, shelf, ledge, camp) or a teammate's catch stops
  you. You can jump mid-slide to reach a hold. Slides are fast and fun: picking up speed
  downhill is boosted (1.6× gravity), and wet / ice / slime flats keep your speed, so a slide
  flies over roller crests. Dry ledges, camps, pads and the pool still stop you.
- **Surfaces** are how slippery the slide is: wet (the slide), ice (faster), slime (nothing to
  hold: slide only), grip pads (footing). No wet / dry meter.
- **Moves**: walk / scramble, jump, dive, grab, brace, let go, slide on purpose.
- **First person like PEAK:** you see your arms (long rash-vest sleeves) and bare cartoon hands
  (rigged like Ferrymen's: fingers curl smoothly, a grab ripples shut) reach for holds, grip
  ridges and ledges, paw at the slide, flail when you slip. Hanging, your view drops below
  your hands.
- Teammates are chunky cartoon swimmers in whatever silly look they've put on (see Cosmetics),
  smooth skinned bodies whose arms and legs follow what they're doing. ✅ Ragdoll: punched,
  bonked, thrown or falling, you go floppy: limbs swing loose, you tumble through the air and
  lie limp on the slide, then come back upright. A carried mate lies along you, overhead.

## Falling, lives & modes
**Normal (default): no lives.**
- A fall never takes you below the last camp. Camps are long flat landings that stop a
  slide, and anyone who falls off the course respawns at the team's last camp.
- ✅ **Falling off the edge**: open ramps (no side walls, red edge stripes) where you can be
  knocked or slide off into the sky. A 2 s free fall 12 m below your last footing = "Wipeout!",
  back to the team checkpoint.
- **Rescue**: teammates above can wait on a ledge, throw a rope, or haul you up.
- **Exhausted**: grip at zero while holding on = you go limp for a few seconds.
  A teammate can grab you or drag you to a ledge; otherwise you slide. No death.

**Hardcore:** camps are rest stops only, not floors. One bad slip can take you all the way
to the bottom. Rarer items. Whole team at the bottom = run over. Separate leaderboard.

**Solo:** a hard challenge mode with more ledges and items (normal rules).

## Co-op moves
| Move | How it works |
|---|---|
| **Grab player** | Hold a teammate's hand / ankle. Their weight drains your grip faster |
| **Human chain** | Anchor holds a ridge, others hang below and climb over each other |
| **Boost** | Brace (Q) to crouch; a teammate jumps off you for a big jump |
| **Haul** | From a ledge, press E to pull up a teammate hanging below (costs a lot of grip) |
| **Catch** | Hold grab as someone slides past: you hold them (they don't need grip). Can drag you down too |
| **Carry / drag** | Move an exhausted teammate to a ledge to recover |
| **Rope throw** | With a rope item, anchor at the top and let others climb it |
| **Carry & throw** ✅ | On flat ground, E lifts a standing teammate over your head (you walk at 70%, can't grab); left-click / R throws them forwards and up where you look, E puts them down, Space (theirs) wriggles free. Their own machine moves them (`_picked_up` / `_thrown`), so it works online |
| **Beach balls** ✅ | Three in the start pool and at each camp. E picks one up, left-click / R throws it. Host-simulated physics (`Props`), clients glide to 10 Hz snapshots; who holds what is a host decision (`request_hold` → `_ev_hold`), in `state_text`. A fast thrown ball bonks whoever it hits |

Most sections are designed to need at least 2 players.

## Items (limited slots, found on ledges and at camps)
Suction cups (temporary hold), towel (lay it down: a dry patch to stand on), rope, plunger grapple,
grip chalk / rubber gloves, snacks / energy drink (restore grip), float ring (slows a fall).
Maps can add their own items (e.g. ice picks on Frozen Flume).

## Maps
Each map is a different giant slide with its own theme, zones, surface mix, hazards and
length. Players pick a map in the lobby; each map has its own daily seed and leaderboards.

| Map | Status | Hook |
|---|---|---|
| **The Big Slide** | launch | Summer water park in the sky. The original 5 zones below |
| **Frozen Flume** | planned | Ice slide up a mountain. Ice is fast but doesn't soak you; blizzards, icicles |
| **Jungle Falls** | idea | Slide carved into a waterfall. Vines to grab, mud, waterfall surges |
| **Volcano Run** | idea | Hot slime, steam vents that dry you (good) but push you (bad) |
| **Haunted Helter-Skelter** | idea | Spiral tower slide at night, lights that go out, ghosts that grab |
| **Orbital Slide** | idea | Space station slide, low gravity, big floaty boosts |

**How maps are built (tech):**
- A map is a **MapDef**: id, title, theme colours, gravity, target length, and a list of
  **ZoneDefs** (segments, slope range, width, surface weights, ridge chance, rest-ledge
  spacing, hazards).
- Map definitions live in `scripts/maps/defs/`, one file per map, registered in
  `scripts/maps/maps.gd`. Adding a map = new def file + one line in the registry.
- The **SlideBuilder** turns any MapDef + seed into a course along a turning heading. Each
  zone picks pieces by weight: **straight** ramps (maybe ridged), banked **turns** (or a
  helter-skelter **spiral**), **steps** (sheer walls with a lip: jump-grab, boost or haul) and
  **splits** (a steep slippery chute beside a ridged lane with a step), **wide** open
  sections (flare to 13–16 m, full of features to pick a route through) and **pinches**
  (one steep ~4 m gap), and Total Wipeout pieces: **balls** and **sweeper** (see Hazards).
- **Shared course kit, every map** (`ZoneDef.course_kit`, added on top of each zone's pieces;
  tube zones get rollers only; a map can change or zero it per zone):
  - **Rollers**: steep blind rises over crests, each with a dip and a valley behind. From
    the foot of a rise you see only the rise and sky; what's in the valley (a bump or grip
    island off to one side, handles, or nothing) shows at the brow. Slides fly over them.
  - **Routes**: a three-way fork, lanes side by side between wide walled ledges: slow ridged
    (with a grip pad halfway), rollers, or a steep shortcut with a tall step (boost / haul).
  - **Gauntlet**: a chained run, rollers straight into the zone's hazards (punch, cannon,
    sweeper, balls, or a pinch), back to back, no ledge between.
  Plain ramps get **features** by zone weight: bumps, grip islands,
  cargo nets, handles, side shelves (`scripts/slide/features.gd`). U-shaped troughs,
  smooth swept curves, **tube** zones with a roof, platforms resting on cloud puffs. Kit pieces are shared; maps reskin and
  remix them, and can add their own.
- Later: in-game slide editor and Steam Workshop for player-made slides.

## Zones: The Big Slide
| # | Zone | Hook |
|---|---|---|
| 1 | **Kiddie Pool** | Gentle, wide, lots of ridges. Teaches grip, chaining, boosting, hauling |
| 2 | **Sprinkler Fields** | Constant spray, timed sprinklers and foam cannons that knock you |
| 3 | **The Flumes** | Enclosed tubes and twists. Tight, claustrophobic, chaining in tubes |
| 4 | **Slime Works** | Patches you can't hold. Route around or chain across them |
| 5 | **Storm Summit** | Wind, rain, very few holds. The final push |

## Hazards (shared pool; maps choose which to use)
Total Wipeout style, all timed by the host-synced run clock (`scripts/slide/hazards.gd`):
- ✅ **Big red balls**: bounce across giant balls over a splash pool; fall in, climb out, retry
- ✅ **Sweeper**: spinning padded arm on a raised arena over a moat
- ✅ **Punch wall**: boxing gloves on springs punch out of both walls on a beat
- ✅ **Foam cannons**: two cannons at the top of a long ramp bowl foam balls diagonally down
- Wrecking balls (Flumes), spinning platforms, slime cannons, timed sprinklers, rolling rubber
  rings, wave surges, wind gusts
Zones: Kiddie Pool big balls · Sprinkler Fields foam cannons + punch wall · Flumes wrecking
balls · Slime Works spinning platforms + slime cannons · Storm Summit sweeper + waves.

## Online (networking)
Ported from Exhibit A (which came from Ferrymen):
- **`Net` autoload** (`scripts/net/net.gd`): one place starts and ends sessions. Solo
  (OfflineMultiplayerPeer), LAN / IP (ENet, UDP port 24690) or **Steam** (GodotSteam
  friends-only lobbies, overlay invites, join from the friends list via `+connect_lobby`).
  GodotSteam is looked up at runtime, so the game still runs without it. Steam app ID 480
  (Spacewar) until we buy our own (Steam Direct, $100). Max 4 players. Late joiners are turned
  away for now.
- **Lobby:** host-authoritative roster (name, colour). The host picks map + seed and starts the
  run by sending one config `{map, seed, roster}`; every peer builds the same slide from it.
- **Climbers:** each player's machine simulates its own climber and sends its state 20x a
  second (position, velocity, look, state flags, grip, teleport epoch). Everyone else plays it
  back ~0.1 s behind through a **SnapshotBuffer** (interpolation, short extrapolation).
  Teleports bump an epoch so old packets are dropped.
- **Run state** (`scripts/game/run.gd`): only the host decides camps, team camp and summit.
  Climbers request; the host checks the climber's newest position (retrying for 1 s, since the
  request can beat the position packet) and broadcasts reliable `_ev_*` events. Same code path
  offline.
- **Desync check:** the host sends a hash of the run state every 2 s. Clients compare; two
  mismatches in a row count as a desync (logged with the local state, shown on the HUD).
- **Test:** `--nettest-host` + `--nettest-join=127.0.0.1` (two processes): lobby, run start,
  movement both ways, a client camp request, team camp, no desyncs, and a forced desync caught.

## Cosmetics ✅ (R.V. There Yet? style, built to be a laugh)
Find looks in presents on the climb; you're wearing it the moment you grab it (the team gets a
toast). Swap at the changing hut by the start pool.
- **Body**: a chunky cartoon swimmer, one smooth skinned body (torso with a bit of a belly,
  arms, legs, big forward-pointing feet) on a skeleton (Hips, Chest, UpperArm / ForeArm,
  Thigh / Shin) that bends at the shoulders, elbows, hips and knees to reach where the pose
  puts the hands and feet, so it moves like skin, not an action figure. Every outfit's clothes
  are a layer of that body (its own shape a little fatter, straight hems, weighted like the
  skin under it), so they bend with it; a separate big head with a painted face; rigged hands. `tools/blender/build_climber.py`, whole-figure previews with
  `tools/blender/preview_climber.py -- DIR outfit,hat,face,arms`.
- **Outfits**: rash vest (start), board shorts (start), budgie smugglers, bikini, old-timey
  stripy swimsuit, banana suit (peel flaps, your face in the banana), shark suit (you look
  out of its mouth), flamingo float. Each sets the sleeves (vest / bare / costume colour) and
  legs (shorts / bare).
- **Hats**: swim cap (start), bucket hat, propeller beanie (it spins, faster when you run),
  crown (the summit present), traffic cone, pool-noodle viking helmet, rubber chicken.
- **Face**: goggles (start), heart sunglasses, googly eyes (the pupils rattle), disguise
  glasses (nose, moustache), snorkel mask. **Arms**: armbands (start), giant armbands,
  duck armbands.
- **Presents** (`scripts/game/prizes.gd`): placed from the seed without touching the course's
  own random numbers: the top of each route's steep shortcut, blind roller valleys, up to 2 a
  zone, and the crown at the summit. Everyone can get each once. Who found what is a host
  decision (`request_find` → `_ev_found`), in `state_text`.
- **Who you are** (ported from Ferrymen's Look / WardrobeMenu / FacePainter): 10 skin tones
  light to deep, 12 hairstyles built for our heads (buzz, curls, afro, afro puffs, box braids,
  locs, top bun, ponytail, bob, long, mohawk, pigtails, or bald) in 12 hair colours (brows
  follow), painted eyes (5) and mouths (5) on plates shaped to the face, and your own colour
  for every part of what you wear (16 clothes colours, or "as it comes"). All free. Someone
  new gets a random look (skin, hair, face), so a lobby is never a row of clones. Under a
  covering hat the top of your hair goes and what hangs stays; tall hair hides under any hat.
- **Changing hut**: stand in it, E: the wardrobe, Ferrymen's layout (a panel of ◀ ▶ pickers and
  swatch rows, Randomise, Done) beside you in a turning mirror; "Found 5 of 23", locked ones
  as ???. Looks are host-agreed (`request_look` → `_ev_look`),
  in `state_text`, sent with the lobby roster, and saved on your machine
  (`user://wardrobe.cfg`; tests use their own file). Catalogue: `scripts/climber/cosmetics.gd`.
- Later: more items, colours and patterns, a wardrobe in the lobby, Steam Cloud saves,
  stunt unlocks (longest slide survived, catching three teammates).

## Run scoring
Time to summit, number of slide-backs, longest fall, items used. Daily seed leaderboard
per map (normal and hardcore). Post-run stats screen with funny awards
(Most Caught, Biggest Fall, Team Anchor).

## Look
Bright and stylised. The slide floor has a skin per zone (`scripts/slide/floor.gd`): glossy
fibreglass panels at the bottom, inflatable vinyl in the middle, worn fibreglass near the
summit, with water as a clear running film on top. The Big Slide: yellow → orange → pink and
teal inflatables → weathered navy, colourful props, sunny at the bottom turning stormy near
the summit. Chunky cartoon swimmers in a lot of silly swimwear and costumes (see Cosmetics).
Each map has its own palette.

## UI ✅ ("Pool Rules", approved on the design canvas)
The UI takes its cues from water-park signs: lifeguard reds, pool depth markers, lane ropes,
rule signs. Flat and solid: no outlines, no bevels, nothing see-through.
- Palette: ink #13233f, cream #fff7e8, sun #ffc83d (go, main action, good news), coral
  #ff5e5b (danger, low grip, leave), sky #3eb8f0 (you, focus, progress), pool #19c3c9
  (teammates). Player colours are coral, sky, sun, pool.
- Type: Fredoka for titles and buttons, Nunito ExtraBold for reading (SIL OFL).
- Logo: the pool-rules sign, "NO CLIMBING UP THE SLIDE" with NO struck out, WRONG WAY UP with
  UP on a tilted yellow sticker. The only thing with a thick border, because it's a sign.
  App icon later: a rescue ring with an up arrow.
- Menus: cream panels, flat colour-block buttons (hover = ink, focus = sky ring), the four-colour
  stripe as a header. The menu shows the map's real slide behind it with you in the pool.
- HUD: solid ink chips with cream text and sun key caps, readable on white walls, yellow stripes
  and sky. Height as a depth marker (big numerals on white tiles) with one bar and camp flags;
  team list shows a tag only when something's up (carried, out of grip, wiped out, summit).
- Name plates: the same ink chip over teammates' heads with their colour and distance, drawn on
  the HUD so they keep their size on screen.

## Build order
0. ✅ Repo scaffold: map framework (MapDef / ZoneDef / registry), seeded greybox slide
   builder, first-person player with grip, wetness and slide-back, camps as checkpoints,
   two maps (Big Slide + Frozen Flume placeholder), `--selftest` and `--maptest`
1. ✅ Climbing feel: grab ridges and lips (hang, shimmy, pull up, catch mid-slide), scramble,
   dive, slide on purpose + brake, exhausted state. Numbers still need playtest tuning
2. ✅ Co-op moves: grab a teammate / chains, climb over, brace + boost, haul, catch a
   teammate (held climbers don't drop), all working across the network. Carry / drag and
   rope throw still to do
3. Rest ledges and camps polish, one full Big Slide Zone 1
4. ✅ Online 2–4 players, ported from Exhibit A: Net autoload (solo / LAN / Steam lobbies +
   invites), menu + lobby with map pick, SnapshotBuffer playback, host-authoritative run state,
   desync checker, two-process net test. Blender model kit copied in (models come at step 8)
5. Items and hazards. ✅ First pass: wider zones, `wide` / `pinch` pieces, things on the slide
   (bumps, grip islands, cargo nets, handles, side shelves) with Blender models. Still to do:
   moving hazards. ✅ Big red balls, sweeper, punch wall, foam cannons (host-clock timed).
   Still to do: wrecking balls, spinning platforms, slime cannons, sprinklers, waves, items
6. ✅ Route rework (pulled forward): smooth banked turns, spirals, steps, splits, troughs,
   tubes, cloud puffs under platforms, no self-intersection. Still to do: hazards per zone, half-pipes
6a. ✅ Course kit for every map: rollers (blind crests), three-way routes, gauntlets; faster slides
6b. ✅ Ferrymen water (foam streaks, ripples, waterfall sheets on wet steps) and first
   Blender prop set (`tools/blender/build_park.py`, 9 water-park props) dressing pools,
   camps, summit and sky
7. Hardcore mode, second real map (Frozen Flume)
7b. ✅ First-person arms and rigged hands, cartoon climber bodies for teammates
7c. ✅ Cosmetics: new cartoon body; swimwear, costumes, hats, faces, armbands found in presents;
   changing hut at the start
8. Art pass, audio, stats screen, Steam page. ✅ UI: menus, lobby, HUD, name plates, pause,
   wardrobe restyled (see UI)

## Code map
- `scripts/main.gd` boots: menu / lobby, starts runs, test modes
- `scripts/net/net.gd` (autoload `Net`) sessions, lobby, Steam; `snapshot_buffer.gd` playback
- `scripts/game/run.gd` one climb: world, climbers, team progress, desync check
- `scripts/game/props.gd` beach balls: host physics, hold / throw requests, bonks
- `scripts/game/prizes.gd` presents on the climb; `scripts/climber/cosmetics.gd` the catalogue
  and your saved wardrobe; `scripts/ui/wardrobe.gd` the changing hut screen
- `tools/blender/build_cosmetics.py` outfits, hats, faces, armbands, present, hut → `assets/models/cosmetics/`
- `scripts/ui/menu.gd` main menu and lobby; `menu_backdrop.gd` the slide behind it;
  `logo.gd` the logo; `ui_style.gd` palette, fonts, theme and HUD pieces
- `scripts/tests/` `selftest.gd` (maptest + selftest), `net_test.gd`
- `tools/blender/` model kit (`kit.py`, `textures.py`), `build_park.py` props → `assets/models/park/`
- `scripts/slide/water.gd` + shaders: water surfaces, waterfalls, spray
- `scripts/slide/floor.gd` + `floor.gdshader`: slide floor skins per zone
- `scripts/slide/hazards.gd` moving hazards, posed from the run clock (sweeper)
- `scripts/slide/features.gd` things on the slide (bumps, islands, nets, handles, shelves)
- `tools/blender/build_slide.py` their models → `assets/models/slide/`
- `scripts/slide/dressing.gd` props per style (GLB models, primitive fallback)
- `scripts/player.gd` climber: grip, footing vs sliding, grabbing, knocks, network sync
- `scripts/climber/` Limb (two-joint solver), HandRig (curling fingers), FirstPersonArms,
  ClimberBody, Climber helpers
- `tools/blender/build_climber.py` hands, first-person limb segments, the skinned body
  (`body_rig`), head → `assets/models/climber/`
- `scripts/hud.gd` the HUD: where you are, team, prompts, grip, held item, banner, name
  plates, pause
- `scripts/slide/slide_builder.gd` builds any MapDef + seed into a course from pieces
- `scripts/slide/grab_line.gd` a ridge or ledge lip you can hang from
- `scripts/maps/` MapDef, ZoneDef, Surfaces (shared surface rules), Maps registry
- `scripts/maps/defs/` one file per map

## Open questions
- Exact height and run length (tune after playtests)

## Rules for the AI
- Godot 4.7 GDScript, typed where reasonable
- Prefer building in code / plain-text scenes so changes stay reviewable
- Small changes, keep the game runnable after every step
- Never hard-code one map: gameplay reads from the MapDef
- Run `godot --headless -- --selftest` and `-- --maptest` after gameplay changes, and the
  net test after anything that touches networking or run state
- Anything the host decides goes in `Run.state_text()` so the desync checker covers it
