extends Node2D
## TERAVEN — side-view underground exploration and triangular excavation.
## Terrain is a continuous irregular mesh of independently mineable triangles.

const VIEW_SIZE := Vector2(1280.0, 720.0)
const WORLD_W := 2496.0
const COLS := 52
const ROWS := 48
const CELL_W := 48.0
const CELL_H := 44.0
const WORLD_BOTTOM := 2450.0
const PLAYER_HALF_W := 9.0
const PLAYER_HALF_H := 17.0
const PLAYER_SPEED := 190.0
const GRAVITY := 1120.0
const JUMP_SPEED := 390.0
const SAVE_PATH := "user://teraven_save.cfg"
const NO_TARGET := -10000.0

const NAME_POOL := [
	"Ари", "Мира", "Томас", "Эдда", "Нико", "Лена", "Орен", "Вера",
	"Сорен", "Илья", "Кира", "Марек", "Далия", "Руна", "Финн", "Альма",
	"Тео", "Джуно", "Борис", "Элин", "Селла", "Рави", "Нелл", "Оррин"
]
const TOWN_NAMES := [
	"Моссвелл", "Янтарная Лощина", "Тихий Хребет",
	"Папоротниковый Брод", "Низкая Гавань", "Сумеречье"
]
const SOIL_COLORS := [
	Color("#9c704d"), Color("#a77a52"), Color("#8d6548"),
	Color("#b18359"), Color("#956746"), Color("#ad8058")
]
const STONE_COLORS := [
	Color("#697078"), Color("#73777a"), Color("#5d6871"),
	Color("#7c7b76"), Color("#646b73"), Color("#79746f")
]
const DEEP_COLORS := [
	Color("#465461"), Color("#3d4d5b"), Color("#53606b"),
	Color("#354956"), Color("#4b5665"), Color("#414a58")
]
const ANOMALY_COLORS := [
	Color("#78e7df"), Color("#b993ff"), Color("#edc875")
]

var rng := RandomNumberGenerator.new()
var terrain: Array = []
var surface_heights: Array = []
var surface_points: PackedVector2Array = PackedVector2Array()
var trees: Array = []
var settlements: Array = []
var anomalies: Array = []

var player_pos := Vector2(1200.0, 170.0)
var player_velocity := Vector2.ZERO
var player_grounded := false
var move_target_x := NO_TARGET
var camera_offset := Vector2.ZERO
var selected_tile_id := -1

var seed_value := 0
var credits := 45
var ore_stock := 0
var oil_stock := 0
var stone_stock := 0
var relics := 0
var blocks_dug := 0
var deepest_depth := 0.0
var tool_level := 1
var day_number := 1
var day_clock := 0.0
var animation_time := 0.0

var contract_kind := "ore"
var contract_goal := 6
var contract_progress := 0
var contract_reward := 55

var selected_message := "Добро пожаловать в Терравен."
var audio_player: AudioStreamPlayer
var menu_mode := "title"
var menu_return_to := "title"
var menu_selection := 0
var has_save := false
var campaign_completed := false
var title_texture: Texture2D


func _ready() -> void:
	audio_player = AudioStreamPlayer.new()
	audio_player.volume_db = -6.0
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
	if day_clock >= 100.0:
		day_clock -= 100.0
		day_number += 1
		selected_message = "День %d. Торговцы обновили цены." % day_number
		play_tone(430.0, 0.14)
		save_game()

	var direction := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		direction -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		direction += 1.0

	var speed := PLAYER_SPEED * (1.0 + float(tool_level - 1) * 0.055)
	if direction != 0.0:
		move_target_x = NO_TARGET
		player_velocity.x = direction * speed
	elif move_target_x != NO_TARGET:
		var dx := move_target_x - player_pos.x
		if absf(dx) < 5.0:
			move_target_x = NO_TARGET
			player_velocity.x = move_toward(player_velocity.x, 0.0, speed * 7.0 * delta)
		else:
			player_velocity.x = signf(dx) * speed
	else:
		player_velocity.x = move_toward(player_velocity.x, 0.0, speed * 7.0 * delta)

	_step_physics(delta)
	player_pos.x = clampf(player_pos.x, PLAYER_HALF_W, WORLD_W - PLAYER_HALF_W)
	player_pos.y = clampf(player_pos.y, 100.0, WORLD_BOTTOM)
	deepest_depth = maxf(deepest_depth, maxf(0.0, player_pos.y - _surface_y_at(player_pos.x)))
	camera_offset.x = clampf(player_pos.x - VIEW_SIZE.x * 0.5, 0.0, WORLD_W - VIEW_SIZE.x)
	camera_offset.y = clampf(player_pos.y - 400.0, 0.0, WORLD_BOTTOM - VIEW_SIZE.y + 100.0)
	queue_redraw()


func _step_physics(delta: float) -> void:
	var near_surface := player_pos.y < _surface_y_at(player_pos.x) + 52.0
	var next_x := player_pos.x + player_velocity.x * delta

	# Walk along the smooth surface profile while the player is still above ground.
	if near_surface and player_grounded:
		var surface_y := _surface_y_at(next_x)
		if _is_solid_at(Vector2(next_x, surface_y + 5.0)):
			player_pos.x = next_x
			player_pos.y = surface_y - PLAYER_HALF_H - 1.0
		else:
			player_pos.x = next_x
			player_grounded = false
	else:
		var horizontal_candidate := Vector2(next_x, player_pos.y)
		if not _body_hits_solid(horizontal_candidate):
			player_pos.x = next_x
		else:
			player_velocity.x = 0.0
			move_target_x = NO_TARGET

	player_velocity.y = minf(player_velocity.y + GRAVITY * delta, 720.0)
	var next_y := player_pos.y + player_velocity.y * delta
	var vertical_candidate := Vector2(player_pos.x, next_y)
	if _body_hits_solid(vertical_candidate):
		if player_velocity.y > 0.0:
			player_grounded = true
		player_velocity.y = 0.0
	else:
		player_pos.y = next_y
		player_grounded = false


