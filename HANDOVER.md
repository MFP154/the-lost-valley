# THE LOST VALLEY (الوادي المفقود) — handover

**Written:** 2026-12-28, ~22:05 EET, by the task agent that built the project.
**State:** chapter eleven closed. Stage 47. Full test chain from a cleared save = **112 TEST lines, 0 FAIL, 0 SCRIPT ERROR** (log `/tmp/t85.log`; the last line that matters: `TEST chapter eleven talk stage=47 panel=true text_ok=true`).

## Where the project is

- **Project:** `/workspace/the-lost-valley`
- **Engine:** Godot **4.8 stable**, binary at `/workspace/godot48/Godot_v4.8-stable_linux.x86_64`
- **Addons:** none. Pure GDScript in `scripts/`, scenes in `scenes/` (`main.tscn`, `player.tscn`, `menu.tscn`). Nothing to re-download except the engine, export templates (for builds), and JDK17 + Android SDK (`/workspace/jdk17`, `/workspace/android-sdk`) for the APK.
- **Signing key:** `release.keystore` is inside the project (do not lose it; the APK key depends on it).
- **World:** one hand-built valley, built procedurally at runtime by `scripts/world_builder.gd` (terrain, roads, village, station, relay hut on the north hill, east gate, signal tower, forest scatter).
- **Story:** 11 chapters, stages 1..47, all implemented and passing. Dialogue text lives as `const` strings at the top of `scripts/game.gd`; objectives in `_apply_objective()` (one `match stage` line per stage); triggers are proximity checks in `game.gd::_process`.
- **Save/load:** `_save_state()` writes stage + player position to the Godot user data `save.cfg`. Load restores geometry-derived state as well as the stage.
- **Audio:** `scripts/sfx.gd` (wind, footsteps, door, thud, splash) with files in `audio/`.

## How to run, test, and capture

Run the game (needs a display; use xvfb here):

    cd /workspace/the-lost-valley
    xvfb-run -a /workspace/godot48/Godot_v4.8-stable_linux.x86_64 \
      --rendering-driver opengl3 --path . res://scenes/main.tscn

Full test chain — **must start from a cleared save**, otherwise the chain starts mid-story and drifts:

    rm -f "/home/sandbox/.local/share/godot/app_userdata/The Lost Valley/save.cfg"
    LV_TEST=1 xvfb-run -a /workspace/godot48/Godot_v4.8-stable_linux.x86_64 \
      --rendering-driver opengl3 --path . res://scenes/main.tscn > /tmp/test.log 2>&1
    grep -c TEST /tmp/test.log; grep -E 'FAIL|SCRIPT ERROR' /tmp/test.log

The chain takes ~6 minutes. Run it in the background (`( ( ... ) & )`) and poll the log; a foreground call is capped at 120 s. **The sandbox restarts after pauses and kills background runs** — if the log stops growing, re-run.

Capture a frame (shot names are in the `_capture_tour` list in `game.gd`):

    LV_CAPTURE=/workspace/shots/vNNN LV_SHOTS=93_ch11_hut xvfb-run -a ... (same command)

Output lands at `/workspace/shots/vNNN/<shot>.png`. Inspect it by eye before sending it anywhere.

## Known bugs (also in KNOWN_BUGS.md — read that file, it has the measurements)

1. **A custom `Camera3D` does not draw the player model** (root cause unknown; measured: model visible, 28 child meshes, projects to screen point 616,417, area empty). Shots that must show Adam use the player's own camera. Shots that show objects use a custom camera and have no Adam in them.
2. **Night lighting is near black** — no night scenes are used anywhere yet.
3. **Unit soldiers do not render at the tower** (open, measured, six placements tried; gameplay unaffected).
4. **The relay hut sits in the hillside shadow** — reads dark in daylight frames.
5. **Gate meeting shot** looks down on the leader and the bare hillside takes the left third.
6. Scatter (grass/trees/bushes/rocks) used to grow inside buildings; closed by one test, `world_builder.is_inside_building(x, z, margin)`, called by every scatter loop. The dense belt around the camp also had a trunk 6.09 m from the relay hut door and 0.65 m from a capture camera; that is now excluded (7 m around the door, 4 m around the station-to-hut walk line).

