extends Node2D
## TERAVEN — original procedural exploration and resource-trading game.
## All graphics, terrain, characters, and sound are generated in GDScript.
## No downloaded art, audio, or copied game assets are used.

const VIEW_SIZE := Vector2(1280.0, 720.0)
const MAP_RECT := Rect2(40.0, 104.0, 1200.0, 520.0)
const GRID_COLS := 30
const GRID_ROWS := 13
const CELL_W := 40.0
const CELL_H := 40.0
const PLAYER_SPEED := 172.0
const SAVE_PATH := "user://teraven_save.cfg"
const NO_TARGET := Vector2(-1000.0, -1000.0)

const NAME_POOL := [
	"Ari", "Mira", "Tomas", "Edda", "Niko", "Lena", "Oren", "Vera",
	"Soren", "Ilya", "Kira", "Marek", "Dalia", "Runa", "Finn", "Alma",
	"Theo", "Juno", "Boris", "Elin", "Sella", "Ravi", "Nell", "Orin"
]
const TOWN_NAMES := [
	"Mosswell", "Amber Hollow", "Quiet Ridge", "Ferncross",
	"Lowhaven", "Duskfield", "Pineglass", "Elderbrook"
]
const TERRAIN_COLORS := [
	Color("#496b52"), Color("#65815a"), Color("#71855d"),
	Color("#a18a62"), Color("#7d887d"), Color("#6a7f91"),
	Color("#506b69"), Color("#887b9a"), Color("#87956d")
]
const MOUNTAIN_COLORS := [
	Color("#414b57"), Color("#56616d"), Color("#65717a")
]

var rng := RandomNumberGenerator.new()
var terrain: Array = []
var grass_marks: Array = []
var resources: Array = []
var settlements: Array = []
var anomalies: Array = []

var player_pos := Vector2(640.0, 380.0)
var move_target := NO_TARGET
var selected_resource_index := -1
var selected_settlement_index := -1
var selected_anomaly_index := -1

var seed_value := 0
var credits := 35
var ore_stock := 0
var oil_stock := 0
var relics := 0
var tool_level := 1
var day_number := 1
var day_clock := 0.0
var animation_time := 0.0

var contract_kind := "ore"
var contract_goal := 5
var contract_progress := 0
var contract_reward := 40

var selected_message := "Добро пожаловать в Терравен. Исследуй долину."
var audio_player: AudioStreamPlayer
var menu_mode := "title"
var menu_return_to := "title"
var menu_selection := 0
var has_save := false
var campaign_completed := false
var title_texture: Texture2D
var trees: Array = []


func _ready() -> void:
	audio_player = AudioStreamPlayer.new()
	audio_player.volume_db = -5.0
	add_child(audio_player)
	title_texture = load("res://assets/teraven_splash.svg") as Texture2D
	has_save = load_game()
	if not has_save:
		generate_world()
		start_contract()
	menu_mode = "title"
	queue_redraw()


func _process(delta: float) -> void:
	animation_time += delta
	if menu_mode != "game":
		queue_redraw()
		return
	day_clock += delta
	if day_clock >= 90.0:
		day_clock -= 90.0
		day_number += 1
		selected_message = "Наступил день %d. Рыночные цены изменились." % day_number
		play_tone(420.0, 0.15)
		save_game()

	var direction := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		direction.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		direction.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		direction.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		direction.y += 1.0

	if direction.length_squared() > 0.0:
		move_target = NO_TARGET
		player_pos += direction.normalized() * PLAYER_SPEED * (1.0 + float(tool_level - 1) * 0.08) * delta
	elif move_target != NO_TARGET:
		var travel := move_target - player_pos
		var distance := travel.length()
		if distance <= 4.0:
			move_target = NO_TARGET
		else:
			var step := minf(PLAYER_SPEED * delta, distance)
			player_pos += travel / distance * step

	player_pos.x = clampf(player_pos.x, MAP_RECT.position.x + 12.0, MAP_RECT.end.x - 12.0)
	player_pos.y = clampf(player_pos.y, MAP_RECT.position.y + 12.0, MAP_RECT.end.y - 12.0)
	queue_redraw()


func generate_world(forced_seed: int = -1) -> void:
	if forced_seed < 0:
		rng.randomize()
		seed_value = int(rng.randi())
	else:
		seed_value = forced_seed
	rng.seed = seed_value

	terrain.clear()
	grass_marks.clear()
	trees.clear()
	resources.clear()
	settlements.clear()
	anomalies.clear()

	credits = 35
	campaign_completed = false
	ore_stock = 0
	oil_stock = 0
	relics = 0
	tool_level = 1
	day_number = 1
	day_clock = 0.0
	contract_progress = 0
	selected_resource_index = -1
	selected_settlement_index = -1
	selected_anomaly_index = -1
	move_target = NO_TARGET

	_generate_terrain()
	_generate_settlements()
	_generate_resources()
	_generate_anomalies()
	_generate_decorations()
	player_pos = Vector2(640.0, 390.0)
	if near_mountain(player_pos):
		player_pos = random_land_position()
	selected_message = "Новая долина создана · seed %d · найди залежи и поселения." % seed_value
	queue_redraw()