func generate_world(forced_seed: int = -1) -> void:
	if forced_seed < 0:
		rng.randomize()
		seed_value = int(rng.randi())
	else:
		seed_value = forced_seed
	rng.seed = seed_value

	terrain.clear()
	surface_heights.clear()
	surface_points = PackedVector2Array()
	trees.clear()
	settlements.clear()
	anomalies.clear()
	credits = 45
	ore_stock = 0
	oil_stock = 0
	stone_stock = 0
	relics = 0
	blocks_dug = 0
	deepest_depth = 0.0
	tool_level = 1
	day_number = 1
	day_clock = 0.0
	contract_progress = 0
	campaign_completed = false
	selected_tile_id = -1
	move_target_x = NO_TARGET
	player_velocity = Vector2.ZERO
	player_grounded = false

	_generate_surface()
	_generate_terrain_mesh()
	_generate_settlements()
	_generate_deposits()
	_generate_anomalies()
	_generate_trees()

	player_pos = Vector2(WORLD_W * 0.5, _surface_y_at(WORLD_W * 0.5) - PLAYER_HALF_H - 2.0)
	camera_offset = Vector2(0.0, 0.0)
	selected_message = "Долина создана · seed %d · копай треугольники под ногами." % seed_value
	queue_redraw()


func _generate_surface() -> void:
	var rough: Array = []
	for x in range(COLS + 1):
		rough.append(rng.randf_range(-1.0, 1.0))
	for x in range(COLS + 1):
		var smooth_noise := float(rough[maxi(0, x - 1)]) + float(rough[x]) * 2.0 + float(rough[mini(COLS, x + 1)])
		smooth_noise /= 4.0
		var world_x := float(x) * CELL_W
		var hill := sin(float(x) * 0.19) * 24.0 + sin(float(x) * 0.47 + 1.1) * 9.0
		var little_hill := sin(float(x) * 0.83 + 0.4) * 3.2
		var y := 210.0 + hill + little_hill + smooth_noise * 9.0
		surface_heights.append(y)
		surface_points.append(Vector2(world_x, y))


func _generate_terrain_mesh() -> void:
	# Vertex jitter is shared between neighboring triangles: the ground is a connected,
	# imperfect mineral lattice rather than a stack of identical equilateral shapes.
	var vertices: Array = []
	for row in range(ROWS + 1):
		var line: Array = []
		for col in range(COLS + 1):
			var world_x := float(col) * CELL_W
			var surface_y := float(surface_heights[col])
			var depth_y := float(row) * CELL_H
			var x_jitter := 0.0
			var y_jitter := 0.0
			if col > 0 and col < COLS:
				x_jitter = rng.randf_range(-4.4, 4.4)
			if row > 0:
				var intensity := 1.0 + float(row) * 0.012
				y_jitter = rng.randf_range(-3.8, 3.8) * intensity
			if row == 0:
				y_jitter = rng.randf_range(-1.8, 1.8)
			line.append(Vector2(world_x + x_jitter, surface_y + depth_y + y_jitter))
		vertices.append(line)

	for row in range(ROWS):
		for col in range(COLS):
			var p00: Vector2 = vertices[row][col]
			var p10: Vector2 = vertices[row][col + 1]
			var p01: Vector2 = vertices[row + 1][col]
			var p11: Vector2 = vertices[row + 1][col + 1]
			var depth_band := row
			var base_color := _material_color(depth_band)
			var alternate_color := _material_color(depth_band)
			# Alternating and occasional randomized diagonals make the mesh organic.
			var slash := ((row + col) % 2 == 0)
			if rng.randf() < 0.19:
				slash = not slash
			if slash:
				_add_triangle(p00, p10, p11, base_color, row, col)
				_add_triangle(p00, p11, p01, alternate_color, row, col)
			else:
				_add_triangle(p00, p10, p01, base_color, row, col)
				_add_triangle(p10, p11, p01, alternate_color, row, col)


func _material_color(depth_band: int) -> Color:
	var palette: Array
	if depth_band < 7:
		palette = SOIL_COLORS
	elif depth_band < 22:
		palette = STONE_COLORS
	else:
		palette = DEEP_COLORS
	var color: Color = palette[rng.randi_range(0, palette.size() - 1)]
	var tint := rng.randf_range(-0.035, 0.035)
	return Color(
		clampf(color.r + tint, 0.0, 1.0),
		clampf(color.g + tint, 0.0, 1.0),
		clampf(color.b + tint, 0.0, 1.0),
		1.0
	)


func _add_triangle(a: Vector2, b: Vector2, c: Vector2, color: Color, row: int, col: int) -> void:
	var points := PackedVector2Array([a, b, c])
	var center := (a + b + c) / 3.0
	var tile_kind := "soil"
	var hardness := 1
	if row >= 7 and row < 22:
		tile_kind = "stone"
		hardness = 2
	elif row >= 22:
		tile_kind = "deep_stone"
		hardness = 3
	var tile_id := terrain.size()
	terrain.append({
		"id": tile_id,
		"points": points,
		"center": center,
		"color": color,
		"row": row,
		"col": col,
		"kind": tile_kind,
		"hardness": hardness,
		"removed": false,
		"resource": "",
		"amount": 0
	})


func _generate_settlements() -> void:
	var positions := [WORLD_W * 0.18, WORLD_W * 0.50, WORLD_W * 0.82]
	for i in range(positions.size()):
		var x := float(positions[i]) + rng.randf_range(-80.0, 80.0)
		var people: Array = []
		for j in range(rng.randi_range(2, 5)):
			people.append({
				"name": NAME_POOL[rng.randi_range(0, NAME_POOL.size() - 1)],
				"offset": Vector2(rng.randf_range(-25.0, 25.0), rng.randf_range(-4.0, 3.0)),
				"phase": rng.randf_range(0.0, TAU)
			})
		settlements.append({
			"pos": Vector2(x, _surface_y_at(x)),
			"name": TOWN_NAMES[rng.randi_range(0, TOWN_NAMES.size() - 1)],
			"houses": rng.randi_range(2, 5),
			"people": people
		})


func _generate_deposits() -> void:
	var used: Dictionary = {}
	for i in range(88):
		var row := rng.randi_range(3, ROWS - 4)
		var col := rng.randi_range(1, COLS - 2)
		var tile_id := (row * COLS + col) * 2 + rng.randi_range(0, 1)
		if used.has(tile_id):
			continue
		used[tile_id] = true
		var kind := "ore" if rng.randf() < 0.65 else "oil"
		terrain[tile_id]["resource"] = kind
		terrain[tile_id]["amount"] = rng.randi_range(2, 5)