## Not tested, ever

- **No build has ever run on a real phone.** The APKs were exported and inspected, never installed.
- **No build has ever run on Windows.** The `.exe` was exported, never launched.
- Every claim about gameplay in reports comes from the Linux test chain and inspected frames.

## Builds

- `build/android/lost-valley-ch10.apk` — 81,687,710 bytes
- `build/windows/TheLostValley-ch10.exe` — 134,866,544 bytes
- Permanent copies + `MD5SUMS.txt` + `restore.sh` in `/workspace/releases/ch10/`
- **There is no chapter-eleven build yet.** That is the first job: export both, then save copies under `/workspace/releases/ch11/`.
- Export presets are in `export_presets.cfg`; `build/android` and `build/windows` must exist before exporting.

## Next steps, in order

1. **Build chapter eleven** (Android + Windows), record sizes and md5s, copy to `/workspace/releases/ch11/`.
2. Chapter twelve: the southern settlement comes up the north road. The hook is already written: "لو عايزين نطلع لكم بكرة، بس محتاجين نعرف: مين اللي بيفتح الباب؟" and the unit leader's answer "إحنا".
3. Art pass (blockout-level visuals today): lighting first (the hut shadow, the night), then materials, then props.
4. **Adam's model:** he is ~35 procedural boxes/capsules built in `player.gd::_build_model()` under the `Model` node of `player.tscn`, animated by code (`_process` rotates `Leg0/1`, `ArmL/R`, `ForeL/R`). Replacing him needs a **rigged** model with idle+walk animations; a static mesh would slide like a statue. The collider (capsule 0.34×1.7) is separate and unaffected. If Adam becomes realistic, Elias/Daniel/the unit have to follow or the style breaks.

## Rules this project was built under

- Never claim a build, screenshot or feature exists unless it was produced and inspected.
- A frame must show the thing the panel is talking about, and it must not be hidden behind anything.
- Visual bugs get measured (pixel rects, raycasts, AABBs, projections), not described.
- The test chain only runs from a cleared save; add new TEST blocks in chapter order.

## The eastern road is not walkable, and teleports hid it (measured 2026-12-28, still open)

This is the most dangerous thing in the project for whoever comes next: **every eastern
scene reaches the gate by teleport**, so a road that cannot be walked looks fine.

Measurements (all from the running game, real input, no teleport):
- Adam placed at the road foot (24.4, -63.4), terrain 6.03, pushed forward every physics
  frame: he stops at **(25.96, 8.88, -66.22)**, 4.3 m from the gate and 4.4 m below its
  floor (gate y 13.29). Blocked by `TerrainBody`, because the hillside on the road line
  reaches **48.6 degrees at (28.0, -70.0)** and `floor_max_angle` is 45. Jump peak 0.67 m.
- The bridge deck is built at **y = -0.2** (`deck_y = -1.35 + 1.15`), which is **8.5 m below
  the west road end (terrain 8.3)** and **6.2 m below the east road start (6.0)**, and 1.9 m
  below the riverbed at x = 16. The river cannot be crossed on foot either.
- Story beats that reach the gate do it by teleport: `game.gd` ~1683 puts the player at
  (28, -70), ~1700 at (26, -67.5). Chapter ten's gate scene works because of that line.

What was tried on 2026-12-28 and why it did not land (do not repeat blindly):
1. Carving a switchback into `height_at` (corridor override, fill only). The terrain grid is
   2.5 m (`GRID = 68`) and the road is 2.9 m wide, so the terrain bridges across the corridor
   and puts a 48-degree face on the road. Adam stalled at (23.15, 7.13, -65.29).
2. Raising `GRID` to 170 (1 m cells) did not help: the stall was identical.
3. A separate graded road mesh with its own trimesh collider (fill 0.35 m under it) stalled in
   the same place, because the terrain triangles still crossed the road surface.