func _generate_terrain() -> void:
	# Shared, lightly warped grid vertices create a continuous triangular floor.
	var vertices: Array = []
	for y in range(GRID_ROWS + 1):
		var row: Array = []
		for x in range(GRID_COLS + 1):
			var px := MAP_RECT.position.x + float(x) * CELL_W
			var py := MAP_RECT.position.y + float(y) * CELL_H
			if x > 0 and x < GRID_COLS:
				px += rng.randf_range(-3.2, 3.2)
			if y > 0 and y < GRID_ROWS:
				py += rng.randf_range(-3.0, 3.0)
			row.append(Vector2(px, py))
		vertices.append(row)

	for y in range(GRID_ROWS):
		for x in range(GRID_COLS):
			var p00: Vector2 = vertices[y][x]
			var p10: Vector2 = vertices[y][x + 1]
			var p01: Vector2 = vertices[y + 1][x]
			var p11: Vector2 = vertices[y + 1][x + 1]
			var is_edge := x < 2 or x >= GRID_COLS - 2 or y < 2 or y >= GRID_ROWS - 2
			var is_mountain := is_edge or rng.randf() < 0.025
			var color: Color
			if is_mountain:
				color = MOUNTAIN_COLORS[rng.randi_range(0, MOUNTAIN_COLORS.size() - 1)]
			else:
				color = TERRAIN_COLORS[rng.randi_range(0, TERRAIN_COLORS.size() - 1)]

			if (x + y) % 2 == 0:
				_add_triangle(p00, p10, p11, color, is_mountain)
				_add_triangle(p00, p11, p01, color.darkened(0.035), is_mountain)
			else:
				_add_triangle(p00, p10, p01, color, is_mountain)
				_add_triangle(p10, p11, p01, color.darkened(0.035), is_mountain)

	for i in range(210):
		var p := Vector2(
			rng.randf_range(MAP_RECT.position.x + 12.0, MAP_RECT.end.x - 12.0),
			rng.randf_range(MAP_RECT.position.y + 12.0, MAP_RECT.end.y - 12.0)
		)
		if not near_mountain(p):
			grass_marks.append({
				"pos": p,
				"length": rng.randf_range(2.0, 6.0),
				"angle": rng.randf_range(-1.0, 1.0),
				"shade": rng.randf_range(0.0, 1.0)
			})


func _add_triangle(a: Vector2, b: Vector2, c: Vector2, color: Color, mountain: bool) -> void:
	var center := (a + b + c) / 3.0
	terrain.append({
		"points": PackedVector2Array([a, b, c]),
		"color": color,
		"mountain": mountain,
		"center": center
	})


func _generate_settlements() -> void:
	var desired_count := rng.randi_range(3, 5)
	for i in range(desired_count):
		var center := random_land_position(190.0)
		var villagers: Array = []
		var person_count := rng.randi_range(2, 5)
		for j in range(person_count):
			villagers.append({
				"name": NAME_POOL[rng.randi_range(0, NAME_POOL.size() - 1)],
				"offset": Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(18.0, 38.0)),
				"phase": rng.randf_range(0.0, TAU)
			})
		settlements.append({
			"pos": center,
			"houses": rng.randi_range(2, 5),
			"people": villagers,
			"name": TOWN_NAMES[rng.randi_range(0, TOWN_NAMES.size() - 1)]
		})


func _generate_resources() -> void:
	for i in range(68):
		var p := random_land_position(75.0)
		var kind := "oil" if rng.randf() < 0.32 else "ore"
		resources.append({
			"pos": p,
			"type": kind,
			"amount": rng.randi_range(3, 9),
			"active": true,
			"phase": rng.randf_range(0.0, TAU)
		})


func _generate_anomalies() -> void:
	var made := 0
	var attempts := 0
	while made < 8 and attempts < 120:
		attempts += 1
		var p := random_land_position(115.0)
		var too_close := false
		for town in settlements:
			if p.distance_to(town["pos"]) < 90.0:
				too_close = true
				break
		if too_close:
			continue
		anomalies.append({
			"pos": p,
			"kind": rng.randi_range(0, 2),
			"phase": rng.randf_range(0.0, TAU),
			"discovered": false
		})
		made += 1


func _generate_decorations() -> void:
	for i in range(150):
		var p := random_land_position()
		var too_close := false
		for town in settlements:
			if p.distance_to(town["pos"]) < 68.0:
				too_close = true
				break
		if too_close:
			continue
		trees.append({
			"pos": p,
			"scale": rng.randf_range(0.65, 1.35),
			"shade": rng.randf_range(0.0, 1.0)
		})


func random_land_position(town_spacing: float = 0.0) -> Vector2:
	for attempt in range(300):
		var p := Vector2(
			rng.randf_range(MAP_RECT.position.x + 85.0, MAP_RECT.end.x - 85.0),
			rng.randf_range(MAP_RECT.position.y + 75.0, MAP_RECT.end.y - 65.0)
		)
		if near_mountain(p):
			continue
		var separated := true
		if town_spacing > 0.0:
			for town in settlements:
				if p.distance_to(town["pos"]) < town_spacing:
					separated = false
					break
		if separated:
			return p
	return Vector2(MAP_RECT.position.x + MAP_RECT.size.x * 0.5, MAP_RECT.position.y + MAP_RECT.size.y * 0.5)


func near_mountain(p: Vector2) -> bool:
	for tile in terrain:
		if tile["mountain"] and tile["center"].distance_to(p) < 27.0:
			return true
	return false


func start_contract() -> void:
	contract_kind = "ore" if rng.randf() < 0.58 else "oil"
	contract_goal = rng.randi_range(5, 9)
	contract_progress = 0
	contract_reward = 35 + contract_goal * 7