func _generate_anomalies() -> void:
	var used: Dictionary = {}
	var attempts := 0
	while anomalies.size() < 8 and attempts < 300:
		attempts += 1
		var row := rng.randi_range(9, ROWS - 5)
		var col := rng.randi_range(2, COLS - 3)
		var tile_id := (row * COLS + col) * 2 + rng.randi_range(0, 1)
		if used.has(tile_id) or terrain[tile_id]["resource"] != "":
			continue
		used[tile_id] = true
		terrain[tile_id]["resource"] = "anomaly"
		anomalies.append({
			"tile_id": tile_id,
			"pos": terrain[tile_id]["center"],
			"kind": rng.randi_range(0, 2),
			"phase": rng.randf_range(0.0, TAU),
			"discovered": false
		})


func _generate_trees() -> void:
	for i in range(34):
		var x := rng.randf_range(30.0, WORLD_W - 30.0)
		var near_town := false
		for town in settlements:
			if absf(x - town["pos"].x) < 115.0:
				near_town = true
				break
		if not near_town:
			trees.append({
				"pos": Vector2(x, _surface_y_at(x)),
				"scale": rng.randf_range(0.7, 1.3),
				"shade": rng.randf_range(0.0, 1.0)
			})


func _surface_y_at(world_x: float) -> float:
	var x := clampf(world_x / CELL_W, 0.0, float(COLS))
	var index := mini(int(floor(x)), COLS - 1)
	var fraction := x - float(index)
	return lerpf(float(surface_heights[index]), float(surface_heights[index + 1]), fraction)


func _body_hits_solid(center: Vector2) -> bool:
	var sample_offsets := [
		Vector2(-PLAYER_HALF_W + 1.0, -PLAYER_HALF_H + 2.0),
		Vector2(PLAYER_HALF_W - 1.0, -PLAYER_HALF_H + 2.0),
		Vector2(-PLAYER_HALF_W + 1.0, 0.0),
		Vector2(PLAYER_HALF_W - 1.0, 0.0),
		Vector2(-PLAYER_HALF_W + 1.0, PLAYER_HALF_H - 1.0),
		Vector2(PLAYER_HALF_W - 1.0, PLAYER_HALF_H - 1.0),
		Vector2(0.0, PLAYER_HALF_H - 1.0)
	]
	for offset in sample_offsets:
		if _is_solid_at(center + offset):
			return true
	return false


func _is_solid_at(point: Vector2) -> bool:
	if point.x < 0.0 or point.x >= WORLD_W:
		return true
	if point.y < _surface_y_at(point.x) - 5.0:
		return false
	if point.y > WORLD_BOTTOM:
		return true

	var col := clampi(int(floor(point.x / CELL_W)), 0, COLS - 1)
	var estimated_row := int(floor((point.y - _surface_y_at(point.x)) / CELL_H))
	for row in range(maxi(0, estimated_row - 1), mini(ROWS - 1, estimated_row + 1) + 1):
		for tile_col in range(maxi(0, col - 1), mini(COLS - 1, col + 1) + 1):
			var first_id := (row * COLS + tile_col) * 2
			for tile_offset in range(2):
				var tile: Dictionary = terrain[first_id + tile_offset]
				if not tile["removed"] and _point_in_triangle(point, tile["points"]):
					return true
	return false


func _point_in_triangle(p: Vector2, tri: PackedVector2Array) -> bool:
	var a: Vector2 = tri[0]
	var b: Vector2 = tri[1]
	var c: Vector2 = tri[2]
	var d1 := _cross(p - a, b - a)
	var d2 := _cross(p - b, c - b)
	var d3 := _cross(p - c, a - c)
	var has_neg := d1 < -0.02 or d2 < -0.02 or d3 < -0.02
	var has_pos := d1 > 0.02 or d2 > 0.02 or d3 > 0.02
	return not (has_neg and has_pos)