4. A smooth S-curve polyline instead of a hairpin got further (y 10.55) but stalled at
   (29.50, 10.55, -67.29). **Root cause: a height field defined as "nearest point on a
   polyline" is discontinuous wherever the path curves** - two nearby points map to arc
   lengths that differ by metres, which on a 27-degree ramp is a one-metre wall.

The fix that should work next: a **height field that is smooth in position**, not in arc
length. A spiral around the gate centre is the natural one: h = h(theta) with r shrinking
from about 10 m to 0 over 200 degrees of arc (about 17 m of run for 7.24 m of climb, 22
degrees), blended by radial distance. Anything with a reversal or a tight bend needs this,
not a corridor.

The project state after this attempt was rolled back to the chapter-eleven archive
(122 TEST lines, 0 FAIL); the bridge is still at y = -0.2 and the east road is still the
40-degree straight ribbon.

## Characters (2026-12-28): Mixamo models in the game
- Adam: `assets/adam_idle_20k.glb` + `_walk_20k` + `_run_20k`, loaded by `player.gd::_load_real_model()`
  behind `USE_REAL_MODEL`. 20,172 tris, 65 bones (`mixamorig7_*`), 1.78 m, scaled to 1.8.
- Elias: `assets/pete_idle/walk/run.glb` via `npc.gd::_build_real_body()` with `model_set = "pete"`
  (65 bones, `mixamorig1_*`, 1.76 m).
- Unit leader + scout: same path with `model_set = "swat"` (9,876 tris, 56 bones, `mixamorig_*`, 1.78 m).
- Measured natural speeds (stride read from the animation itself, foot against hips):
  Adam walk 1.59 / run 2.98 m/s; Pete 1.57 / 2.93; Swat 1.59 / 3.00.
  Game speeds are now WALK 2.1 and RUN 4.6, so the animation rate is speed/natural
  (1.32 and 1.54 for Adam) and the feet do not slide.
- Two traps, both hit and fixed: glTF materials arrive fully metallic (cloth reads flat grey;
  set metallic 0), and the unit soldiers used to be `duplicate()`d from Elias, which copied the
  character but not a playing AnimationPlayer, so they stood in a T-pose in every frame. They are
  now built as their own NPCs.
- Adam's outfit texture is white by design; the earthy tint is applied on the material in
  `player.gd`, two lines, easy to undo.
- The villagers (Daniel, the farmer, the sweep/carry NPCs) are still the blocky placeholder on
  purpose; only Elias, the unit and Adam are real characters.

## Source archive (2026-12-28)
`/workspace/releases/lost-valley-src-2026-12-28.tar.gz` is the project without the character art.
Left out on purpose: `assets/adam_*`, `assets/pete_*`, `assets/swat_*` (the 9 `.glb` files plus
their Diffuse/Normal/Glossiness maps, about 80 MB together), plus `.godot/`, `build/` and the
release keystore (a signing secret; it now lives outside the project at
`/workspace/secrets/release.keystore`, see `SECURITY.md`).
To run the archive without those models, set `const USE_REAL_MODEL := false` in `scripts/player.gd`;
`npc.gd` now checks `ResourceLoader.exists()` for the idle file even when a caller asks for the real
body, so every NPC falls back to the blocky stand-in on its own. Verified on the extracted archive:
`--import` clean, the full 127-line test chain passes with 0 script errors and 0 `text_ok=false`.
Put the model files back in `assets/` and the project runs exactly as it does here.

## Chapter twelve closed (2026-12-28)
The southern delegation is the last chapter beat. Stage 47: Adam reaches the north road, the two
southerners spawn at (-22, -71) and march to (-9, -57) at 1.35 m/s, and the elder's question opens
the panel (`CH12_ASK`). Stage 48 keeps the objective "أهل الجنوب طالعين بكرة. استعد"; talking to the
elder again runs `on_chapter_twelve_end()` → stage 49, `CH12_END`, a banner, the final objective
"خلصت. الوادي رجع على الخريطة، وتقدر تتمشى فيه", a save and a sting.
Measured: march 859 physics frames for the full run; test chain 129 lines, 0 script errors,
0 `text_ok=false`.