func extract_nearby() -> void:
	var best_index := -1
	var best_distance := 100000.0
	for i in range(resources.size()):
		if not resources[i]["active"]:
			continue
		var distance: float = player_pos.distance_to(resources[i]["pos"])
		if distance < best_distance:
			best_distance = distance
			best_index = i

	var reach := 43.0 + float(tool_level - 1) * 7.0
	if best_index < 0 or best_distance > reach:
		selected_message = "Рядом нет залежей. Подойди к светлому кристаллу или нефтяному пятну."
		play_tone(150.0, 0.12)
		return

	var carried := ore_stock + oil_stock
	var capacity := 18 + (tool_level - 1) * 5
	if carried >= capacity:
		selected_message = "Рюкзак полон. Вернись в поселение и нажми T, чтобы продать ресурсы."
		play_tone(170.0, 0.15)
		return

	var item: Dictionary = resources[best_index]
	var kind: String = item["type"]
	var mined := 2 if tool_level >= 3 and int(item["amount"]) >= 2 else 1
	mined = mini(mined, capacity - carried)
	item["amount"] = int(item["amount"]) - mined
	resources[best_index] = item

	if kind == "oil":
		oil_stock += mined
	else:
		ore_stock += mined

	if kind == contract_kind:
		contract_progress = mini(contract_goal, contract_progress + mined)

	selected_resource_index = best_index
	if int(item["amount"]) <= 0:
		item["active"] = false
		resources[best_index] = item
		selected_message = "Залежь исчерпана. В запасе: %d руды, %d нефти." % [ore_stock, oil_stock]
	else:
		selected_message = "Добыто: %s ×%d. Осталось в залежи: %d." % [_resource_name(kind), mined, int(item["amount"])]
	play_tone(240.0 if kind == "oil" else 610.0, 0.18)
	save_game()
	queue_redraw()


func scan_nearby() -> void:
	var best_index := -1
	var best_distance := 100000.0
	for i in range(anomalies.size()):
		if anomalies[i]["discovered"]:
			continue
		var distance: float = player_pos.distance_to(anomalies[i]["pos"])
		if distance < best_distance:
			best_distance = distance
			best_index = i

	if best_index < 0 or best_distance > 52.0:
		selected_message = "Необнаруженных аномалий рядом нет. Ищи мерцающие кольца."
		play_tone(180.0, 0.12)
		return

	anomalies[best_index]["discovered"] = true
	relics += 1
	credits += 12
	selected_anomaly_index = best_index
	if relics >= anomalies.size():
		campaign_completed = true
		credits += 200
		selected_message = "Все восемь реликтов собраны. Сердце долины пробуждено!"
		menu_mode = "ending"
		menu_selection = 0
		play_tone(1040.0, 0.42)
	else:
		selected_message = "Аномалия изучена! Найден реликт · +12 кредитов."
		play_tone(960.0, 0.32)
	save_game()
	queue_redraw()


func trade_at_settlement() -> void:
	if not _near_settlement():
		selected_message = "Для торговли подойди к дому в поселении и нажми T."
		return
	if ore_stock + oil_stock <= 0:
		selected_message = "В запасе пока пусто. Добудь руду или нефть клавишей E."
		return

	var ore_price := 5 + int((seed_value % 4 + day_number) % 4)
	var oil_price := 8 + int((seed_value % 5 + day_number * 2) % 5)
	var total := ore_stock * ore_price + oil_stock * oil_price
	credits += total
	selected_message = "Торговля завершена: +%d кредитов (руда %d, нефть %d)." % [total, ore_price, oil_price]
	ore_stock = 0
	oil_stock = 0

	if contract_progress >= contract_goal:
		credits += contract_reward
		selected_message += " Контракт выполнен: бонус +%d!" % contract_reward
		start_contract()

	play_tone(740.0, 0.23)
	save_game()
	queue_redraw()


func upgrade_tool() -> void:
	if not _near_settlement():
		selected_message = "Улучшения доступны в поселении. Подойди к домам и нажми U."
		return
	if tool_level >= 4:
		selected_message = "Бур уже улучшен до максимального уровня."
		return

	var cost := 55 * tool_level
	if credits < cost:
		selected_message = "Улучшение стоит %d кредитов. Сейчас у тебя %d." % [cost, credits]
		return

	credits -= cost
	tool_level += 1
	selected_message = "Бур улучшен до уровня %d · скорость и вместимость увеличены." % tool_level
	play_tone(820.0, 0.24)
	save_game()
	queue_redraw()


func talk_to_villager() -> void:
	var nearest: Dictionary = {}
	var nearest_distance := 100000.0
	for town in settlements:
		var distance: float = player_pos.distance_to(town["pos"])
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = town
	if nearest.is_empty() or nearest_distance > 78.0:
		selected_message = "Подойди к жителям поселения и нажми C, чтобы поговорить."
		return
	var people: Array = nearest["people"]
	var person: Dictionary = people[rng.randi_range(0, people.size() - 1)]
	var lines := [
		"Говорят, старые кристаллы светятся перед сменой погоды.",
		"На востоке мы нашли следы древней дороги.",
		"Торговцы платят больше за нефть после заката.",
		"Не забывай исследовать аномалии. Они хранят историю долины.",
		"Улучшенный бур экономит время и силы."
	]
	selected_message = "%s из %s: «%s»" % [
		person["name"], nearest["name"], lines[rng.randi_range(0, lines.size() - 1)]
	]
	play_tone(520.0, 0.12)
	queue_redraw()


func _near_settlement() -> bool:
	for town in settlements:
		if player_pos.distance_to(town["pos"]) < 72.0:
			return true
	return false


func _resource_name(kind: String) -> String:
	return "нефть" if kind == "oil" else "руда"


