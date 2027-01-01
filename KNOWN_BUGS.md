
## Unit soldiers do not render at the tower (open, 2026-12-28)
The two eastern-unit soldiers render fine on the eastern road (frame 59: both visible
standing by the fence). At the tower they never appear in a capture, while Elias, moved
to the same spot in the same frame, does render.
Measured on the soldiers at the tower: 20 MeshInstance3D, each with real geometry
(AABB e.g. 0.13x0.12x0.25), visible = true, visible_in_tree = true, layers = 1,
material alpha = 1, scale = 1, rig at the node's global position.
Tried: six placements (including 0.9 m from the player), building them inside east_unit,
building them in game.gd like Elias/Daniel, duplicating Elias, parenting to the scene
root. The capture is byte-identical (md5 9462dea7...) in every case, while a red test
box added in the same handler does show up (so the capture path reflects live state).
Not fixed. Gameplay is unaffected (marches, dialogue, stage 25 all pass in the test
chain); only the finale framing is missing the two figures.

## Chapter eight relay — placed and fixed (28 Dec)
- The relay hut first sat at z=-96, eleven metres past the terrain edge (WORLD_HALF=85), standing on the water plane.
- Moved to (-24, -70) on the flat shelf measured by a height grid (8-9 m from x=-18..+6, z=-58..-72).
- Footing deepened to 3.6 m so the hut does not float on the slope.
- Dish: paraboloid with analytic normals, rim torus, feed arm, three struts, bracket, mast behind the bowl, plus a small omni light at the horn because the bowl interior faces away from the sun.
- The whole relay sits in the hillside shadow, so the area reads dark in daylight frames. Not fixed yet.

## Custom camera does not draw the player model (open, measured 2026-12-28)
A `Camera3D` created for a screenshot shot does not render the player model, even when
`player.model.visible == true`, the model has 28 child meshes, sits at the expected
position, and projects inside the frustum (measured screen point 616,417 in the gate
shot while that area of the frame is empty ground). The player's own third-person
camera draws him normally (see the village frame). Root cause still unknown; shots that
need Adam in frame must use the player camera, not a custom one.
Related: `model.visible = arm_len > 1.35` hid the player whenever his spring arm
collapsed near a wall, in normal play as well. Threshold lowered to 0.7 m and the camera
now rises more (v_offset 0.55) instead of hiding him.

## Gate meeting shot
`89_unit_at_gate` uses the player camera: Adam in the foreground, the gate ahead, the
unit leader standing on the ground behind the arch. The camera still looks down on him
(the ground behind the gate is higher than where he stands) and the bare hillside takes
the left third of the frame.

## Grass growing inside the station (seen 2026-12-28, frame 131_walk_hut.png)
The station interior shows grass tufts standing on the floor and on the desk edge.
Same class as the tree in the gate arch: scatter is placed without an exclusion around
the station footprint.

## Night lighting is close to black (noted 2026-12-28, frame 133_ch10_end.png)
Evening and night scenes read almost black on a normal screen: the hut scene at chapter
ten's close is barely legible outside the HUD. Anyone playing on a phone in daylight
would see nothing. Needs a minimum ambient level or a brighter night sky before more
night scenes are written.

## East hill behind the village reads as a 40-degree wall (measured 2026-12-28)
The pale slab that appears to float behind the right-hand village houses in the
`02_village_approach` frame is `World/EastRoadMeshEast`, the road up to the east gate.
It is not stray geometry and it is not detached: 588 verts, world y 3.78..14.17,
horizontal run 12.1 m, climb 10.4 m, slope 40.6 degrees. It sits on terrain that is
itself that steep (height_at: 4.07 at (22,-62), 7.15 at (24,-65), 9.48 at (26,-67),
12.18 at (28,-69), 15.40 at (30,-71)). Seen from the village at ~95 m the ribbon reads
as a vertical cream slab standing in the air, because the ridge in front hides its foot.
Fix direction (not done): terrace or switchback the east climb, or replace the road
ribbon with a stair/trail, so nothing at 40 degrees is called a road.