func _cross(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x


func _find_tile_at(world_point: Vector2) -> int:
	var best := -1
	var best_distance := 100000.0
	for tile in terrain:
		if tile["removed"]:
			continue
		if _point_in_triangle(world_point, tile["points"]):
			return int(tile["id"])
		var distance: float = world_point.distance_to(tile["center"])
		if distance < best_distance and distance < 30.0:
			best_distance = distance
			best = int(tile["id"])
	return best


func _nearest_tile_to_player() -> int:
	var best := -1
	var best_distance := 100000.0
	for tile in terrain:
		if tile["removed"]:
			continue
		var distance: float = player_pos.distance_to(tile["center"])
		if distance < best_distance:
			best_distance = distance
			best = int(tile["id"])
	return best if best_distance <= 78.0 + float(tool_level - 1) * 12.0 else -1


func start_contract() -> void:
	contract_kind = "ore" if rng.randf() < 0.65 else "oil"
	contract_goal = rng.randi_range(5, 8)
	contract_progress = 0
	contract_reward = 45 + contract_goal * 10


func mine_selected() -> void:
	var tile_id := selected_tile_id
	if tile_id < 0 or tile_id >= terrain.size() or terrain[tile_id]["removed"]:
		tile_id = _nearest_tile_to_player()
	if tile_id < 0:
		selected_message = "Выбери треугольник земли рядом с персонажем."
		return
	mine_tile(tile_id)


func mine_tile(tile_id: int) -> void:
	if tile_id < 0 or tile_id >= terrain.size():
		return
	var tile: Dictionary = terrain[tile_id]
	if tile["removed"]:
		selected_message = "Здесь уже пустота. Выбери соседний треугольник."
		return

	var reach := 82.0 + float(tool_level - 1) * 15.0
	if player_pos.distance_to(tile["center"]) > reach:
		selected_tile_id = tile_id
		selected_message = "Слишком далеко. Подойди ближе к отмеченному треугольнику."
		return

	if int(tile["hardness"]) > tool_level:
		selected_message = "Порода слишком твёрдая. Нужен бур уровня %d." % int(tile["hardness"])
		play_tone(135.0, 0.12)
		return

	if ore_stock + oil_stock >= 36:
		selected_message = "Рюкзак переполнен. Продай руду и нефть в поселении."
		return

	tile["removed"] = true
	terrain[tile_id] = tile
	blocks_dug += 1
	selected_tile_id = -1

	match tile["resource"]:
		"ore":
			ore_stock += int(tile["amount"])
			if contract_kind == "ore":
				contract_progress = mini(contract_goal, contract_progress + int(tile["amount"]))
			selected_message = "Руда добыта: +%d. Пробито треугольников: %d." % [int(tile["amount"]), blocks_dug]
			play_tone(600.0, 0.17)
		"oil":
			oil_stock += int(tile["amount"])
			if contract_kind == "oil":
				contract_progress = mini(contract_goal, contract_progress + int(tile["amount"]))
			selected_message = "Нефтяная жила вскрыта: +%d. Пробито треугольников: %d." % [int(tile["amount"]), blocks_dug]
			play_tone(245.0, 0.2)
		"anomaly":
			stone_stock += 1
			selected_message = "Ты вскрыл пласт с аномальной энергией. Нажми F рядом, чтобы изучить."
			play_tone(850.0, 0.22)
		_:
			if tile["kind"] == "soil":
				stone_stock += 1
				selected_message = "Снят пласт мягкой земли. Треугольников выкопано: %d." % blocks_dug
			else:
				stone_stock += 2
				selected_message = "Каменная порода разбита. Треугольников выкопано: %d." % blocks_dug
			play_tone(360.0 if tile["kind"] == "soil" else 490.0, 0.12)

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
	if best_index < 0 or best_distance > 94.0:
		selected_message = "Аномалия не видна рядом. Прокопайся глубже и ищи фиолетовое свечение."
		return

	anomalies[best_index]["discovered"] = true
	relics += 1
	credits += 15
	selected_message = "Аномалия изучена: реликт %d/8 · +15 кредитов." % relics
	if relics >= anomalies.size():
		campaign_completed = true
		menu_mode = "ending"
		menu_selection = 0
		credits += 250
		selected_message = "Сердце Терравена пробуждено. Тайна глубин раскрыта!"
		play_tone(1050.0, 0.45)
	else:
		play_tone(920.0, 0.28)
	save_game()
	queue_redraw()


func trade_at_settlement() -> void:
	if not _near_settlement():
		selected_message = "Торговля доступна наверху, рядом с домами."
		return
	if ore_stock + oil_stock <= 0:
		selected_message = "Пока нечего продавать. Прокопайся до руды или нефти."
		return

	var ore_price := 6 + int((seed_value % 5 + day_number) % 4)
	var oil_price := 9 + int((seed_value % 6 + day_number * 2) % 5)
	var total := ore_stock * ore_price + oil_stock * oil_price
	credits += total
	selected_message = "Продано: +%d кредитов · руда %d · нефть %d." % [total, ore_price, oil_price]
	ore_stock = 0
	oil_stock = 0
	if contract_progress >= contract_goal:
		credits += contract_reward
		selected_message += " Контракт выполнен: бонус +%d!" % contract_reward
		start_contract()
	play_tone(735.0, 0.22)
	save_game()


func upgrade_tool() -> void:
	if not _near_settlement():
		selected_message = "Улучшения доступны у мастерской в поселении."
		return
	if tool_level >= 3:
		selected_message = "Бур уже максимального уровня."
		return
	var cost := 90 * tool_level
	if credits < cost:
		selected_message = "Улучшение стоит %d кредитов." % cost
		return
	credits -= cost
	tool_level += 1
	selected_message = "Бур улучшен до уровня %d. Теперь можно брать твёрдые пласты." % tool_level
	play_tone(810.0, 0.24)
	save_game()


func talk_to_villager() -> void:
	var nearest: Dictionary = {}
	var nearest_distance := 100000.0
	for town in settlements:
		var distance: float = player_pos.distance_to(town["pos"])
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = town
	if nearest.is_empty() or nearest_distance > 95.0:
		selected_message = "Подойди к жителям поселения и нажми C."
		return
	var people: Array = nearest["people"]
	var person: Dictionary = people[rng.randi_range(0, people.size() - 1)]
	var lines := [
		"Под холмами есть старые туннели. Мы слышим там гул.",
		"Мягкую землю копать легко, но глубже начинаются камни.",
		"Фиолетовый свет — след древней энергии.",
		"Не забывай возвращаться наверх и продавать добычу.",
		"Говорят, в самом низу спрятано сердце долины."
	]
	selected_message = "%s из %s: «%s»" % [
		person["name"], nearest["name"], lines[rng.randi_range(0, lines.size() - 1)]
	]
	play_tone(510.0, 0.12)


func _near_settlement() -> bool:
	for town in settlements:
		if player_pos.distance_to(town["pos"] + Vector2(0.0, -10.0)) < 100.0:
			return true
	return false


func _handle_world_click(screen_point: Vector2) -> void:
	var world_point := screen_point + camera_offset
	var tile_id := _find_tile_at(world_point)
	if tile_id >= 0:
		selected_tile_id = tile_id
		var tile: Dictionary = terrain[tile_id]
		var material_name := "земля" if tile["kind"] == "soil" else "камень"
		if tile["kind"] == "deep_stone":
			material_name = "глубинная порода"
		selected_message = "%s · глубина %.0f м · E или ЛКМ — выкопать треугольник." % [
			material_name, maxf(0.0, tile["center"].y - _surface_y_at(tile["center"].x))
		]
		if player_pos.distance_to(tile["center"]) <= 82.0 + float(tool_level - 1) * 15.0:
			mine_tile(tile_id)
		else:
			move_target_x = clampf(tile["center"].x, 30.0, WORLD_W - 30.0)
		return

	for town in settlements:
		var town_screen: Vector2 = town["pos"] - camera_offset
		if screen_point.distance_to(town_screen + Vector2(0.0, -25.0)) < 58.0:
			move_target_x = float(town["pos"].x)
			selected_message = "%s · дома: %d · жители: %d." % [
				town["name"], town["houses"], town["people"].size()
			]
			return

	move_target_x = clampf(world_point.x, 30.0, WORLD_W - 30.0)
	selected_message = "Идём по поверхности. Чтобы копать, выбери треугольник под ногами."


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
				mine_selected()
			KEY_F:
				scan_nearby()
			KEY_T:
				trade_at_settlement()
			KEY_U:
				upgrade_tool()
			KEY_C:
				talk_to_villager()
			KEY_SPACE:
				if player_grounded:
					player_velocity.y = -JUMP_SPEED
					player_grounded = false
					play_tone(310.0, 0.09)
			KEY_F1:
				generate_world()
				start_contract()
				save_game()
			KEY_F5:
				save_game()
			KEY_ESCAPE:
				save_game()
				menu_mode = "pause"
				menu_selection = 0
				queue_redraw()

	if event is InputEventMouseButton and event.pressed:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		var screen_position: Vector2 = mouse_event.position
		if menu_mode != "game":
			if mouse_event.button_index == MOUSE_BUTTON_LEFT:
				_handle_menu_click(screen_position)
			return
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if Rect2(1072.0, 12.0, 168.0, 58.0).has_point(screen_position):
				generate_world()
				start_contract()
				save_game()
				return
			if Rect2(900.0, 12.0, 150.0, 58.0).has_point(screen_position):
				save_game()
				return
			_handle_world_click(screen_position)
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			var world_point: Vector2 = screen_position + camera_offset
			move_target_x = clampf(world_point.x, 30.0, WORLD_W - 30.0)
			selected_message = "Путь проложен. Двигайся вдоль поверхности или прыгай через уступы."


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
	_draw_sky()
	draw_set_transform(-camera_offset, 0.0, Vector2.ONE)
	_draw_distant_ridges()
	_draw_terrain()
	_draw_surface_details()
	_draw_settlements()
	_draw_anomalies()
	_draw_player()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_hud()


func _draw_sky() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color("#667b8a"))
	draw_rect(Rect2(0.0, 0.0, VIEW_SIZE.x, 250.0), Color("#f0ad76"))
	draw_rect(Rect2(0.0, 190.0, VIEW_SIZE.x, 190.0), Color("#d88e70"))
	draw_circle(Vector2(1020.0, 180.0), 72.0, Color("#ffd18b"))
	draw_circle(Vector2(1020.0, 180.0), 93.0, _alpha(Color("#ffcd84"), 0.12))
	# Layered distant silhouettes make the surface read clearly as a side view.
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, 300), Vector2(150, 178), Vector2(270, 280), Vector2(440, 145),
		Vector2(590, 290), Vector2(760, 168), Vector2(925, 290), Vector2(1100, 150),
		Vector2(1280, 294), Vector2(1280, 520), Vector2(0, 520)
	]), Color("#576477"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, 350), Vector2(210, 242), Vector2(360, 342), Vector2(535, 228),
		Vector2(720, 350), Vector2(900, 238), Vector2(1080, 352), Vector2(1280, 245),
		Vector2(1280, 530), Vector2(0, 530)
	]), Color("#566b68"))
	for i in range(7):
		var cloud_x := fposmod(float(i) * 203.0 + 74.0, 1280.0)
		var cloud_y := 72.0 + float(i % 3) * 44.0
		draw_circle(Vector2(cloud_x, cloud_y), 18.0, _alpha(Color("#fff0d0"), 0.18))
		draw_circle(Vector2(cloud_x + 21.0, cloud_y + 4.0), 14.0, _alpha(Color("#fff0d0"), 0.15))