func _handle_world_click(p: Vector2) -> void:
	if not MAP_RECT.has_point(p):
		return

	for i in range(resources.size()):
		if resources[i]["active"] and p.distance_to(resources[i]["pos"]) < 17.0:
			selected_resource_index = i
			selected_settlement_index = -1
			selected_anomaly_index = -1
			move_target = resources[i]["pos"]
			selected_message = "Залежь %s · нажми E рядом, чтобы добывать." % _resource_name(resources[i]["type"])
			return

	for i in range(anomalies.size()):
		if p.distance_to(anomalies[i]["pos"]) < 25.0:
			selected_anomaly_index = i
			selected_resource_index = -1
			selected_settlement_index = -1
			move_target = anomalies[i]["pos"]
			selected_message = "Аномалия · подойди и нажми F для исследования."
			return

	for i in range(settlements.size()):
		if p.distance_to(settlements[i]["pos"]) < 42.0:
			selected_settlement_index = i
			selected_resource_index = -1
			selected_anomaly_index = -1
			move_target = settlements[i]["pos"]
			selected_message = "%s · жители: %d · дома: %d." % [
				settlements[i]["name"],
				settlements[i]["people"].size(),
				settlements[i]["houses"]
			]
			return

	selected_resource_index = -1
	selected_settlement_index = -1
	selected_anomaly_index = -1
	move_target = p
	selected_message = "Маршрут проложен. Подойди к интересующему объекту."


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11:
			var window := get_window()
			window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			return
		if menu_mode != "game":
			_handle_menu_key(event.keycode)
			return
		match event.keycode:
			KEY_E:
				extract_nearby()
			KEY_F:
				scan_nearby()
			KEY_T:
				trade_at_settlement()
			KEY_U:
				upgrade_tool()
			KEY_C:
				talk_to_villager()
			KEY_F1:
				generate_world()
				start_contract()
				save_game()
				play_tone(520.0, 0.2)
			KEY_F5:
				save_game()
			KEY_ESCAPE:
				save_game()
				menu_mode = "pause"
				menu_selection = 0
				queue_redraw()

	if event is InputEventMouseButton and event.pressed:
		if menu_mode != "game":
			if event.button_index == MOUSE_BUTTON_LEFT:
				_handle_menu_click(event.position)
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if Rect2(1082.0, 18.0, 158.0, 54.0).has_point(event.position):
				generate_world()
				start_contract()
				save_game()
				play_tone(520.0, 0.2)
				return
			if Rect2(908.0, 18.0, 150.0, 54.0).has_point(event.position):
				save_game()
				play_tone(500.0, 0.12)
				return
			_handle_world_click(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if MAP_RECT.has_point(event.position):
				move_target = event.position
				selected_message = "Маршрут проложен."


func _handle_menu_key(key: int) -> void:
	if menu_mode == "help":
		if key == KEY_ESCAPE or key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			menu_mode = menu_return_to
			menu_selection = 0
		return
	if menu_mode == "ending":
		if key == KEY_UP or key == KEY_DOWN:
			menu_selection = 1 - menu_selection
		elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			_activate_menu_selection()
		return
	if key == KEY_ESCAPE and menu_mode == "pause":
		menu_mode = "game"
		return
	if key == KEY_UP:
		menu_selection = wrapi(menu_selection - 1, 0, 4)
	elif key == KEY_DOWN:
		menu_selection = wrapi(menu_selection + 1, 0, 4)
	elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
		_activate_menu_selection()


func _activate_menu_selection() -> void:
	if menu_mode == "title":
		match menu_selection:
			0:
				start_new_game()
			1:
				if has_save:
					menu_mode = "ending" if campaign_completed else "game"
					selected_message = "Сохранённая экспедиция продолжена."
					play_tone(520.0, 0.16)
			2:
				menu_return_to = "title"
				menu_mode = "help"
			3:
				if has_save:
					save_game()
				get_tree().quit()
	elif menu_mode == "pause":
		match menu_selection:
			0:
				menu_mode = "game"
			1:
				start_new_game()
			2:
				menu_return_to = "pause"
				menu_mode = "help"
			3:
				save_game()
				menu_mode = "title"
				menu_selection = 0
	elif menu_mode == "ending":
		match menu_selection:
			0:
				start_new_game()
			1:
				menu_mode = "title"
				menu_selection = 0
	queue_redraw()


func start_new_game() -> void:
	generate_world()
	start_contract()
	menu_mode = "game"
	menu_selection = 0
	play_tone(680.0, 0.22)
	save_game()
	queue_redraw()


func _handle_menu_click(p: Vector2) -> void:
	if menu_mode == "help":
		if Rect2(455.0, 555.0, 370.0, 52.0).has_point(p):
			menu_mode = menu_return_to
			menu_selection = 0
		return
	if menu_mode == "ending":
		for i in range(2):
			if Rect2(450.0, 440.0 + float(i) * 64.0, 380.0, 50.0).has_point(p):
				menu_selection = i
				_activate_menu_selection()
				return

	var base_y := 332.0 if menu_mode == "title" else 330.0
	for i in range(4):
		var rect := Rect2(130.0, base_y + float(i) * 66.0, 380.0, 52.0) if menu_mode == "title" else Rect2(450.0, base_y + float(i) * 62.0, 380.0, 50.0)
		if rect.has_point(p):
			menu_selection = i
			_activate_menu_selection()
			return


func _draw() -> void:
	if menu_mode == "title":
		_draw_title_menu()
		return
	if menu_mode == "help" and menu_return_to == "title":
		_draw_title_backdrop()
		_draw_help_menu()
		return

	_draw_game_world()
	if menu_mode == "pause":
		_draw_pause_menu()
	elif menu_mode == "help":
		_draw_help_menu()
	elif menu_mode == "ending":
		_draw_ending_menu()


func _draw_game_world() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color("#17212a"))
	draw_rect(MAP_RECT.grow(5.0), Color("#10191f"))
	draw_rect(MAP_RECT, Color("#35483f"))
	_draw_terrain()
	_draw_paths()
	_draw_anomalies()
	_draw_settlements()
	_draw_resources()
	_draw_player()
	_draw_hud()


