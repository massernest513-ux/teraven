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
	if not _check(game_script != null, "main game script failed to parse or load"):
		quit(1)
		return

	var icon_texture := load("res://assets/teraven_icon.svg")
	if not _check(icon_texture is Texture2D, "custom application icon did not import"):
		quit(1)
		return

	var splash_texture := load("res://assets/teraven_splash.svg")
	if not _check(splash_texture is Texture2D, "title artwork did not import"):
		quit(1)
		return

	var packed_scene := load("res://scenes/main.tscn") as PackedScene
	if not _check(packed_scene != null, "main scene did not load"):
		quit(1)
		return

	var game: Variant = packed_scene.instantiate()
	root.add_child(game)
	await process_frame

	if not _check(game.campaign_completed == false, "new world should start with an incomplete campaign"):
		quit(1)
		return
	if not _check(game.menu_mode == "title", "title menu did not open on startup"):
		quit(1)
		return
	if not _check(game.title_texture is Texture2D, "title screen has no artwork texture"):
		quit(1)
		return
	if not _check(game.terrain.size() == 780, "expected 780 triangular terrain patches"):
		quit(1)
		return
	if not _check(game.resources.size() == 68, "expected 68 resource deposits"):
		quit(1)
		return
	if not _check(game.anomalies.size() == 8, "expected 8 anomalies"):
		quit(1)
		return
	if not _check(game.settlements.size() >= 3 and game.settlements.size() <= 5, "settlement count outside 3-5"):
		quit(1)
		return

	for town in game.settlements:
		if not _check(town["houses"] >= 2 and town["houses"] <= 5, "house count outside 2-5"):
			quit(1)
			return
		if not _check(town["people"].size() >= 2 and town["people"].size() <= 5, "resident count outside 2-5"):
			quit(1)
			return

	# Exercise the core game loop, not just scene loading.
	game.player_pos = game.resources[0]["pos"]
	game.extract_nearby()
	if not _check(game.ore_stock + game.oil_stock == 1, "nearby extraction did not add one resource"):
		quit(1)
		return

	game.player_pos = game.anomalies[0]["pos"]
	game.scan_nearby()
	if not _check(game.relics == 1, "anomaly scan did not award a relic"):
		quit(1)
		return

	game.player_pos = game.settlements[0]["pos"]
	game.ore_stock = 1
	var old_credits: int = game.credits
	game.trade_at_settlement()
	if not _check(game.credits > old_credits and game.ore_stock == 0, "settlement trade did not pay out"):
		quit(1)
		return

	game.credits = 321
	game.save_game()
	game.credits = 1
	if not _check(game.load_game(), "save file could not be loaded"):
		quit(1)
		return
	if not _check(game.credits == 321, "saved credits were not restored"):
		quit(1)
		return

	# Complete the short campaign by locating every remaining anomaly.
	for anomaly in game.anomalies:
		if not anomaly["discovered"]:
			game.player_pos = anomaly["pos"]
			game.scan_nearby()
	if not _check(game.campaign_completed, "finding all anomalies did not complete the campaign"):
		quit(1)
		return
	if not _check(game.menu_mode == "ending", "campaign completion did not open the ending screen"):
		quit(1)
		return

	# Verify replay starts a fresh, playable valley.
	game.start_new_game()
	if not _check(game.menu_mode == "game" and not game.campaign_completed, "new expedition did not reset the campaign"):
		quit(1)
		return

	print("TERAVEN SMOKE TESTS PASSED")
	game.queue_free()
	await process_frame
	quit(0)