## East gate looks suspended over the ridge (measured 2026-12-28)
The small white frame hanging over the hill in the same frame is `World/EastGate` at
(28.0, 13.29, -70.0), ~99 m from the player camera. It is placed correctly: its lowest
mesh is at y 13.2885 and the terrain under it is 13.2696, 2 cm of footing. It only reads
as floating because its base is hidden behind the ridge and the hillside behind it is
bright. Not a geometry fault; a silhouette/composition problem. Not fixed.

## Grass and scatter inside the village road (seen 2026-12-28, frame 02_village_approach)
Grass tufts stand in the middle of the dirt road through the village and on the village
square, same family as the station-interior grass below. `world_builder.is_inside_building`
covers buildings only; the road and square footprints have no exclusion. Not fixed.

## The east road cannot be walked up (measured 2026-12-28, real input)
Test: Adam placed at the road foot (24.4, -63.4), terrain 6.03, yaw -0.499 (straight up the
road), `move_input` pushed forward every physics frame for 700 frames, no teleporting.
Result: he climbs 2.85 m and **stops at (25.96, 8.88, -66.22)**, which is 4.3 m from the
gate horizontally and 4.4 m below its floor (gate y 13.29). He stays `is_on_floor()`, velocity
goes to zero, and a raycast 2 m ahead at chest height hits `TerrainBody` 1.2 m above his feet.
Cause: the terrain on the road line reaches **48.6 degrees at (28.0, -70.0)**, steeper than the
character's `floor_max_angle` of 45. Jump peak is 0.67 m, so the step cannot be hopped.
Not a collision bug and not stray geometry: the road mesh follows terrain that is too steep.
Why nothing broke yet: the story teleports the player to the gate (game.gd ~1683 `(28, -70)`,
~1700 `(26, -67.5)`), so no chapter depends on walking up.
Fix direction (not done, needs a decision): switchback or ramp the east climb to <= 30 degrees.
The terrain is procedural in `world_builder.gd`, so a local cut/fill is needed rather than
changing the global height function, which would move the station, relay hut and village.

### Same area, same cause: the drop test at (26, -67) never lands (2026-12-28)
The movement batch drops Adam from 10 m at four points. Three land on the terrain and settle
within -0.07..+0.10 m of the ground. The fourth, at **(26, -67)**, ends up not on the floor:
it is on the east-road climb inside this same too-steep band, so the landing point is a slope
steeper than `floor_max_angle` and `is_on_floor()` never becomes true.
Not fixed by decision (the east road is parked). It is recorded here so nobody reads it later
as a collision regression in the player controller.

## RECIPE (not a bug list): how to make the east road walkable, when someone picks it up
Parked on 2026-12-28 by decision. Nothing below is implemented; the project is at the
chapter-eleven archive state. Everything here is measured, not guessed.

Why it matters: every eastern scene reaches the gate by **teleport** (`game.gd` ~1683
`(28, -70)`, ~1700 `(26, -67.5)`), so a road the player cannot walk has never shown up
in play. Any future scene that expects the player to walk east will expose it.

The numbers:
- Gate floor y = 13.29. Road foot at (24.4, -63.4) terrain 6.03. Climb 7.24 m in 7.5 m
  of straight run = 40.6 degrees; the hillside itself reaches **48.6 degrees at
  (28.0, -70.0)**, above `floor_max_angle` 45, so Adam stops at (25.96, 8.88, -66.22),
  4.3 m short and 4.4 m low, blocked by `TerrainBody`.
- Bridge deck is built at **y = -0.2** (`deck_y = -1.35 + 1.15`): 8.5 m below the west
  road end (terrain 8.3), 6.2 m below the east road start (6.0), 1.9 m below the riverbed
  at x = 16. The river cannot be crossed on foot.

Four attempts and where each one died (do not repeat them):
1. Carved switchback in `height_at`, fill only. Terrain grid is 2.5 m (`GRID = 68`) for a
   2.9 m road, so terrain bridges across the corridor and puts a 48-degree face on the
   road. Stalled at (23.15, 7.13, -65.29).
