extends SceneTree

func _initialize() -> void:
	call_deferred("_run_smoke_tests")


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error("TERAVEN SMOKE TEST FAILED: " + message)
		return false
	return true


func _run_smoke_tests() -> void:
	var game_script := load("res://scripts/main.gd")
	if not _check(game_script != null, "side-view game script failed to parse"):
		quit(1)
		return

	var icon_texture := load("res://assets/teraven_icon.svg")
	var splash_texture := load("res://assets/teraven_splash.svg")
	if not _check(icon_texture is Texture2D, "custom icon did not import"):
		quit(1)
		return
	if not _check(splash_texture is Texture2D, "side-view title artwork did not import"):
		quit(1)
		return

	var packed_scene := load("res://scenes/main.tscn") as PackedScene
	if not _check(packed_scene != null, "main scene did not load"):
		quit(1)
		return
	var game: Variant = packed_scene.instantiate()
	root.add_child(game)
	await process_frame

	if not _check(game.menu_mode == "title", "title menu did not open"):
		quit(1)
		return
	if not _check(game.terrain.size() == game.COLS * game.ROWS * 2, "triangular underground mesh has the wrong tile count"):
		quit(1)
		return
	if not _check(game.surface_heights.size() == game.COLS + 1, "surface profile was not generated"):
		quit(1)
		return
	var min_surface := 100000.0
	var max_surface := -100000.0
	for h in game.surface_heights:
		min_surface = minf(min_surface, float(h))
		max_surface = maxf(max_surface, float(h))
	if not _check(max_surface - min_surface > 15.0, "surface profile is too flat"):
		quit(1)
		return

	var has_irregular_triangles := false
	for tile in game.terrain:
		var points: PackedVector2Array = tile["points"]
		if points.size() != 3:
			continue
		var a: Vector2 = points[0]
		var b: Vector2 = points[1]
		var c: Vector2 = points[2]
		var ab := a.distance_to(b)
		var bc := b.distance_to(c)
		var ca := c.distance_to(a)
		if absf(ab - bc) > 2.0 or absf(bc - ca) > 2.0:
			has_irregular_triangles = true
			break
	if not _check(has_irregular_triangles, "terrain triangles look too regular"):
		quit(1)
		return

	if not _check(game.settlements.size() == 3, "expected three surface settlements"):
		quit(1)
		return
	if not _check(game.anomalies.size() == 8, "expected eight underground anomalies"):
		quit(1)
		return

	# Mine one real terrain polygon and assert that it becomes open air.
	var mine_id := -1
	for i in range(game.terrain.size()):
		if not game.terrain[i]["removed"] and game.terrain[i]["resource"] == "":
			mine_id = i
			break
	if not _check(mine_id >= 0, "no ordinary soil polygon was generated"):
		quit(1)
		return
	var mine_center: Vector2 = game.terrain[mine_id]["center"]
	game.player_pos = mine_center + Vector2(0.0, -34.0)
	game.mine_tile(mine_id)
	if not _check(game.terrain[mine_id]["removed"], "mining did not remove the selected triangle"):
		quit(1)
		return
	if not _check(game.blocks_dug == 1 and game.stone_stock > 0, "digging counters and material stock were not updated"):
		quit(1)
		return

	# Verify ore and oil are represented by mineable terrain triangles.
	var ore_id := -1
	var oil_id := -1
	for tile in game.terrain:
		if tile["resource"] == "ore" and ore_id < 0:
			ore_id = int(tile["id"])
		if tile["resource"] == "oil" and oil_id < 0:
			oil_id = int(tile["id"])
	if not _check(ore_id >= 0 and oil_id >= 0, "ore and oil seams were not generated"):
		quit(1)
		return
	game.player_pos = game.terrain[ore_id]["center"]
	game.mine_tile(ore_id)
	if not _check(game.ore_stock > 0, "ore seam did not yield ore"):
		quit(1)
		return
	game.player_pos = game.terrain[oil_id]["center"]
	game.mine_tile(oil_id)
	if not _check(game.oil_stock > 0, "oil seam did not yield oil"):
		quit(1)
		return

	# The eight relics still form a campaign with an ending.
	for anomaly in game.anomalies:
		if not anomaly["discovered"]:
			game.player_pos = anomaly["pos"]
			game.scan_nearby()
	if not _check(game.campaign_completed and game.menu_mode == "ending", "all anomalies did not complete the campaign"):
		quit(1)
		return

	# Saving and loading must preserve excavated triangles.
	game.save_game()
	game.credits = 1
	game.terrain[mine_id]["removed"] = false
	if not _check(game.load_game(), "saved expedition did not load"):
		quit(1)
		return
	if not _check(game.terrain[mine_id]["removed"], "excavated triangle was not preserved after loading"):
		quit(1)
		return

	game.start_new_game()
	if not _check(game.menu_mode == "game" and game.blocks_dug == 0, "new expedition did not reset the mine"):
		quit(1)
		return

	print("TERAVEN SIDE-VIEW MINING TESTS PASSED")
	game.queue_free()
	await process_frame
	quit(0)