## Character slots (2026-12-28)
Five roles now have a model slot; each is a file name in `assets/`, nothing else to edit:
`daniel_idle.glb` (alias `brian`), `martha_idle.glb` (alias `villager1`), `lewis_idle.glb`
(alias `villager2`), `south_elder_idle.glb` (alias `peasantman`), `south_escort_idle.glb`
(alias `leonard`). `npc.gd::_resolve_stem()` tries the role name then the aliases, so the art can
arrive under the Mixamo name. A missing file falls back to the blocky body, no error.
Idle only is enough; walk/run are optional and only play when the files exist.

## Movement test batch (2026-12-28)
`LV_MOVE=1 godot --headless --path . scenes/main.tscn` runs the movement/camera/touch batch and
quits. It prints `MOVE ...` lines with numbers, no pass/fail opinion:
- forward direction: `Input.action_press("ui_up")` for 40 physics frames, displacement dotted with
  the camera forward (must be +1.0); the joystick path is exercised through `hud._input()`, because
  headless has no touch device.
- walls: for Store, Old House, Station, Barn, House2, House3, from the +Z and +X faces, 90 frames
  into the wall; prints the gap to the building box and whether the capsule ended inside it.
- drops: 10 m above four spots, 120 frames, prints the rest height above the terrain and on_floor.
- camera: back 1.2 m from each building, 30 frames, prints the spring arm length and whether the
  camera ended inside the building box.

Result after the fix below: 12/12 wall runs stop outside the box (gap 1.05-1.76 m, the roof overhang
makes the box wider than the wall), 0/6 camera violations, drops rest within -0.07..+0.10 m of the
terrain, joystick moves 1.08 m in 40 frames and drifts 0.01 m after release.

Fixed on the way: the keyboard was inverted. `keys = Vector2(kx, -ky)` made W walk Adam away from
where the camera looks (dot with camera -1.00) while the touch joystick walked him the right way
(+1.00). Now `Vector2(kx, ky)`: both are +1.00.
Also silenced a stray `STORE floor_y=` print that ran in every normal session (now LV_TEST only) and
the two Godot anchor warnings from the HUD bands (offsets instead of size).


## APK size pass (2026-12-29)
- `architectures/armeabi-v7a` is now `false`: the target phone is 64-bit. Saves ~25.5 MB.
- Every character `.glb` now points its textures at shared loose files by `uri` instead of carrying
  its own copy in the binary buffer. 74 embedded images collapsed to 31 files, and 63 duplicate
  loose PNG/JPGs were deleted (45.7 MB of source). Imported `.ctex` went 127 -> 57, `.godot/imported`
  109 MB -> 58 MB. Rendered output is unchanged: mean absolute pixel difference vs the previous build
  is 0.001-0.039 on the elder, camp and Daniel shots (the 0.43 on the player shot is his walk pose
  landing on a different animation frame).
- APK 156.2 MB -> 86.2 MB, exe 209.3 MB -> 164.9 MB. Test chain still 143 lines, 0 script errors.
- Anything under `assets/tex/` is loaded through a built path (`res://assets/tex/<set>/<part>.jpg`),
  so those files are never "unreferenced" and must stay.

## Horse model (Quaternius Animated Animal Pack, CC0)
- The raw glb draws at about twice a real horse: its withers measured 2.95 m in the
  model's own space (checked on screen against markers placed at known heights, not by
  eye). `scripts/horse.gd` scales the model root to `WANT_WITHERS / MODEL_WITHERS`.
- The armature inside the glb carries a 100x scale, so bone origins do NOT convert to
  world metres. A saddle parented to a bone shrank; a saddle placed from the rig bones
  landed metres away. The seat is a plain child placed at a measured height instead:
  `_seat.position = (0, WANT_WITHERS, -0.20)`.
- Rider sits with his hips 0.20 m above the seat (`seat_point() + (0,-0.63,0)`, the
  player origin is at his feet). Legs are folded by `_set_rider_pose()`; there is no
  riding animation in the free pack.