2. `GRID` raised to 170 (1 m cells): identical stall, so resolution is not the cause.
3. Separate graded road mesh with its own trimesh collider, fill 0.35 m beneath it:
   same stall, terrain triangles still cross the road surface.
4. Smooth S-curve instead of a hairpin: got to y 10.55, stalled at (29.50, 10.55, -67.29).

Root cause: **a height field defined as "nearest point on a polyline" is discontinuous
wherever the path curves.** Two nearby points can map to arc lengths metres apart, and a
metre of arc on a 27-degree ramp is a one-metre wall. No corridor width fixes it.

What should work: a height field that is **smooth in position, not in arc length**. A
spiral around the gate centre: h = h(theta), radius shrinking from about 10 m to 0 over
200 degrees (about 17 m of run for 7.24 m of climb = 22 degrees), blended by radial
distance. That is continuous everywhere, needs no corridor, and can be built and tested
in one run. The bridge still has to be raised to the two bank heights (7.75 west at
x = 8.6, 5.78 east at x = 23.4) with piers, as a blockout trestle.

## South elder's arms stayed out to the sides (fixed 2026-12-29)
The Boss model (`assets/south_elder_idle.glb`, 68 bones) stands with his arms out horizontally
while the rest of him is animated. Measured, in this order, so the next person does not repeat it:
1. Bone names vs Brian (Daniel): 68 vs 65; the only extras are `Neck1`, `LeftEye`, `RightEye`;
   no bone missing. No duplicate bone names, one skeleton in the file.
2. Animation tracks: 53 of 53 resolve to existing nodes, 0 unresolved, in both files.
3. In game the arm bones ARE rotated away from rest: `LeftArm` pose (0.624, 0.398, -0.509, 0.440)
   vs rest (-0.043, 0.003, 0.070, 0.997) = 135.6 deg, `RightArm` = 138.4 deg, symmetric.
   The forearm origins sit 0.10 m to the side of the hips and 0.31 m forward, i.e. the bones
   keep the arms near the body.
4. Skin weights are symmetric too: LeftArm 143 / RightArm 149, LeftForeArm 59 / 59,
   LeftHand 78 / RightHand 79, over 10 skinned meshes with 68 binds each.
So the skeleton, the clip and the weights all check out, yet the rendered arms stay in the rest
position: the arm meshes do not follow their bones, which points at the bind pose of this export
rather than at the retargeting code (Daniel, Martha, Lewis and Leonard render correctly through
the same path).
Root cause, measured last: the mesh DOES follow its bones (stop the AnimationPlayer, rotate
`LeftArm` 80 deg by hand -> the arm moves), and the old `Boss_Idle_10k_v2` clip itself poses the
arms out; the file's rest pose is a T-pose. So the clip was wrong, not the skinning, and the same
file also left the elder floating 0.904 m (lowest foot bone y 9.9036 against terrain 9.0000).
Fixed by the clean body-only export `Boss_TPose_v2` (one skin, 68 bones, no clip) plus a borrowed
idle: `npc.gd` falls back to another character's idle and matches bones by name suffix, which
drops the float to 0.086 m and stands the arms down. Old file kept out of the project on purpose:
its clip is the broken one.

## Sun shadow resolution / hard edges (deferred 2026-12-28)
The sun's shadow map is coarse, and the tree canopies are low-poly spheres, so a canopy shadow on
the road has faceted, hard edges. Measured on the Daniel frame at the shop: sun direction
(0.344, -0.713, -0.611), elevation 45.5 deg; the shadow covers 65.5 m2 of ground in view (46.8 m2 of
it the dark core), spanning x -4.7..23.3, z 8.3..17.9. Proven with three controlled frames:
shadow map off -> clean road; the 5 `TreeCanopy0..4` MultiMeshes (48 instances each) hidden -> the
shadow is gone; `BankEast`/`BankWest` hidden -> the road itself disappears and the shadow stays, so
the road ribbon is not the caster.
Not a bug to fix now (Medhat deferred it): the fix is a higher-resolution directional shadow or a
blur pass, and both cost frames on old phones.
