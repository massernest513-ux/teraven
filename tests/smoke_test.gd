extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> bool:
	if not ok:
		push_error("TERAVEN TEST FAILED: " + message)
	return ok


func _run() -> void:
	var game_script := load("res://scripts/main.gd")
	if not _check(game_script != null, "game script did not parse"):
		quit(1)
		return
	var icon_tex := load("res://assets/teraven_icon.svg")
	var splash_tex := load("res://assets/teraven_splash.svg")
	var cloud_atlas := load("res://cloud.png")
	if not _check(icon_tex is Texture2D and splash_tex is Texture2D and cloud_atlas is Texture2D, "visual assets did not import"):
		quit(1)
		return
	var packed := load("res://scenes/main.tscn") as PackedScene
	if not _check(packed != null, "main scene did not load"):
		quit(1)
		return
	var game: Variant = packed.instantiate()
	root.add_child(game)
	await process_frame
	if not _check(game.screen == "title", "title screen did not show"):
		quit(1)
		return
	if not _check(game.seed_input == str(game.seed_value) and game.seed_editing == false, "seed entry was not initialized"):
		quit(1)
		return
	if not _check(game.title_art != null, "menu world preview fallback asset missing"):
		quit(1)
		return
	var title_anim_before: float = game.anim
	game._process(0.5)
	if not _check(is_equal_approx(game.anim, title_anim_before), "title menu world animation did not freeze"):
		quit(1)
		return
	var menu_rects: Array[Rect2] = []
	for i in range(4):
		menu_rects.append(Rect2(115, 338 + float(i) * 62.0, 415, 48))
	for i in range(menu_rects.size()):
		for j in range(i + 1, menu_rects.size()):
			if not _check(not menu_rects[i].intersects(menu_rects[j]), "title menu buttons overlap"):
				quit(1)
				return
	if not _check(Rect2(225, 276, 305, 32).intersects(menu_rects[0]) == false, "seed field overlaps first button"):
		quit(1)
		return
	var hud_rects: Array[Rect2] = [
		Rect2(890, 12, 110, 56), Rect2(1010, 12, 130, 56), Rect2(1150, 12, 120, 56)
	]
	for i in range(hud_rects.size()):
		for j in range(i + 1, hud_rects.size()):
			if not _check(not hud_rects[i].intersects(hud_rects[j]), "HUD buttons overlap"):
				quit(1)
				return
	var font: Font = ThemeDB.fallback_font
	if not _check(font.get_string_size("BETA 1.3.3", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x <= 220.0, "version label is clipped"):
		quit(1)
		return
	if not _check(font.get_string_size("НОВАЯ ЭКСПЕДИЦИЯ", HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x <= 377.0, "title button text is clipped"):
		quit(1)
		return
	if not _check(font.get_string_size("В ГЛАВНОЕ МЕНЮ", HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x <= 342.0, "pause button text is clipped"):
		quit(1)
		return
	if not _check(font.get_string_size("Выработать пласт перед персонажем", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x <= 340.0, "help description is clipped"):
		quit(1)
		return
	if not _check(game.points.size() > 33000, "expanded random point cloud too small"):
		quit(1)
		return
	if not _check(game.faces.size() > 60000, "dense Delaunay faces missing"):
		quit(1)
		return
	if not _check(game.point_alive.size() == game.points.size(), "point state length mismatch"):
		quit(1)
		return
	if not _check(game.point_faces.size() == game.points.size(), "point-face adjacency missing"):
		quit(1)
		return
	if not _check(game.surface.size() > 1000, "high-resolution surface contour missing"):
		quit(1)
		return
	if not _check(game.environment_atlas != null and game.sky_gradient_texture != null, "cloud atlas or cached sky texture failed to initialize"):
		quit(1)
		return
	if not _check(game.sky_gradient_textures.size() == 32 and game.DAY_LENGTH >= 600.0, "day/night cycle is still too short or sky palette cache was not created"):
		quit(1)
		return
	game.day_clock = 180.0
	game.update_sky_gradient()
	var day_sky_index: int = game.sky_phase_index
	if not _check(game.daylight_strength() > 0.95, "daytime illumination is not bright enough"):
		quit(1)
		return
	game.day_clock = 516.0
	game.update_sky_gradient()
	if not _check(game.sky_phase_index != day_sky_index and game.daylight_strength() < 0.05, "night phase did not become dark"):
		quit(1)
		return
	game.day_clock = game.DAY_LENGTH * (8.5 / 32.0)
	game.update_sky_gradient()
	if not _check(absf(game.sky_gradient_blend - 0.5) < 0.02 and game.sky_gradient_next_texture != null, "sky gradient does not smoothly blend between cached palettes"):
		quit(1)
		return
	game.day_clock = 150.0
	game.update_sky_gradient()
	game.update_camera()
	if not _check(absf((game.player.y - game.camera.y) - game.CAMERA_PLAYER_SCREEN_Y) < 1.0, "camera does not keep the explorer below screen center"):
		quit(1)
		return
	if not _check(game.camera.y < 0.0, "surface camera does not reveal additional sky above the terrain"):
		quit(1)
		return
	var atlas_image: Image = game.environment_atlas.get_image()
	if not _check(atlas_image.get_width() == 588 and atlas_image.get_height() == 474, "cloud atlas dimensions changed unexpectedly"):
		quit(1)
		return
	if not _check(atlas_image.get_format() == Image.FORMAT_RGBA8, "cloud atlas was not converted to an alpha-capable RGBA format"):
		quit(1)
		return
	var transparent_matte: Color = atlas_image.get_pixel(580, 470)
	if not _check(transparent_matte.a < 0.05, "blue atlas background is still opaque after chroma keying"):
		quit(1)
		return
	var opaque_crown: Color = atlas_image.get_pixel(100, 70)
	if not _check(opaque_crown.a > 0.95, "opaque tree artwork was damaged while removing the atlas background"):
		quit(1)
		return
	if not _check(game.atlas_keyed_pixel_count > 10000, "blue atlas key color was not removed from the sprite sheet"):
		quit(1)
		return
	if not _check(game.atlas_black_keyed_pixel_count > 0, "black atlas background was not made transparent"):
		quit(1)
		return
	if not _check(game.atlas_image_pixel_is_background(Color(0.0, 0.0, 0.0, 1.0)) and game.atlas_image_pixel_is_background(Color(0.0, 0.0, 1.0, 1.0)), "blue and black background keys are not both recognized"):
		quit(1)
		return
	if not _check(game.grass_patches.size() > 100, "layered grass sprite cache is too sparse"):
		quit(1)
		return
	if not _check(game.PLAYER_W < 8.0, "player collision width was not tightened to the drawn silhouette"):
		quit(1)
		return
	if not _check(game.render_chunk_faces.size() == game.BUCKET_COLS * game.BUCKET_ROWS, "render chunk grid was not created"):
		quit(1)
		return
	var chunk_faces := 0
	var live_mesh_chunks := 0
	for chunk_id in range(game.render_chunk_faces.size()):
		chunk_faces += game.render_chunk_faces[chunk_id].size()
		if game.render_chunk_meshes[chunk_id] != null:
			live_mesh_chunks += 1
	if not _check(chunk_faces == game.faces.size() and live_mesh_chunks > 200, "terrain faces were not batched into persistent chunk meshes"):
		quit(1)
		return
	# Exercise an upward-facing surface segment without jumping. The collision
	# solver should follow the ground rather than collide with the hill as a wall.
	var uphill_x := -1.0
	for i in range(8, game.surface.size() - 8):
		var candidate_x: float = game.surface[i].x
		if game.surface_y(candidate_x + 4.0) < game.surface_y(candidate_x) - 0.25 and game.surface_supported(candidate_x) and game.surface_supported(candidate_x + 4.0):
			uphill_x = candidate_x
			break
	if not _check(uphill_x >= 0.0, "no supported uphill surface segment was found"):
		quit(1)
		return
	game.player = Vector2(uphill_x, game.surface_y(uphill_x) - float(game.PLAYER_H - 1))
	game.velocity = Vector2(120.0, 0.0)
	game.grounded = true
	game._physics(0.02)
	if not _check(game.player.x > uphill_x and game.grounded, "explorer failed to walk uphill without jumping"):
		quit(1)
		return
	var expected_ground_y: float = game.surface_y(game.player.x) - float(game.PLAYER_H - 1)
	if not _check(absf(game.player.y - expected_ground_y) < 1.0, "explorer feet detached from the uphill surface"):
		quit(1)
		return
	# A buffered jump should trigger on contact even if the input arrives between frames.
	var jump_x: float = game.surface[120].x
	game.player = Vector2(jump_x, game.surface_y(jump_x) - float(game.PLAYER_H - 1))
	game.velocity = Vector2.ZERO
	game.grounded = true
	game.coyote_time = 0.0
	game.jump_buffer_time = game.JUMP_BUFFER_DURATION
	var jump_start_y: float = game.player.y
	game._physics(1.0 / 60.0)
	if not _check(game.velocity.y < -game.JUMP * 0.8 and game.player.y < jump_start_y and not game.grounded, "buffered surface jump did not trigger"):
		quit(1)
		return
	# Coyote time permits a jump just after leaving a ledge.
	game.grounded = false
	game.coyote_time = game.COYOTE_DURATION
	game.jump_buffer_time = game.JUMP_BUFFER_DURATION
	game.velocity = Vector2.ZERO
	game.player = Vector2(jump_x + 60.0, game.surface_y(jump_x + 60.0) - float(game.PLAYER_H - 1) - 4.0)
	game._physics(1.0 / 60.0)
	if not _check(game.velocity.y < -game.JUMP * 0.8, "coyote-time jump did not trigger"):
		quit(1)
		return

	var min_y := 100000.0
	var max_y := -100000.0
	var brown_count := 0
	var speck_count := 0
	var hidden_resource_faces := 0
	var variant_counts := {}
	var irregular := false
	var total_face_area := 0.0
	var textured_faces := 0
	for face in game.faces:
		var ids: PackedInt32Array = face["vertices"]
		if not _check(ids.size() == 3, "non-triangle face in mesh"):
			quit(1)
			return
		if face["specks"].size() > 0:
			textured_faces += 1
			speck_count += 1
		if face["resource"] != "" and not face["revealed"]:
			hidden_resource_faces += 1
		if face["resource"] == "ore":
			variant_counts[String(face["resource_variant"])] = int(variant_counts.get(String(face["resource_variant"]), 0)) + 1
		var col: Color = face["color"]
		if col.r > col.g * 0.9 and col.g > col.b * 0.75:
			brown_count += 1
		var a: Vector2 = game.points[ids[0]]
		var b: Vector2 = game.points[ids[1]]
		var c: Vector2 = game.points[ids[2]]
		var ab := a.distance_to(b)
		var bc := b.distance_to(c)
		var ca := c.distance_to(a)
		total_face_area += absf(game.cross(b - a, c - a)) * 0.5
		if absf(ab - bc) > 5.0 or absf(bc - ca) > 5.0:
			irregular = true
	for h in game.surface_heights:
		min_y = minf(min_y, float(h))
		max_y = maxf(max_y, float(h))
	if not _check(max_y - min_y > 15.0, "surface is too flat"):
		quit(1)
		return
	if not _check(irregular, "mesh triangles are too regular"):
		quit(1)
		return
	if not _check(float(brown_count) / float(game.faces.size()) > 0.95, "face colors are not brown"):
		quit(1)
		return
	if not _check(float(speck_count) / float(game.faces.size()) > 0.16, "sparse decorative flecks are missing"):
		quit(1)
		return
	if not _check(float(textured_faces) / float(game.faces.size()) > 0.16, "sparse procedural face accents are missing"):
		quit(1)
		return
	var mean_area := total_face_area / float(game.faces.size())
	if not _check(mean_area < 700.0, "triangles are not about eight times smaller by area"):
		quit(1)
		return
	if not _check(game.WORLD_W > 8000.0 and game.WORLD_BOTTOM > 3500.0, "world dimensions were not expanded"):
		quit(1)
		return
	if not _check(game.towns.size() == 3 and game.anomalies.size() == 8 and game.trees.size() > 100, "towns, trees or anomalies missing"):
		quit(1)
		return
	if not _check(hidden_resource_faces > 900, "mineral deposits are visible before excavation"):
		quit(1)
		return
	if not _check(variant_counts.size() == 6, "six different mineral types were not generated"):
		quit(1)
		return
	if not _check(game.grass_blades_by_point.size() == game.surface.size(), "grass cache does not match the surface"):
		quit(1)
		return
	if not _check(game.grass_blades.size() > 2500, "procedural grass density is too low"):
		quit(1)
		return
	if not _check(game.TURF_BAND_HEIGHT >= 3.0 and game.TURF_BAND_HEIGHT <= 5.0, "turf mat is too blocky"):
		quit(1)
		return
	var tallest_blade := 0.0
	for local_blades in game.grass_blades_by_point:
		for blade in local_blades:
			tallest_blade = maxf(tallest_blade, float(blade["height"]))
	if not _check(tallest_blade >= 5.0 and tallest_blade <= 11.0, "grass blades are not shaped like visible grass"):
		quit(1)
		return
	game.seed_input = "685720819"
	game.seed_editing = true
	if not _check(game.seed_caret_x() > 238.0 and game.seed_caret_x() < 515.0, "seed caret position is not inside the field"):
		quit(1)
		return
	var has_slope := false
	for town in game.towns:
		if absf(game.surface_angle(float(town["pos"].x) + 60.0)) > 0.012:
			has_slope = true
			break
	if not _check(has_slope, "slope-following house rotation data is missing"):
		quit(1)
		return
	if not _check(FileAccess.file_exists("res://assets/teraven_icon.ico"), "Windows executable icon is missing"):
		quit(1)
		return

	var target := -1
	for id in range(game.points.size()):
		if game.point_alive[id] != 0 and game.point_faces[id].size() >= 3 and absf(game.points[id].y - game.surface_y(game.points[id].x)) < 26.0:
			var soft := true
			for face_id in game.point_faces[id]:
				if game.faces[face_id]["hardness"] > 1:
					soft = false
			if soft:
				target = id
				break
	if not _check(target >= 0, "no mineable vertex found"):
		quit(1)
		return
	var affected: Array = []
	for face_id in game.point_faces[target]:
		if not game.faces[face_id]["mined"]:
			affected.append(face_id)
	var linked: Array = game.point_links[target].duplicate()
	var original_link_count: int = game.point_links[target].size()
	var tree_root_x: float = game.points[target].x
	var anchored_tree := {"pos": Vector2(tree_root_x, game.surface_y(tree_root_x))}
	if not _check(game.tree_is_grounded(anchored_tree), "tree root anchor was not initialized"):
		quit(1)
		return
	# Test depenetration while the incident soil faces are still solid.
	var embedded_player := Vector2.ZERO
	var found_overlap := false
	for face_id in affected:
		var face_center: Vector2 = game.faces[face_id]["center"]
		for offset_y in [0.0, 4.0, 8.0, 12.0, 16.0]:
			var sample_player := face_center + Vector2(0.0, offset_y)
			if game.body_solid(sample_player):
				embedded_player = sample_player
				found_overlap = true
				break
		if found_overlap:
			break
	if not _check(found_overlap, "could not find a solid wall sample for the ejection test"):
		quit(1)
		return
	game.player = embedded_player
	game.velocity = Vector2(90.0, -180.0)
	game.grounded = false
	if not _check(game.resolve_body_overlap() and not game.body_solid(game.player), "explorer remained embedded in terrain after wall ejection"):
		quit(1)
		return
	game.player = game.points[target]
	game.mine_point(target)
	if not _check(game.point_alive[target] != 0, "mining deleted a mesh vertex instead of recoloring its faces"):
		quit(1)
		return
	if not _check(game.point_links[target].size() == original_link_count, "mining destroyed the mesh topology"):
		quit(1)
		return
	if not _check(game.tree_is_grounded(anchored_tree), "tree disappeared when soil beneath its anchored root was mined"):
		quit(1)
		return
	for face_id in affected:
		if not _check(game.faces[face_id]["mined"], "an incident face was not recolored as mined"):
			quit(1)
			return
		var mined_color: Color = game.mined_face_color(game.faces[face_id])
		if not _check(absf(mined_color.r - mined_color.g) < 0.10 and mined_color.r < 0.55, "mined faces are not slate grey"):
			quit(1)
			return
	for neighbor in linked:
		if not _check(game.point_links[neighbor].has(target), "neighbor link disappeared after excavation"):
			quit(1)
			return
	if not _check(game.dug_faces == affected.size(), "dig counter mismatch"):
		quit(1)
		return

	game.drill_level = 3
	var ore_mined := false
	for face in game.faces:
		if face["resource"] != "ore" or face["mined"]:
			continue
		var ids: PackedInt32Array = face["vertices"]
		for id in ids:
			if game.point_alive[id] != 0:
				game.player = game.points[id]
				var before: int = int(game.ore)
				game.mine_point(id)
				if game.ore > before:
					ore_mined = true
				break
		if ore_mined:
			break
	if not _check(ore_mined, "ore face could not be mined"):
		quit(1)
		return

	var oil_mined := false
	for face in game.faces:
		if face["resource"] != "oil" or face["mined"]:
			continue
		var ids: PackedInt32Array = face["vertices"]
		for id in ids:
			if game.point_alive[id] != 0:
				game.player = game.points[id]
				var before: int = int(game.oil)
				game.mine_point(id)
				if game.oil > before:
					oil_mined = true
				break
		if oil_mined:
			break
	if not _check(oil_mined, "oil face could not be mined"):
		quit(1)
		return

	for i in range(game.anomalies.size()):
		var anomaly: Dictionary = game.anomalies[i]
		if not anomaly["exposed"]:
			var face_id: int = anomaly["face_id"]
			var ids: PackedInt32Array = game.faces[face_id]["vertices"]
			for id in ids:
				if game.point_alive[id] != 0:
					game.player = game.points[id]
					game.mine_point(id)
					break
		game.player = anomaly["pos"]
		game.scan_anomaly()
	if not _check(game.completed and game.screen == "ending", "campaign ending did not trigger"):
		quit(1)
		return

	# Cloud-bank fog is one continuous underground texture, revealed with a
	# soft warped boundary and stored permanently in the save.
	game.player = Vector2(game.WORLD_W * 0.5, game.surface_y(game.WORLD_W * 0.5) + 240.0)
	if not _check(game.fog_texture != null and game.fog_image != null, "continuous cave fog texture did not initialize"):
		quit(1)
		return
	if not _check(game.fog_revealed.size() == game.FOG_COLS * game.FOG_ROWS and game.FOG_PIXEL_WORLD <= 8.0, "fog reveal mask is too coarse and will show cell blocks"):
		quit(1)
		return
	game.fog_revealed.fill(0)
	var fog_col := clampi(int(floor(game.player.x / game.FOG_PIXEL_WORLD)), 0, game.FOG_COLS - 1)
	var fog_row := clampi(int(floor(game.player.y / game.FOG_PIXEL_WORLD)), 0, game.FOG_ROWS - 1)
	var nearby_fog_id: int = game.fog_cell_id(fog_col, fog_row)
	if not _check(game.fog_base_alpha[nearby_fog_id] > 140, "unexplored underground has insufficient fog density"):
		quit(1)
		return
	if not _check(game.update_fog_reveal(), "nearby fog did not uncover when explorer approached"):
		quit(1)
		return
	if not _check(game.fog_revealed[nearby_fog_id] > 200, "nearby fog texels were not smoothly revealed"):
		quit(1)
		return
	var distant_fog_id: int = game.fog_cell_id(0, 0)
	if not _check(game.fog_revealed[distant_fog_id] == 0, "fog was removed outside the explorer's discovery radius"):
		quit(1)
		return
	var edge_col := clampi(int(floor((game.player.x + game.FOG_REVEAL_RADIUS) / game.FOG_PIXEL_WORLD)), 0, game.FOG_COLS - 1)
	var edge_fog_id: int = game.fog_cell_id(edge_col, fog_row)
	if not _check(game.fog_revealed[edge_fog_id] > 0 and game.fog_revealed[edge_fog_id] < 255, "fog reveal has no soft feathered edge"):
		quit(1)
		return
	if not _check(is_equal_approx(game.MAX_SURFACE_GRADE, 0.95), "the 95 percent uphill grade limit is not active"):
		quit(1)
		return
	var old_surface: PackedVector2Array = game.surface
	game.surface = PackedVector2Array([Vector2(0, 200), Vector2(8, 193), Vector2(16, 183)])
	if not _check(game.surface_step_is_walkable(0.0, 8.0) and not game.surface_step_is_walkable(8.0, 16.0), "uphill solver did not enforce the 95 percent maximum grade"):
		game.surface = old_surface
		quit(1)
		return
	game.surface = old_surface
	if not _check(absf(game.SPEED - 220.0 / 1.5) < 0.1 and absf(game.JUMP - 430.0 / sqrt(2.0)) < 0.2, "movement speed or jump height was not reduced by the requested amount"):
		quit(1)
		return
	game.aim_direction = Vector2.LEFT
	game.update_character_facing(120.0)
	if not _check(game.facing > 0.0, "explorer did not turn into the direction of travel while moving"):
		quit(1)
		return
	game.update_character_facing(0.0)
	if not _check(game.facing < 0.0, "explorer did not return to mouse aim after stopping"):
		quit(1)
		return

	# Mouse clicks outside interaction range must not start an automatic walk.
	game.screen = "game"
	var still_x: float = game.WORLD_W * 0.5
	game.player = Vector2(still_x, game.surface_y(still_x) - float(game.PLAYER_H - 1) - 80.0)
	game.grounded = false
	game.move_target = still_x + 180.0
	game.velocity = Vector2.ZERO
	game._process(0.02)
	if not _check(game.move_target == game.NO_TARGET and absf(game.player.x - still_x) < 0.01 and absf(game.velocity.x) < 0.01, "unreachable target still moves the explorer automatically"):
		quit(1)
		return
	game.screen = "ending"

	game.save_game()
	var persistent_face := int(affected[0])
	if not _check(game.load_game(), "save could not be loaded"):
		quit(1)
		return
	if not _check(game.point_alive[target] != 0 and game.faces[persistent_face]["mined"], "mined face state or mesh topology was not restored"):
		quit(1)
		return
	if not _check(game.fog_revealed[nearby_fog_id] > 200, "discovered fog area was not restored from the save"):
		quit(1)
		return
	if not _check(game.fog_revealed[distant_fog_id] == 0, "unexplored fog was incorrectly cleared by save/load"):
		quit(1)
		return
	var mined_center: Vector2 = game.faces[persistent_face]["center"]
	if not _check(not game.solid_at(mined_center), "mined cave face still blocks the explorer"):
		quit(1)
		return
	# Force a camera view below the surface so the underground backing, lantern,
	# mined-face palette, tree support checks and cave renderer are exercised.
	var cave_x: float = game.WORLD_W * 0.5
	game.player = Vector2(cave_x, game.surface_y(cave_x) + 300.0)
	game.camera = Vector2(clampf(cave_x - 640.0, 0.0, game.WORLD_W - game.VIEW.x), game.player.y - 400.0)
	game.screen = "game"
	game.queue_redraw()
	await process_frame
	await process_frame
	if not _check(game.last_rendered_chunks > 0 and game.last_rendered_faces > 0, "terrain mesh chunks were not submitted to the renderer"):
		quit(1)
		return
	if not _check(game.last_rendered_faces > game.last_rendered_chunks * 10, "terrain renderer did not batch faces into larger meshes"):
		quit(1)
		return
	# Simulate a beta 1.1.3 save and verify that deleted vertices are migrated
	# into retained grey faces without losing the player's economy or day.
	var new_save_absolute: String = ProjectSettings.globalize_path(game.SAVE_PATH)
	if FileAccess.file_exists(game.SAVE_PATH):
		DirAccess.remove_absolute(new_save_absolute)
	var legacy_cfg := ConfigFile.new()
	legacy_cfg.set_value("game", "seed", game.seed_value)
	legacy_cfg.set_value("game", "credits", 77)
	legacy_cfg.set_value("game", "ore", 13)
	legacy_cfg.set_value("game", "day", 4)
	legacy_cfg.set_value("world", "removed_points", PackedInt32Array([target]))
	legacy_cfg.set_value("player", "position", game.points[target])
	var legacy_save_error: int = legacy_cfg.save(game.LEGACY_SAVE_PATH)
	if not _check(legacy_save_error == OK, "legacy save fixture could not be written"):
		quit(1)
		return
	if not _check(game.load_game(), "legacy beta 1.1.3 save could not be migrated"):
		quit(1)
		return
	if not _check(game.point_alive[target] != 0 and game.credits == 77 and game.ore == 13 and game.day == 4, "legacy migration lost player progress or mesh vertices"):
		quit(1)
		return
	for face_id in game.point_faces[target]:
		if not _check(game.faces[face_id]["mined"], "legacy removed vertex did not become a mined cave face"):
			quit(1)
			return
	if not _check(FileAccess.file_exists(game.SAVE_PATH), "legacy save was not rewritten in the new format"):
		quit(1)
		return
	game.start_game()
	if not _check(game.screen == "game" and game.dug_faces == 0, "new expedition did not reset excavation"):
		quit(1)
		return

	print("TERAVEN CAVE GEOLOGY, SAVE MIGRATION, TREE SUPPORT AND ANIMATION TESTS PASSED")
	game.queue_free()
	await process_frame
	quit(0)