- Riding camera: `pivot.position.y = 1.30` and `spring_length = 4.8` while riding.

## Rider pose (scripts/player.gd `rider_angles`)
Degrees about the bone's own axes; a Vector3 value sets X/Y/Z. Current values put the
thigh forward and down (knee 0.30 m ahead of the hips, 0.34 m below), the knee at 95,
the foot just behind the girth, and the hands at hip height slightly forward.
Sign matters: a negative upleg angle folds the leg BACKWARD (the crouching look).
The saddle is built from shaped pieces in `_build_saddle()` (seat base, pommel, cantle,
two skirts, a torus girth, stirrup straps) on a red blanket.

## AI round (delivered) + saddle girth measured from the mesh
- NPC AI lives in `scripts/npc.gd`: `personality` (empty -> hashed from the name into brave/nervous/greedy/loyal), `armed`, `role` ("police"), `ai_state` (idle/flee/surrender/fight/help/guarded/dead), `hit_by()`, `bump_by()`, `die()`, `_combat_tick()`, `witness_kill()`, `fear_gunshot()`. NPCs are in the group "npc".
- Player combat in `scripts/player.gd`: `attack()` (KEY_F / TouchState.attack_pressed), `shoot()` (KEY_Q / TouchState.shoot_pressed), `take_hit()`, `shove()`, `note_fight()`. HUD strip + touch buttons "هجوم" / "طلقة" in `scripts/hud.gd`.
- Heat/witnesses in `scripts/game.gd`: `heat`, `heat_place`, `heat_saved`, `add_heat()`, `_heat_tick()` (gone after 2 in-game hours, reset on city change, saved in save.cfg with ammo), `drop_purse()` (the purse the NPC held, not a roll), `on_npc_killed()`, `on_gunshot()`, `call_for_help()`, `_spawn_policeman()`.
- Capture knobs: shot flags `fight`/`fight_side`/`kill`/`kill_close`/`heat` in the LV_SHOTS list around line 3480.
- Saddle girth and stirrups are no longer placed at guessed heights: `_place_saddle()` fires a ray up through the belly (`belly=1.01` on the current horse, withers `1.56`) and sets the girth ring to centre `1.285` radius `0.2585`, with the stirrup straps ending at `belly+0.02` and an iron below each. A dark loop floating under the belly means the ray missed and the fallback `sy-0.55` was used.

## Player punch and held weapons (delivered with the AI fixes)
- The player rig (`assets/adam_idle_20k.glb`, bones `mixamorig7_*`) has only idle/walk/run clips. There is no attack clip and none was downloaded: the Mixamo licence question is still open. `scripts/player.gd` poses the punch by hand: `_start_punch()` pauses the AnimationPlayer, `_punch_pose(p)` drives a 0.46 s curve, `_apply_punch()` rotates RightArm/RightForeArm about their own Z axis. Measured: the fist travels 0.559 m forward, 0.338 inward, 0.186 down. `hand_point()` returns the RightHand world position for measuring, and `dev/measure_punch2.gd` sweeps the axes on the raw glb (armZ -90 = punch forward; X rotations only raise or lower the arm).
- Do not rotate the left arm with the same signs as the right: a Z rotation on `larm` throws that arm straight out sideways. Left-arm keys are identity for now.
- `scripts/weapon.gd` builds a pistol from boxes in the hand bone's own frame: +X is forward, +Y points out from the body, +Z is down through the palm. `npc.gd::_hold_weapon()` attaches it through a `BoneAttachment3D` on the right hand. Real-model NPCs find their bones in `_find_hands()`: `_bone_r` used to be detected only in `_build_props()`, which never runs for real models, so armed NPCs held nothing.
- Capture shots added: `arabic` (every AI line rendered through the real label path), `113_weapon` (close-up on the officer's hand), `fight_side` now aims the player at his opponent and waits 15 physics frames so the frame lands on the strike.
- The officer carries the pistol but never fires it yet; his threat is still verbal plus melee.