func _draw_title_backdrop() -> void:
	if title_texture != null:
		draw_texture_rect(title_texture, Rect2(Vector2.ZERO, VIEW_SIZE), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color("#243b4b"))
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), _alpha(Color("#09121e"), 0.28))


func _draw_title_menu() -> void:
	_draw_title_backdrop()
	draw_rect(Rect2(72.0, 80.0, 520.0, 575.0), _alpha(Color("#101a27"), 0.88))
	draw_rect(Rect2(72.0, 80.0, 520.0, 575.0), _alpha(Color("#eacb91"), 0.60), false, 1.5)
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(116.0, 148.0), Vector2(150.0, 112.0), Vector2(184.0, 148.0)
		]), Color("#e8bf77")
	)
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(144.0, 148.0), Vector2(185.0, 96.0), Vector2(226.0, 148.0)
		]), Color("#85c8bd")
	)
	draw_string(ThemeDB.fallback_font, Vector2(118.0, 210.0), "TERAVEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Color("#f0dfc0"))
	draw_string(ThemeDB.fallback_font, Vector2(120.0, 246.0), "ДОЛИНА ПОМНИТ", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#9fc9bd"))
	draw_line(Vector2(120.0, 270.0), Vector2(535.0, 270.0), _alpha(Color("#d4ad72"), 0.75), 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(120.0, 302.0), "Исследуй землю. Торгуй. Раскрой её тайны.", HORIZONTAL_ALIGNMENT_LEFT, 440, 14, Color("#d1d8ce"))
	var labels := ["НОВАЯ ЭКСПЕДИЦИЯ", "ПРОДОЛЖИТЬ", "УПРАВЛЕНИЕ", "ВЫЙТИ"]
	for i in range(4):
		var rect := Rect2(130.0, 332.0 + float(i) * 66.0, 380.0, 52.0)
		_draw_menu_button(rect, labels[i], i == menu_selection, i == 1 and not has_save)
	draw_string(ThemeDB.fallback_font, Vector2(120.0, 628.0), "ОРИГИНАЛЬНЫЙ МИР · ПРОЦЕДУРНАЯ ГЕНЕРАЦИЯ", HORIZONTAL_ALIGNMENT_LEFT, 450, 10, Color("#8ba79e"))
	draw_string(ThemeDB.fallback_font, Vector2(710.0, 650.0), "WASD / МЫШЬ  ·  F11 ПОЛНЫЙ ЭКРАН", HORIZONTAL_ALIGNMENT_LEFT, 460, 13, Color("#f0dfc0"))


func _draw_pause_menu() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), _alpha(Color("#07101a"), 0.65))
	draw_rect(Rect2(405.0, 165.0, 470.0, 410.0), Color("#17232c"))
	draw_rect(Rect2(405.0, 165.0, 470.0, 410.0), _alpha(Color("#eacb91"), 0.75), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(515.0, 235.0), "ЭКСПЕДИЦИЯ НА ПАУЗЕ", HORIZONTAL_ALIGNMENT_LEFT, 280, 24, Color("#f0dfc0"))
	var labels := ["ПРОДОЛЖИТЬ", "НОВАЯ ДОЛИНА", "УПРАВЛЕНИЕ", "В ГЛАВНОЕ МЕНЮ"]
	for i in range(4):
		_draw_menu_button(Rect2(450.0, 270.0 + float(i) * 62.0, 380.0, 50.0), labels[i], i == menu_selection)
	draw_string(ThemeDB.fallback_font, Vector2(515.0, 548.0), "ESC — ВЕРНУТЬСЯ В ИГРУ", HORIZONTAL_ALIGNMENT_LEFT, 280, 12, Color("#9cb7ae"))


func _draw_ending_menu() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), _alpha(Color("#07101a"), 0.76))
	draw_rect(Rect2(320.0, 160.0, 640.0, 430.0), Color("#17232c"))
	draw_rect(Rect2(320.0, 160.0, 640.0, 430.0), _alpha(Color("#eacb91"), 0.82), false, 2.0)
	draw_circle(Vector2(640.0, 282.0), 74.0, _alpha(Color("#39dacc"), 0.12))
	draw_arc(Vector2(640.0, 282.0), 55.0 + sin(animation_time * 2.0) * 4.0, 0.0, TAU, 64, Color("#6de9d9"), 3.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(640.0, 210.0), Vector2(681.0, 274.0), Vector2(663.0, 339.0),
		Vector2(640.0, 357.0), Vector2(617.0, 339.0), Vector2(599.0, 274.0)
	]), Color("#72e5d6"))
	draw_string(ThemeDB.fallback_font, Vector2(440.0, 395.0), "СЕРДЦЕ ДОЛИНЫ ПРОБУЖДЕНО", HORIZONTAL_ALIGNMENT_LEFT, 400, 22, Color("#f0dfc0"))
	draw_string(ThemeDB.fallback_font, Vector2(425.0, 425.0), "Все восемь реликтов найдены. Тайна Терравена раскрыта.", HORIZONTAL_ALIGNMENT_LEFT, 430, 14, Color("#c4d5ca"))
	_draw_menu_button(Rect2(450.0, 450.0, 380.0, 50.0), "НОВАЯ ЭКСПЕДИЦИЯ", menu_selection == 0)
	_draw_menu_button(Rect2(450.0, 514.0, 380.0, 50.0), "В ГЛАВНОЕ МЕНЮ", menu_selection == 1)