func _draw_distant_ridges() -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, _surface_y_at(0.0) + 100.0),
		Vector2(350.0, 280.0), Vector2(650.0, 310.0), Vector2(930.0, 270.0),
		Vector2(1300.0, 315.0), Vector2(1650.0, 264.0), Vector2(2050.0, 325.0),
		Vector2(WORLD_W, _surface_y_at(WORLD_W) + 100.0),
		Vector2(WORLD_W, WORLD_BOTTOM), Vector2(0.0, WORLD_BOTTOM)
	]), Color("#31434b"))


func _draw_terrain() -> void:
	var visible := Rect2(camera_offset - Vector2(60.0, 60.0), VIEW_SIZE + Vector2(120.0, 120.0))
	for tile in terrain:
		if tile["removed"]:
			continue
		var center: Vector2 = tile["center"]
		if not visible.has_point(center):
			continue
		var points: PackedVector2Array = tile["points"]
		draw_colored_polygon(points, tile["color"])
		draw_polyline(
			PackedVector2Array([points[0], points[1], points[2], points[0]]),
			Color("#25333c"), 1.15
		)
		_draw_tile_detail(tile)


func _draw_tile_detail(tile: Dictionary) -> void:
	var p: Vector2 = tile["center"]
	match tile["resource"]:
		"ore":
			draw_circle(p, 12.0, _alpha(Color("#70d8dc"), 0.14))
			draw_colored_polygon(PackedVector2Array([
				p + Vector2(0.0, -10.0), p + Vector2(8.0, 1.0),
				p + Vector2(2.0, 9.0), p + Vector2(-7.0, 4.0)
			]), Color("#9fe4df"))
			draw_line(p + Vector2(-3.0, 2.0), p + Vector2(2.0, -6.0), Color("#effff0"), 1.5)
		"oil":
			draw_circle(p, 10.0, Color("#282735"))
			draw_circle(p, 5.0, Color("#8c86b2"))
			draw_arc(p, 13.0, 0.0, TAU, 22, Color("#c2b5ed"), 1.5)
		"anomaly":
			var pulse := 1.0 + sin(animation_time * 2.4 + float(tile["id"])) * 0.15
			draw_circle(p, 15.0 * pulse, _alpha(Color("#b58cff"), 0.13))
			draw_arc(p, 13.0 * pulse, 0.0, TAU, 26, Color("#c39cff"), 1.8)
			draw_colored_polygon(PackedVector2Array([
				p + Vector2(0.0, -9.0), p + Vector2(7.0, 0.0),
				p + Vector2(0.0, 10.0), p + Vector2(-7.0, 0.0)
			]), Color("#d9b8ff"))


