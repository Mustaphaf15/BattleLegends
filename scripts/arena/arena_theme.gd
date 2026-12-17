class_name ArenaTheme
extends Resource

## Palette and layer settings of a suspended arena (issue #11). One resource per kingdom:
## the builders (scripts/arena/sky_island.gd, scripts/forest_arena.gd) only read colours
## and strengths from here, so another kingdom is a new .tres, not new code.
## Every value of materials/arenas/elyndor_suspendue.tres is a PROPOSITION (owner to validate).

@export_group("Sky (layer 1)")
## Gradient from the top of the screen down to the horizon, then the void below the island.
@export var sky_top := Color("#0f5f78")
@export var sky_mid := Color("#2fb3b4")
@export var sky_horizon := Color("#c9f5dc")
@export var sky_void := Color("#0b2440")
## Dawn glow (additive), position in view units from the screen centre (x, y up).
@export var sun_color := Color("#fff0b8")
@export var sun_position := Vector2(9.0, 3.2)
@export var sun_radius := 7.5
## Screen fraction (0 = top) of the bright horizon line.
@export_range(0.0, 1.0) var horizon := 0.6

@export_group("Silhouettes (layer 2)")
## Far floating islands and giant trees: close to the horizon colour (aerial perspective).
@export var far_top := Color("#8fd3c6")
@export var far_bottom := Color("#6eb7b9")
## Mid layer, framing the sides only: darker but still desaturated.
@export var mid_top := Color("#3e8f88")
@export var mid_bottom := Color("#2a6476")

@export_group("Mist and light (layers 3-4)")
@export var mist_color := Color(0.86, 0.97, 0.93, 0.55)
@export var void_mist_color := Color(0.5, 0.8, 0.85, 0.3)
## Readability veil: a pale, desaturated haze right behind the fighting zone.
@export var veil_color := Color(0.82, 0.93, 0.9, 0.3)
@export var ray_color := Color(1.0, 0.94, 0.72, 0.1)
@export var light_fall_color := Color(0.6, 1.0, 0.86, 0.5)
## Near layer: dark framing silhouettes in the lower corners (in front of the island).
@export var near_color := Color("#0c2a33")
## Dark hanging canopy along the top edge, behind the fighters: frames the scene and
## gives the HUD (title, health bars) a dark backing.
@export var canopy_frame_top := Color("#0a2430")
@export var canopy_frame_bottom := Color("#1a4a52")

@export_group("Island")
## Walkable tops: clean and light. Sides: dark rock with a bright moss lip.
@export var platform_top := Color("#6dbb4f")
@export var platform_lip := Color("#bdf08a")
@export var platform_side := Color("#2c3656")
@export var platform_bottom := Color("#161b34")
## Underside rock gradient (moss band under the edge, rock, tip) and hanging roots.
@export var rock_moss := Color("#2f6a5a")
@export var rock_top := Color("#4a5c82")
@export var rock_tip := Color("#151834")
@export var root_color := Color("#2b3456")
## Glowing Ether accents of Elyndor (sève-lumière): one main accent + one rare accent.
@export var glow_main := Color("#5ff2dc")
@export var glow_moss := Color("#b8ff8a")
@export var glow_rare := Color("#d65cc8")

@export_group("Island dressing (forest_arena.gd)")
@export var bark := Color("#4a3a4f")
@export var leaves := Color("#4f9c78")
@export var stone := Color("#6f7ea6")
@export var fern := Color("#78c96a")
@export var crystal := Color("#5ff2dc")
@export var firefly := Color("#ffe58a")
@export var magic_light := Color("#bff7d8")

@export_group("Lighting and readability")
@export var key_light := Color("#ffe9c9")
@export var key_energy := 0.95
@export var ambient := Color("#a9dcd4")
@export var ambient_energy := 0.45
## Back light seen only by the fighters (cull mask): a light contour on top edges.
@export var rim_color := Color("#fff3d6")
@export var rim_energy := 1.3
## Dark ink outline drawn around the fighters (material_overlay, grown back faces).
@export var outline_color := Color("#08111f")
@export var outline_width := 0.035

@export_group("Luna rescue (#48)")
## Geometry of Luna's rescue on this arena (read by scripts/world/luna_rescue.gd), since
## the threshold and the path depend on the island. Same values as before #48 for Elyndor.
## Feet height (world y) under which Luna catches a falling fighter.
@export var luna_fall_threshold_y := -2.2
## Lift column, at this distance outside the main platform edge (m).
@export var luna_column_margin := 1.8
## Release point: this far inside the edge (m)...
@export var luna_release_inset := 1.2
## ... and this high above the main platform (m).
@export var luna_release_height := 1.4