func _draw_help_menu() -> void:
	if menu_return_to == "title":
		_draw_title_backdrop()
		draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), _alpha(Color("#07101a"), 0.38))
	else:
		draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), _alpha(Color("#07101a"), 0.66))
	draw_rect(Rect2(300.0, 105.0, 680.0, 510.0), Color("#17232c"))
	draw_rect(Rect2(300.0, 105.0, 680.0, 510.0), _alpha(Color("#eacb91"), 0.75), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(390.0, 170.0), "УПРАВЛЕНИЕ И ПРАВИЛА", HORIZONTAL_ALIGNMENT_LEFT, 520, 27, Color("#f0dfc0"))
	var controls := [
		["WASD / стрелки", "Перемещение по долине"],
		["Правая кнопка мыши", "Проложить путь к точке"],
		["E", "Добывать руду и нефть рядом"],
		["F", "Исследовать светящиеся аномалии"],
		["T", "Продать запасы в поселении"],
		["U", "Улучшить бур в поселении"],
		["C", "Поговорить с жителями"],
		["F1 / F5 / ESC", "Новая долина / сохранить / пауза"],
		["F11", "Полноэкранный режим"]
	]
	for i in range(controls.size()):
		var y := 220.0 + float(i) * 34.0
		draw_string(ThemeDB.fallback_font, Vector2(365.0, y), controls[i][0], HORIZONTAL_ALIGNMENT_LEFT, 210, 14, Color("#e8c58a"))
		draw_string(ThemeDB.fallback_font, Vector2(600.0, y), controls[i][1], HORIZONTAL_ALIGNMENT_LEFT, 330, 14, Color("#d1d8ce"))
	_draw_menu_button(Rect2(455.0, 555.0, 370.0, 52.0), "НАЗАД", true)


func _draw_menu_button(rect: Rect2, label: String, selected: bool, disabled: bool = false) -> void:
	var fill := Color("#6a543c") if selected else Color("#263743")
	if disabled:
		fill = Color("#283039")
	draw_rect(rect, fill)
	draw_rect(rect, _alpha(Color("#eacb91"), 0.72 if selected else 0.35), false, 1.4)
	if selected:
		draw_rect(Rect2(rect.position.x + 7.0, rect.position.y + 7.0, 3.0, rect.size.y - 14.0), Color("#f0d39a"))
	var text_color := Color("#8e9692") if disabled else Color("#f3e5cd")
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(20.0, rect.size.y * 0.66), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 38.0, 16, text_color)


func _draw_terrain() -> void:
	for tile in terrain:
		var points: PackedVector2Array = tile["points"]
		draw_colored_polygon(points, tile["color"])
		draw_polyline(
			PackedVector2Array([points[0], points[1], points[2], points[0]]),
			_alpha(Color("#253b37"), 0.62),
			0.85
		)
		if tile["mountain"]:
			var center: Vector2 = tile["center"]
			draw_line(points[0], center, _alpha(Color("#aab5bd"), 0.18), 1.3)

	for mark in grass_marks:
		var p: Vector2 = mark["pos"]
		var length: float = mark["length"]
		var shade: float = mark["shade"]
		var green := _alpha(Color("#a4b18a"), 0.14 + shade * 0.13)
		var tip := p + Vector2(cos(mark["angle"]), sin(mark["angle"])) * length
		draw_line(p, tip, green, 1.1)

	for tree in trees:
		var p: Vector2 = tree["pos"]
		var size: float = tree["scale"]
		var shade: float = tree["shade"]
		var foliage := Color("#183c38").lerp(Color("#37644a"), shade)
		draw_line(p + Vector2(0.0, 1.0), p + Vector2(0.0, 12.0) * size, Color("#4b3b32"), 2.2 * size)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0.0, -22.0) * size,
			p + Vector2(12.0, 2.0) * size,
			p + Vector2(-12.0, 2.0) * size
		]), foliage)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0.0, -12.0) * size,
			p + Vector2(15.0, 8.0) * size,
			p + Vector2(-15.0, 8.0) * size
		]), foliage.darkened(0.12))


func _draw_paths() -> void:
	if settlements.size() < 2:
		return
	for i in range(settlements.size() - 1):
		var a: Vector2 = settlements[i]["pos"]
		var b: Vector2 = settlements[i + 1]["pos"]
		draw_line(a, b, _alpha(Color("#1e2d2c"), 0.32), 7.0)
		draw_line(a, b, _alpha(Color("#c4ad83"), 0.34), 1.4)