func _draw_surface_details() -> void:
	# A narrow living grass layer follows the gently rolling top contour.
	var grass_line := PackedVector2Array()
	for point in surface_points:
		grass_line.append(point + Vector2(0.0, -1.0))
	draw_polyline(grass_line, Color("#263f35"), 8.0)
	draw_polyline(grass_line, Color("#81945e"), 4.0)
	for tree in trees:
		var p: Vector2 = tree["pos"]
		var s: float = tree["scale"]
		var leaf := Color("#23483f").lerp(Color("#37644c"), float(tree["shade"]))
		draw_line(p, p + Vector2(0.0, -22.0 * s), Color("#51453a"), 4.0 * s)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0.0, -68.0 * s),
			p + Vector2(22.0 * s, -24.0 * s),
			p + Vector2(-22.0 * s, -24.0 * s)
		]), leaf.darkened(0.08))
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0.0, -48.0 * s),
			p + Vector2(27.0 * s, -6.0 * s),
			p + Vector2(-27.0 * s, -6.0 * s)
		]), leaf)


func _draw_settlements() -> void:
	for town_index in range(settlements.size()):
		var town: Dictionary = settlements[town_index]
		var p: Vector2 = town["pos"]
		draw_line(p + Vector2(-72.0, 0.0), p + Vector2(72.0, 0.0), Color("#a58a61"), 3.0)
		var house_count: int = int(town["houses"])
		for house_index in range(house_count):
			var col := house_index % 3
			var row := int(house_index / 3)
			var hp := p + Vector2(float(col - 1) * 43.0 - 20.0, -15.0 - float(row) * 4.0)
			draw_rect(Rect2(hp, Vector2(34.0, 24.0)), Color("#e0c49a"))
			draw_colored_polygon(PackedVector2Array([
				hp + Vector2(-5.0, 2.0), hp + Vector2(17.0, -18.0), hp + Vector2(39.0, 2.0)
			]), Color("#a65d4b"))
			draw_rect(Rect2(hp + Vector2(7.0, 9.0), Vector2(7.0, 10.0)), Color("#f0b968"))
			draw_rect(Rect2(hp + Vector2(22.0, 10.0), Vector2(7.0, 14.0)), Color("#6a4f42"))
		for person in town["people"]:
			var offset: Vector2 = person["offset"]
			var bob := sin(animation_time * 2.5 + float(person["phase"])) * 1.4
			var vp := p + offset + Vector2(0.0, -7.0 + bob)
			draw_circle(vp + Vector2(0.0, 6.0), 7.0, Color("#3a3b3e"))
			draw_circle(vp, 5.0, Color("#f1d4aa"))
			draw_line(vp + Vector2(0.0, 4.0), vp + Vector2(0.0, 16.0), Color("#536d80"), 3.0)
		draw_string(ThemeDB.fallback_font, p + Vector2(-54.0, -91.0), town["name"], HORIZONTAL_ALIGNMENT_LEFT, 115, 13, Color("#fff0cf"))


func _draw_anomalies() -> void:
	for anomaly in anomalies:
		if anomaly["discovered"]:
			continue
		var p: Vector2 = anomaly["pos"]
		var phase: float = animation_time * 1.8 + float(anomaly["phase"])
		var col: Color = ANOMALY_COLORS[int(anomaly["kind"])]
		var radius := 20.0 + sin(phase) * 3.0
		draw_circle(p, radius + 10.0, _alpha(col, 0.07))
		draw_arc(p, radius, 0.0, TAU, 40, _alpha(col, 0.8), 2.0)
		for k in range(4):
			var angle: float = phase + float(k) * TAU / 4.0
			draw_circle(p + Vector2(cos(angle), sin(angle)) * 30.0, 2.6, col)


func _draw_player() -> void:
	var bob := sin(animation_time * 8.0) * (1.3 if player_grounded else 0.0)
	draw_circle(player_pos + Vector2(0.0, 15.0), 12.0, _alpha(Color("#111820"), 0.35))
	if move_target_x != NO_TARGET:
		draw_arc(Vector2(move_target_x, _surface_y_at(move_target_x) - 8.0), 9.0, 0.0, TAU, 24, Color("#f2d89e"), 1.4)
	draw_colored_polygon(PackedVector2Array([
		player_pos + Vector2(-8.0, -12.0 + bob),
		player_pos + Vector2(8.0, -12.0 + bob),
		player_pos + Vector2(9.0, 12.0 + bob),
		player_pos + Vector2(-9.0, 12.0 + bob)
	]), Color("#bd895f"))
	draw_circle(player_pos + Vector2(0.0, -18.0 + bob), 7.0, Color("#f0d0a6"))
	draw_arc(player_pos + Vector2(0.0, -19.0 + bob), 7.0, PI, TAU, 16, Color("#394a53"), 2.5)
	draw_line(player_pos + Vector2(8.0, -4.0), player_pos + Vector2(14.0, 8.0), Color("#ddd3ba"), 2.5)