func _draw_anomalies() -> void:
	var anomaly_colors := [Color("#73e5d4"), Color("#b58cff"), Color("#e8cb73")]
	for anomaly in anomalies:
		var p: Vector2 = anomaly["pos"]
		var phase: float = animation_time * 1.25 + float(anomaly["phase"])
		var col: Color = anomaly_colors[int(anomaly["kind"])]
		var radius := 19.0 + sin(phase) * 3.5
		draw_circle(p, radius + 9.0, _alpha(col, 0.055))
		draw_arc(p, radius, 0.0, TAU, 48, _alpha(col, 0.78), 2.0)
		draw_arc(p, radius + 7.0, phase, phase + PI * 1.2, 32, _alpha(col, 0.38), 1.0)
		for k in range(5):
			var angle := phase + float(k) * TAU / 5.0
			var orbit := p + Vector2(cos(angle), sin(angle)) * (29.0 + sin(phase * 2.0 + float(k)) * 4.0)
			draw_circle(orbit, 2.4, col)
		if anomaly["discovered"]:
			draw_circle(p, 5.0, Color("#f4f0cf"))
			draw_string(ThemeDB.fallback_font, p + Vector2(13.0, -16.0), "STUDIED", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#f3ebc8"))


func _draw_settlements() -> void:
	for town_index in range(settlements.size()):
		var town: Dictionary = settlements[town_index]
		var p: Vector2 = town["pos"]
		draw_circle(p + Vector2(0.0, 7.0), 40.0, _alpha(Color("#1c2a27"), 0.22))
		if town_index == selected_settlement_index:
			draw_arc(p, 49.0, 0.0, TAU, 48, _alpha(Color("#f1dcad"), 0.85), 1.8)

		for h in range(int(town["houses"])):
			var col := h % 3
			var row := int(h / 3)
			var hp := p + Vector2(float(col) * 21.0 - 20.0, float(row) * 19.0 - 13.0)
			draw_rect(Rect2(hp + Vector2(1.0, 3.0), Vector2(17.0, 13.0)), _alpha(Color("#26302d"), 0.45))
			draw_rect(Rect2(hp, Vector2(17.0, 12.0)), Color("#e0c49a"))
			draw_colored_polygon(
				PackedVector2Array([hp + Vector2(-3.0, 2.0), hp + Vector2(8.5, -8.0), hp + Vector2(20.0, 2.0)]),
				Color("#a75e4c")
			)
			draw_rect(Rect2(hp + Vector2(7.0, 5.0), Vector2(4.0, 7.0)), Color("#695141"))

		for person in town["people"]:
			var offset: Vector2 = person["offset"]
			var bob := sin(animation_time * 2.2 + float(person["phase"])) * 1.7
			var vp := p + offset + Vector2(0.0, bob)
			draw_circle(vp + Vector2(0.0, 4.0), 4.2, _alpha(Color("#28332f"), 0.35))
			draw_circle(vp, 3.5, Color("#f1d5a5"))
			draw_line(vp + Vector2(0.0, 3.0), vp + Vector2(0.0, 10.0), Color("#4c6172"), 2.2)

		draw_string(ThemeDB.fallback_font, p + Vector2(-42.0, -49.0), town["name"], HORIZONTAL_ALIGNMENT_LEFT, 100, 12, Color("#fff0cf"))


func _draw_resources() -> void:
	for i in range(resources.size()):
		var item: Dictionary = resources[i]
		if not item["active"]:
			continue
		var p: Vector2 = item["pos"]
		var phase: float = animation_time * 2.0 + float(item["phase"])
		if item["type"] == "oil":
			draw_circle(p, 11.0 + sin(phase) * 1.2, Color("#24232d"))
			draw_circle(p, 5.0, Color("#b0a5d7"))
			draw_arc(p, 14.0, 0.0, TAU, 24, Color("#8177a8"), 1.6)
			draw_circle(p + Vector2(0.0, -2.0), 1.5, Color("#e8e0ff"))
		else:
			var points := PackedVector2Array([
				p + Vector2(0.0, -10.0), p + Vector2(8.0, 1.0),
				p + Vector2(4.0, 9.0), p + Vector2(-6.0, 7.0),
				p + Vector2(-9.0, -3.0)
			])
			draw_colored_polygon(points, Color("#d4c7a2"))
			draw_polyline(PackedVector2Array([points[0], points[2], points[4]]), Color("#8d9b9d"), 1.5)
			draw_circle(p + Vector2(-2.0, -2.0), 2.0, Color("#f5e8c6"))

		if i == selected_resource_index:
			draw_arc(p, 20.0, 0.0, TAU, 32, Color("#fff0c4"), 1.8)


func _draw_player() -> void:
	var bob := sin(animation_time * 8.0) * 1.5
	draw_circle(player_pos + Vector2(0.0, 8.0), 10.0, _alpha(Color("#101a1b"), 0.35))
	if move_target != NO_TARGET:
		draw_arc(move_target, 8.0 + sin(animation_time * 7.0) * 1.5, 0.0, TAU, 24, _alpha(Color("#f4dfae"), 0.7), 1.3)
	draw_colored_polygon(
		PackedVector2Array([
			player_pos + Vector2(0.0, -10.0 + bob),
			player_pos + Vector2(8.0, 6.0 + bob),
			player_pos + Vector2(0.0, 11.0 + bob),
			player_pos + Vector2(-8.0, 6.0 + bob)
		]),
		Color("#d0a56f")
	)
	draw_circle(player_pos + Vector2(0.0, -10.0 + bob), 5.2, Color("#f1d1a0"))
	draw_arc(player_pos + Vector2(0.0, -10.0 + bob), 5.5, PI, TAU, 20, Color("#3d4f55"), 2.2)
	draw_line(player_pos + Vector2(6.0, 0.0), player_pos + Vector2(11.0, 7.0), Color("#d7d1b3"), 2.0)


func _draw_hud() -> void:
	draw_rect(Rect2(0.0, 0.0, VIEW_SIZE.x, 86.0), Color("#111a21"))
	draw_rect(Rect2(0.0, 84.0, VIEW_SIZE.x, 2.0), Color("#435b56"))
	draw_string(ThemeDB.fallback_font, Vector2(42.0, 39.0), "TERAVEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color("#d8e6d1"))
	draw_string(ThemeDB.fallback_font, Vector2(44.0, 63.0), "ДОЛИНА ПОМНИТ", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#829a91"))

	draw_string(ThemeDB.fallback_font, Vector2(315.0, 32.0), "ДЕНЬ %02d" % day_number, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#e4d7b8"))
	draw_string(ThemeDB.fallback_font, Vector2(315.0, 56.0), "МИР %d" % seed_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8fa49c"))
	draw_string(ThemeDB.fallback_font, Vector2(440.0, 32.0), "РУДА %02d" % ore_stock, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#d7ccb2"))
	draw_string(ThemeDB.fallback_font, Vector2(540.0, 32.0), "НЕФТЬ %02d" % oil_stock, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#c4b8e4"))
	draw_string(ThemeDB.fallback_font, Vector2(640.0, 32.0), "РЕЛИКТЫ %02d/08" % relics, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#7dd9ce"))
	draw_string(ThemeDB.fallback_font, Vector2(640.0, 57.0), "КРЕДИТЫ %04d" % credits, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#efce8c"))
	draw_string(ThemeDB.fallback_font, Vector2(790.0, 32.0), "БУР  ур.%d" % tool_level, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#b3c9b4"))

	_draw_button(Rect2(908.0, 18.0, 150.0, 54.0), "СОХР. [F5]", Color("#334b4b"))
	_draw_button(Rect2(1082.0, 18.0, 158.0, 54.0), "НОВАЯ ДОЛИНА", Color("#675343"))

	draw_rect(Rect2(0.0, 636.0, VIEW_SIZE.x, 84.0), Color("#111a21"))
	draw_rect(Rect2(0.0, 636.0, VIEW_SIZE.x, 2.0), Color("#435b56"))
	var contract_text := "ЦЕЛЬ: реликты %d/8 · КОНТРАКТ: сдать %d ед. %s · %d/%d · награда %d" % [
		relics, contract_goal, _resource_name(contract_kind), contract_progress, contract_goal, contract_reward
	]
	draw_string(ThemeDB.fallback_font, Vector2(42.0, 662.0), contract_text, HORIZONTAL_ALIGNMENT_LEFT, 750, 13, Color("#e8d8b8"))
	draw_string(ThemeDB.fallback_font, Vector2(42.0, 692.0), selected_message, HORIZONTAL_ALIGNMENT_LEFT, 750, 13, Color("#b8c9bd"))
	draw_string(ThemeDB.fallback_font, Vector2(820.0, 660.0), "WASD ДВИЖЕНИЕ · ПКМ ИДТИ · E ДОБЫЧА · F СКАН", HORIZONTAL_ALIGNMENT_LEFT, 420, 10, Color("#91b9b1"))
	draw_string(ThemeDB.fallback_font, Vector2(820.0, 684.0), "T ТОРГОВЛЯ · U УЛУЧШИТЬ · C РАЗГОВОР · ESC ПАУЗА", HORIZONTAL_ALIGNMENT_LEFT, 420, 10, Color("#91b9b1"))


func _draw_button(rect: Rect2, label: String, color: Color) -> void:
	draw_rect(rect, color)
	draw_rect(rect, color.lightened(0.18), false, 1.2)
	draw_string(
		ThemeDB.fallback_font,
		rect.position + Vector2(14.0, 33.0),
		label,
		HORIZONTAL_ALIGNMENT_LEFT,
		rect.size.x - 20.0,
		13,
		Color("#f2e7d0")
	)


func _alpha(color: Color, amount: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(amount, 0.0, 1.0))


func make_audio() -> void:
	# Kept as a small public helper for future sound events.
	if audio_player == null:
		audio_player = AudioStreamPlayer.new()
		add_child(audio_player)


func play_tone(freq: float, duration: float = 0.2) -> void:
	# Original synthesized chime, with no imported audio files.
	make_audio()
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050
	stream.buffer_length = 0.4
	audio_player.stream = stream
	audio_player.play()
	var playback = audio_player.get_stream_playback()
	if playback is AudioStreamGeneratorPlayback:
		var frame_count := int(22050.0 * duration)
		for i in range(frame_count):
			var t := float(i) / 22050.0
			var envelope := exp(-t * 13.0)
			var overtone := sin(TAU * freq * 2.01 * t) * 0.18
			var sample := (sin(TAU * freq * t) * 0.78 + overtone) * envelope * 0.16
			playback.push_frame(Vector2(sample, sample))


func save_game() -> void:
	var config := ConfigFile.new()
	config.set_value("game", "seed", seed_value)
	config.set_value("game", "credits", credits)
	config.set_value("game", "ore_stock", ore_stock)
	config.set_value("game", "oil_stock", oil_stock)
	config.set_value("game", "relics", relics)
	config.set_value("game", "campaign_completed", campaign_completed)
	config.set_value("game", "tool_level", tool_level)
	config.set_value("game", "day_number", day_number)
	config.set_value("game", "day_clock", day_clock)
	config.set_value("game", "contract_kind", contract_kind)
	config.set_value("game", "contract_goal", contract_goal)
	config.set_value("game", "contract_progress", contract_progress)
	config.set_value("game", "contract_reward", contract_reward)
	config.set_value("player", "position", player_pos)
	config.set_value("world", "resources", resources)
	config.set_value("world", "anomalies", anomalies)
	var error := config.save(SAVE_PATH)
	if error == OK:
		has_save = true
		selected_message = "Сохранение записано."
	else:
		selected_message = "Не удалось записать сохранение (код %d)." % error
	queue_redraw()


func load_game() -> bool:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return false
	var saved_seed := int(config.get_value("game", "seed", -1))
	if saved_seed < 0:
		return false

	generate_world(saved_seed)
	credits = int(config.get_value("game", "credits", credits))
	ore_stock = int(config.get_value("game", "ore_stock", 0))
	oil_stock = int(config.get_value("game", "oil_stock", 0))
	relics = int(config.get_value("game", "relics", 0))
	campaign_completed = bool(config.get_value("game", "campaign_completed", relics >= 8))
	tool_level = clampi(int(config.get_value("game", "tool_level", 1)), 1, 4)
	day_number = maxi(1, int(config.get_value("game", "day_number", 1)))
	day_clock = float(config.get_value("game", "day_clock", 0.0))
	contract_kind = String(config.get_value("game", "contract_kind", "ore"))
	contract_goal = int(config.get_value("game", "contract_goal", 5))
	contract_progress = int(config.get_value("game", "contract_progress", 0))
	contract_reward = int(config.get_value("game", "contract_reward", 40))
	player_pos = config.get_value("player", "position", player_pos)
	resources = config.get_value("world", "resources", resources)
	anomalies = config.get_value("world", "anomalies", anomalies)
	selected_message = "Сохранённая долина загружена · seed %d." % seed_value
	return true