func _draw_hud() -> void:
	draw_rect(Rect2(0.0, 0.0, VIEW_SIZE.x, 82.0), Color("#151e2a"))
	draw_rect(Rect2(0.0, 80.0, VIEW_SIZE.x, 2.0), Color("#59665f"))
	draw_string(ThemeDB.fallback_font, Vector2(30.0, 36.0), "TERAVEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color("#eadbbd"))
	draw_string(ThemeDB.fallback_font, Vector2(32.0, 59.0), "МИР ПОД НОГАМИ", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8fb0a2"))
	draw_string(ThemeDB.fallback_font, Vector2(255.0, 31.0), "ДЕНЬ %02d" % day_number, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#e4d7b8"))
	draw_string(ThemeDB.fallback_font, Vector2(255.0, 55.0), "ГЛУБИНА %.0f м" % deepest_depth, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#91b9b1"))
	draw_string(ThemeDB.fallback_font, Vector2(430.0, 31.0), "РУДА %02d" % ore_stock, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#d3e2d6"))
	draw_string(ThemeDB.fallback_font, Vector2(535.0, 31.0), "НЕФТЬ %02d" % oil_stock, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#c7b9e8"))
	draw_string(ThemeDB.fallback_font, Vector2(650.0, 31.0), "РЕЛИКТЫ %d/8" % relics, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#87e3d8"))
	draw_string(ThemeDB.fallback_font, Vector2(650.0, 56.0), "КРЕДИТЫ %d" % credits, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#efce8c"))
	draw_string(ThemeDB.fallback_font, Vector2(800.0, 31.0), "БУР УР.%d" % tool_level, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#b3c9b4"))
	draw_string(ThemeDB.fallback_font, Vector2(800.0, 55.0), "ВЫКОПАНО %d" % blocks_dug, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#b3c9b4"))
	_draw_button(Rect2(900.0, 12.0, 150.0, 56.0), "СОХРАНИТЬ", Color("#334b4b"))
	_draw_button(Rect2(1072.0, 12.0, 168.0, 56.0), "НОВАЯ ДОЛИНА", Color("#675343"))

	draw_rect(Rect2(0.0, 638.0, VIEW_SIZE.x, 82.0), Color("#151e2a"))
	draw_rect(Rect2(0.0, 638.0, VIEW_SIZE.x, 2.0), Color("#59665f"))
	var contract_text := "КОНТРАКТ: сдать %d ед. %s · %d/%d · награда %d" % [
		contract_goal, "руды" if contract_kind == "ore" else "нефти", contract_progress, contract_goal, contract_reward
	]
	draw_string(ThemeDB.fallback_font, Vector2(30.0, 662.0), contract_text, HORIZONTAL_ALIGNMENT_LEFT, 590, 13, Color("#e8d8b8"))
	draw_string(ThemeDB.fallback_font, Vector2(30.0, 693.0), selected_message, HORIZONTAL_ALIGNMENT_LEFT, 770, 12, Color("#b8c9bd"))
	draw_string(ThemeDB.fallback_font, Vector2(815.0, 662.0), "A/D ИДТИ · ПРОБЕЛ ПРЫЖОК · ЛКМ КОПАТЬ · E КОПАТЬ", HORIZONTAL_ALIGNMENT_LEFT, 450, 10, Color("#91b9b1"))
	draw_string(ThemeDB.fallback_font, Vector2(815.0, 686.0), "F СКАН · T ТОРГОВЛЯ · U БУР · C ЖИТЕЛИ · ESC ПАУЗА", HORIZONTAL_ALIGNMENT_LEFT, 450, 10, Color("#91b9b1"))


func _draw_button(rect: Rect2, label: String, color: Color) -> void:
	draw_rect(rect, color)
	draw_rect(rect, color.lightened(0.18), false, 1.2)
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(12.0, 34.0), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 20.0, 12, Color("#f2e7d0"))


func _draw_title_backdrop() -> void:
	if title_texture != null:
		draw_texture_rect(title_texture, Rect2(Vector2.ZERO, VIEW_SIZE), false)
	else:
		_draw_sky()
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), _alpha(Color("#07111d"), 0.2))


func _draw_title_menu() -> void:
	_draw_title_backdrop()
	draw_rect(Rect2(62.0, 72.0, 535.0, 584.0), _alpha(Color("#111a27"), 0.90))
	draw_rect(Rect2(62.0, 72.0, 535.0, 584.0), _alpha(Color("#eacb91"), 0.72), false, 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(108.0, 174.0), "TERAVEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 52, Color("#f0dfc0"))
	draw_string(ThemeDB.fallback_font, Vector2(110.0, 210.0), "ТЫ КОПАЕШЬ НЕ В БЛОКИ. ТЫ КОПАЕШЬ В МИР.", HORIZONTAL_ALIGNMENT_LEFT, 440, 13, Color("#a9d0c4"))
	draw_line(Vector2(110.0, 232.0), Vector2(545.0, 232.0), _alpha(Color("#d4ad72"), 0.75), 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(110.0, 268.0), "Исследуй недра треугольной земли.", HORIZONTAL_ALIGNMENT_LEFT, 440, 16, Color("#d1d8ce"))
	var labels := ["НОВАЯ ЭКСПЕДИЦИЯ", "ПРОДОЛЖИТЬ", "УПРАВЛЕНИЕ", "ВЫЙТИ"]
	for i in range(4):
		_draw_menu_button(Rect2(115.0, 315.0 + float(i) * 68.0, 415.0, 54.0), labels[i], i == menu_selection, i == 1 and not has_save)
	draw_string(ThemeDB.fallback_font, Vector2(110.0, 612.0), "2D СБОКУ · НЕРЕГУЛЯРНЫЕ ПОРОДЫ · РУЧНАЯ ДОБЫЧА", HORIZONTAL_ALIGNMENT_LEFT, 450, 10, Color("#8ba79e"))
	draw_string(ThemeDB.fallback_font, Vector2(820.0, 660.0), "F11 — ПОЛНЫЙ ЭКРАН", HORIZONTAL_ALIGNMENT_LEFT, 330, 13, Color("#f0dfc0"))


func _draw_pause_menu() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), _alpha(Color("#07101a"), 0.66))
	draw_rect(Rect2(405.0, 165.0, 470.0, 410.0), Color("#17232c"))
	draw_rect(Rect2(405.0, 165.0, 470.0, 410.0), _alpha(Color("#eacb91"), 0.75), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(530.0, 232.0), "ЭКСПЕДИЦИЯ НА ПАУЗЕ", HORIZONTAL_ALIGNMENT_LEFT, 280, 23, Color("#f0dfc0"))
	var labels := ["ПРОДОЛЖИТЬ", "НОВАЯ ДОЛИНА", "УПРАВЛЕНИЕ", "В ГЛАВНОЕ МЕНЮ"]
	for i in range(4):
		_draw_menu_button(Rect2(450.0, 267.0 + float(i) * 62.0, 380.0, 50.0), labels[i], i == menu_selection)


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
	draw_string(ThemeDB.fallback_font, Vector2(448.0, 395.0), "СЕРДЦЕ ДОЛИНЫ ПРОБУЖДЕНО", HORIZONTAL_ALIGNMENT_LEFT, 400, 22, Color("#f0dfc0"))
	draw_string(ThemeDB.fallback_font, Vector2(430.0, 425.0), "Восемь реликтов найдены. Тайна глубин раскрыта.", HORIZONTAL_ALIGNMENT_LEFT, 430, 14, Color("#c4d5ca"))
	_draw_menu_button(Rect2(450.0, 450.0, 380.0, 50.0), "НОВАЯ ЭКСПЕДИЦИЯ", menu_selection == 0)
	_draw_menu_button(Rect2(450.0, 514.0, 380.0, 50.0), "В ГЛАВНОЕ МЕНЮ", menu_selection == 1)


func _draw_help_menu() -> void:
	if menu_return_to == "title":
		_draw_title_backdrop()
	else:
		draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), _alpha(Color("#07101a"), 0.68))
	draw_rect(Rect2(300.0, 100.0, 680.0, 525.0), Color("#17232c"))
	draw_rect(Rect2(300.0, 100.0, 680.0, 525.0), _alpha(Color("#eacb91"), 0.75), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(390.0, 164.0), "УПРАВЛЕНИЕ И ПРАВИЛА", HORIZONTAL_ALIGNMENT_LEFT, 520, 27, Color("#f0dfc0"))
	var controls := [
		["A / D или стрелки", "Ходить влево и вправо"],
		["Пробел", "Прыгать через уступы"],
		["Левая кнопка мыши", "Выбрать или выкопать треугольник"],
		["E", "Выкопать выбранный треугольник"],
		["F", "Исследовать близкую аномалию"],
		["T", "Продать руду и нефть в поселении"],
		["U", "Улучшить бур в поселении"],
		["C", "Поговорить с жителем"],
		["Правая кнопка мыши", "Идти вдоль поверхности"],
		["F5 / F1 / ESC / F11", "Сохранить / новая долина / пауза / экран"]
	]
	for i in range(controls.size()):
		var y := 207.0 + float(i) * 32.0
		draw_string(ThemeDB.fallback_font, Vector2(365.0, y), controls[i][0], HORIZONTAL_ALIGNMENT_LEFT, 205, 13, Color("#e8c58a"))
		draw_string(ThemeDB.fallback_font, Vector2(590.0, y), controls[i][1], HORIZONTAL_ALIGNMENT_LEFT, 340, 13, Color("#d1d8ce"))
	_draw_menu_button(Rect2(455.0, 562.0, 370.0, 48.0), "НАЗАД", true)


func _draw_menu_button(rect: Rect2, label: String, selected: bool, disabled: bool = false) -> void:
	var fill := Color("#6a543c") if selected else Color("#263743")
	if disabled:
		fill = Color("#283039")
	draw_rect(rect, fill)
	draw_rect(rect, _alpha(Color("#eacb91"), 0.72 if selected else 0.35), false, 1.4)
	if selected:
		draw_rect(Rect2(rect.position.x + 7.0, rect.position.y + 7.0, 3.0, rect.size.y - 14.0), Color("#f0d39a"))
	var text_color := Color("#8e9692") if disabled else Color("#f3e5cd")
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(20.0, rect.size.y * 0.66), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 38.0, 15, text_color)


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
			2:
				menu_return_to = "title"
				menu_mode = "help"
			3:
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
		if Rect2(455.0, 562.0, 370.0, 48.0).has_point(p):
			menu_mode = menu_return_to
			menu_selection = 0
		return
	if menu_mode == "ending":
		for i in range(2):
			if Rect2(450.0, 450.0 + float(i) * 64.0, 380.0, 50.0).has_point(p):
				menu_selection = i
				_activate_menu_selection()
				return
	var base_y := 315.0 if menu_mode == "title" else 267.0
	for i in range(4):
		var rect := Rect2(115.0, base_y + float(i) * 68.0, 415.0, 54.0) if menu_mode == "title" else Rect2(450.0, base_y + float(i) * 62.0, 380.0, 50.0)
		if rect.has_point(p):
			menu_selection = i
			_activate_menu_selection()
			return


func _alpha(color: Color, amount: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(amount, 0.0, 1.0))


func make_audio() -> void:
	if audio_player == null:
		audio_player = AudioStreamPlayer.new()
		add_child(audio_player)


func play_tone(freq: float, duration: float = 0.2) -> void:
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
	config.set_value("game", "stone_stock", stone_stock)
	config.set_value("game", "relics", relics)
	config.set_value("game", "campaign_completed", campaign_completed)
	config.set_value("game", "tool_level", tool_level)
	config.set_value("game", "day_number", day_number)
	config.set_value("game", "day_clock", day_clock)
	config.set_value("game", "contract_kind", contract_kind)
	config.set_value("game", "contract_goal", contract_goal)
	config.set_value("game", "contract_progress", contract_progress)
	config.set_value("game", "contract_reward", contract_reward)
	config.set_value("game", "blocks_dug", blocks_dug)
	config.set_value("game", "deepest_depth", deepest_depth)
	config.set_value("player", "position", player_pos)
	var removed := PackedInt32Array()
	for tile in terrain:
		if tile["removed"]:
			removed.append(int(tile["id"]))
	config.set_value("world", "removed", removed)
	var found := PackedInt32Array()
	for i in range(anomalies.size()):
		if anomalies[i]["discovered"]:
			found.append(i)
	config.set_value("world", "found_anomalies", found)
	var error := config.save(SAVE_PATH)
	if error == OK:
		has_save = true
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
	stone_stock = int(config.get_value("game", "stone_stock", 0))
	relics = int(config.get_value("game", "relics", 0))
	campaign_completed = bool(config.get_value("game", "campaign_completed", relics >= 8))
	tool_level = clampi(int(config.get_value("game", "tool_level", 1)), 1, 3)
	day_number = maxi(1, int(config.get_value("game", "day_number", 1)))
	day_clock = float(config.get_value("game", "day_clock", 0.0))
	contract_kind = String(config.get_value("game", "contract_kind", "ore"))
	contract_goal = int(config.get_value("game", "contract_goal", 6))
	contract_progress = int(config.get_value("game", "contract_progress", 0))
	contract_reward = int(config.get_value("game", "contract_reward", 55))
	blocks_dug = int(config.get_value("game", "blocks_dug", 0))
	deepest_depth = float(config.get_value("game", "deepest_depth", 0.0))
	player_pos = config.get_value("player", "position", player_pos)
	var removed: PackedInt32Array = config.get_value("world", "removed", PackedInt32Array())
	for tile_id in removed:
		if tile_id >= 0 and tile_id < terrain.size():
			terrain[tile_id]["removed"] = true
	var found: PackedInt32Array = config.get_value("world", "found_anomalies", PackedInt32Array())
	for anomaly_index in found:
		if anomaly_index >= 0 and anomaly_index < anomalies.size():
			anomalies[anomaly_index]["discovered"] = true
	selected_message = "Экспедиция загружена · seed %d." % seed_value
	return true
