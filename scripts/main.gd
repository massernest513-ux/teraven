extends Node2D
## TERAVEN — side-view excavation through a Delaunay mesh of random earth points.

const VIEW := Vector2(1280.0, 720.0)
const WORLD_W := 2496.0
const WORLD_BOTTOM := 2450.0
const SURFACE_STEP := 32.0
const RANDOM_POINTS := 760
const MIN_SPACING := 48.0
const POISSON_CELL := 64.0
const BUCKET_SIZE := 120.0
const BUCKET_COLS := 21
const BUCKET_ROWS := 21
const PLAYER_W := 9.0
const PLAYER_H := 17.0
const SPEED := 190.0
const GRAVITY := 1120.0
const JUMP := 390.0
const SAVE_PATH := "user://teraven_pointmesh_save.cfg"
const NO_TARGET := -10000.0
const SOIL := Color("#9c704d")
const SOIL_DARK := Color("#6f503a")
const ANOMALY_COLORS := [Color("#78e7df"), Color("#b993ff"), Color("#edc875")]

const NAMES := ["Ари", "Мира", "Томас", "Эдда", "Нико", "Лена", "Орен", "Вера", "Сорен", "Илья", "Кира", "Марек", "Далия", "Руна", "Финн", "Альма"]
const TOWNS := ["Моссвелл", "Янтарная Лощина", "Тихий Хребет", "Папоротниковый Брод", "Низкая Гавань", "Сумеречье"]

var rng := RandomNumberGenerator.new()
var points := PackedVector2Array()
var point_alive := PackedByteArray()
var point_faces: Array = []
var point_links: Array = []
var faces: Array = []
var buckets: Array = []
var surface := PackedVector2Array()
var surface_heights: Array = []
var trees: Array = []
var towns: Array = []
var anomalies: Array = []

var player := Vector2(1200.0, 170.0)
var velocity := Vector2.ZERO
var grounded := false
var camera := Vector2.ZERO
var move_target := NO_TARGET
var selected_point := -1

var seed_value := 0
var credits := 45
var ore := 0
var oil := 0
var stone := 0
var relics := 0
var dug_faces := 0
var deepest := 0.0
var drill_level := 1
var day := 1
var day_clock := 0.0
var anim := 0.0

var contract_type := "ore"
var contract_goal := 6
var contract_progress := 0
var contract_reward := 55

var notice := "Добро пожаловать в Терравен."
var audio: AudioStreamPlayer
var screen := "title"
var menu_back := "title"
var menu_choice := 0
var has_save := false
var completed := false
var title_art: Texture2D


func _ready() -> void:
	audio = AudioStreamPlayer.new()
	audio.volume_db = -6.0
	add_child(audio)
	title_art = load("res://assets/teraven_splash.svg") as Texture2D
	get_window().size_changed.connect(_on_resize)
	if DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_FULLSCREEN
	has_save = load_game()
	if not has_save:
		new_world()
		new_contract()
	screen = "title"
	queue_redraw()


func _on_resize() -> void:
	queue_redraw()


func toggle_fullscreen() -> void:
	var win := get_window()
	if win.mode == Window.MODE_FULLSCREEN or win.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
		win.mode = Window.MODE_WINDOWED
		win.size = Vector2i(1280, 720)
		win.position = (DisplayServer.screen_get_size() - win.size) / 2
	else:
		win.mode = Window.MODE_FULLSCREEN
	queue_redraw()


func _process(delta: float) -> void:
	anim += delta
	if screen != "game":
		queue_redraw()
		return
	day_clock += delta
	if day_clock >= 100.0:
		day_clock -= 100.0
		day += 1
		notice = "День %d. Цены на рынке обновились." % day
		save_game()
	var dir := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir += 1.0
	var speed := SPEED * (1.0 + float(drill_level - 1) * 0.055)
	if dir != 0.0:
		move_target = NO_TARGET
		velocity.x = dir * speed
	elif move_target != NO_TARGET:
		var dx := move_target - player.x
		if absf(dx) < 5.0:
			move_target = NO_TARGET
			velocity.x = move_toward(velocity.x, 0.0, speed * 7.0 * delta)
		else:
			velocity.x = signf(dx) * speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 7.0 * delta)
	_physics(delta)
	player.x = clampf(player.x, PLAYER_W, WORLD_W - PLAYER_W)
	player.y = clampf(player.y, 100.0, WORLD_BOTTOM)
	deepest = maxf(deepest, maxf(0.0, player.y - surface_y(player.x)))
	camera.x = clampf(player.x - VIEW.x * 0.5, 0.0, WORLD_W - VIEW.x)
	camera.y = clampf(player.y - 400.0, 0.0, WORLD_BOTTOM - VIEW.y + 100.0)
	queue_redraw()


func _physics(delta: float) -> void:
	var near_top := player.y < surface_y(player.x) + 52.0
	var next_x := player.x + velocity.x * delta
	if near_top and grounded:
		var top_y := surface_y(next_x)
		if solid_at(Vector2(next_x, top_y + 5.0)):
			player.x = next_x
			player.y = top_y - PLAYER_H - 1.0
		else:
			player.x = next_x
			grounded = false
	else:
		if not body_solid(Vector2(next_x, player.y)):
			player.x = next_x
		else:
			velocity.x = 0.0
			move_target = NO_TARGET
	velocity.y = minf(velocity.y + GRAVITY * delta, 720.0)
	var next_y := player.y + velocity.y * delta
	if body_solid(Vector2(player.x, next_y)):
		if velocity.y > 0.0:
			grounded = true
		velocity.y = 0.0
	else:
		player.y = next_y
		grounded = false


func new_world(forced_seed: int = -1) -> void:
	if forced_seed < 0:
		rng.randomize()
		seed_value = int(rng.randi())
	else:
		seed_value = forced_seed
	rng.seed = seed_value
	faces.clear()
	points = PackedVector2Array()
	point_alive = PackedByteArray()
	point_faces.clear()
	point_links.clear()
	buckets.clear()
	surface = PackedVector2Array()
	surface_heights.clear()
	trees.clear()
	towns.clear()
	anomalies.clear()
	credits = 45
	ore = 0
	oil = 0
	stone = 0
	relics = 0
	dug_faces = 0
	deepest = 0.0
	drill_level = 1
	day = 1
	day_clock = 0.0
	contract_progress = 0
	completed = false
	selected_point = -1
	move_target = NO_TARGET
	velocity = Vector2.ZERO
	grounded = false
	make_surface()
	make_mesh()
	make_towns()
	make_deposits()
	make_anomalies()
	make_trees()
	player = Vector2(WORLD_W * 0.5, surface_y(WORLD_W * 0.5) - PLAYER_H - 2.0)
	camera = Vector2.ZERO
	notice = "Долина создана · seed %d · удаляй вершины, чтобы обрушать грани." % seed_value
	queue_redraw()


func make_surface() -> void:
	var noise_knots: Array = []
	for i in range(15):
		noise_knots.append(rng.randf_range(-1.0, 1.0))
	var x := 0.0
	while x <= WORLD_W + 0.01:
		var kp := x / (WORLD_W / 14.0)
		var ki := clampi(int(floor(kp)), 0, 13)
		var blend := kp - float(ki)
		var eased := blend * blend * (3.0 - 2.0 * blend)
		var noise := lerpf(float(noise_knots[ki]), float(noise_knots[ki + 1]), eased)
		var hills := sin(x * 0.0041 + 0.5) * 25.0 + sin(x * 0.0085 + 2.0) * 9.0
		var fine := sin(x * 0.018 + 0.7) * 2.2
		var y := 210.0 + hills + fine + noise * 5.5
		surface.append(Vector2(x, y))
		surface_heights.append(y)
		x += SURFACE_STEP


func surface_y(world_x: float) -> float:
	if surface.size() < 2:
		return 210.0
	var x := clampf(world_x, 0.0, WORLD_W)
	var i := clampi(int(floor(x / SURFACE_STEP)), 0, surface.size() - 2)
	var fraction := (x - surface[i].x) / maxf(0.001, surface[i + 1].x - surface[i].x)
	return lerpf(surface[i].y, surface[i + 1].y, fraction)


func make_mesh() -> void:
	# Boundary points close the soil volume; inner points are random, not a grid.
	for p in surface:
		points.append(p)
	var y := surface_y(0.0) + 60.0
	while y < WORLD_BOTTOM - 20.0:
		points.append(Vector2(0.0, y))
		y += 70.0
	y = surface_y(WORLD_W) + 60.0
	while y < WORLD_BOTTOM - 20.0:
		points.append(Vector2(WORLD_W, y))
		y += 70.0
	var bx := 52.0
	while bx < WORLD_W - 25.0:
		points.append(Vector2(bx + rng.randf_range(-5.0, 5.0), WORLD_BOTTOM + rng.randf_range(-3.0, 3.0)))
		bx += 56.0

	# Poisson-like random points prevent clumps without forming rows or columns.
	var spatial: Dictionary = {}
	var accepted := 0
	var attempts := 0
	while accepted < RANDOM_POINTS and attempts < RANDOM_POINTS * 70:
		attempts += 1
		var x := rng.randf_range(18.0, WORLD_W - 18.0)
		var y_pos := rng.randf_range(surface_y(x) + 30.0, WORLD_BOTTOM - 28.0)
		var candidate := Vector2(x, y_pos)
		var cell := Vector2i(int(floor(x / POISSON_CELL)), int(floor(y_pos / POISSON_CELL)))
		var spacing := rng.randf_range(MIN_SPACING, MIN_SPACING + 18.0)
		var valid := true
		for cy in range(cell.y - 1, cell.y + 2):
			for cx in range(cell.x - 1, cell.x + 2):
				var key := Vector2i(cx, cy)
				if not spatial.has(key):
					continue
				for other in spatial[key]:
					if candidate.distance_to(other) < spacing:
						valid = false
						break
				if not valid:
					break
			if not valid:
				break
		if valid:
			points.append(candidate)
			if not spatial.has(cell):
				spatial[cell] = []
			spatial[cell].append(candidate)
			accepted += 1

	var triangulation: PackedInt32Array = Geometry2D.triangulate_delaunay(points)
	point_alive.resize(points.size())
	point_alive.fill(1)
	for i in range(points.size()):
		point_faces.append([])
		point_links.append([])
	for i in range(0, triangulation.size(), 3):
		var a_id: int = triangulation[i]
		var b_id: int = triangulation[i + 1]
		var c_id: int = triangulation[i + 2]
		var a: Vector2 = points[a_id]
		var b: Vector2 = points[b_id]
		var c: Vector2 = points[c_id]
		var center := (a + b + c) / 3.0
		if center.x < 0.0 or center.x > WORLD_W:
			continue
		if center.y < surface_y(center.x) - 2.0 or center.y > WORLD_BOTTOM + 2.0:
			continue
		if absf(cross(b - a, c - a)) < 60.0:
			continue
		add_face(a_id, b_id, c_id)
	build_buckets()


func face_color(center: Vector2) -> Color:
	var depth := maxf(0.0, center.y - surface_y(center.x))
	var color := SOIL.lerp(SOIL_DARK, clampf(depth / 2600.0, 0.0, 0.19))
	var tint := rng.randf_range(-0.022, 0.022)
	return Color(
		clampf(color.r + tint, 0.0, 1.0),
		clampf(color.g + tint, 0.0, 1.0),
		clampf(color.b + tint, 0.0, 1.0),
		1.0
	)


func add_face(a_id: int, b_id: int, c_id: int) -> void:
	var a: Vector2 = points[a_id]
	var b: Vector2 = points[b_id]
	var c: Vector2 = points[c_id]
	var tri_points := PackedVector2Array([a, b, c])
	var center := (a + b + c) / 3.0
	var depth := maxf(0.0, center.y - surface_y(center.x))
	var hardness := 1
	if depth > 420.0:
		hardness = 2
	if depth > 1150.0:
		hardness = 3
	var specks: Array = []
	for i in range(rng.randi_range(1, 3)):
		var root_u := sqrt(rng.randf())
		var v := rng.randf()
		var pos := a * (1.0 - root_u) + b * (root_u * (1.0 - v)) + c * (root_u * v)
		specks.append({"pos": pos, "radius": rng.randf_range(0.8, 1.8), "light": rng.randf() < 0.42})
	var face_id := faces.size()
	var ids := PackedInt32Array([a_id, b_id, c_id])
	faces.append({
		"id": face_id, "vertices": ids, "points": tri_points, "center": center,
		"color": face_color(center), "depth": depth, "hardness": hardness,
		"removed": false, "resource": "", "amount": 0, "specks": specks
	})
	for id in ids:
		point_faces[id].append(face_id)
	link_points(a_id, b_id)
	link_points(b_id, c_id)
	link_points(c_id, a_id)


func link_points(a: int, b: int) -> void:
	if not point_links[a].has(b):
		point_links[a].append(b)
	if not point_links[b].has(a):
		point_links[b].append(a)


func build_buckets() -> void:
	buckets.clear()
	for i in range(BUCKET_COLS * BUCKET_ROWS):
		buckets.append([])
	for face in faces:
		var p: PackedVector2Array = face["points"]
		var min_x := minf(p[0].x, minf(p[1].x, p[2].x))
		var max_x := maxf(p[0].x, maxf(p[1].x, p[2].x))
		var min_y := minf(p[0].y, minf(p[1].y, p[2].y))
		var max_y := maxf(p[0].y, maxf(p[1].y, p[2].y))
		var x0 := clampi(int(floor(min_x / BUCKET_SIZE)), 0, BUCKET_COLS - 1)
		var x1 := clampi(int(floor(max_x / BUCKET_SIZE)), 0, BUCKET_COLS - 1)
		var y0 := clampi(int(floor(min_y / BUCKET_SIZE)), 0, BUCKET_ROWS - 1)
		var y1 := clampi(int(floor(max_y / BUCKET_SIZE)), 0, BUCKET_ROWS - 1)
		for by in range(y0, y1 + 1):
			for bx in range(x0, x1 + 1):
				buckets[by * BUCKET_COLS + bx].append(int(face["id"]))


func make_towns() -> void:
	for position in [WORLD_W * 0.18, WORLD_W * 0.50, WORLD_W * 0.82]:
		var x := float(position) + rng.randf_range(-80.0, 80.0)
		var people: Array = []
		for i in range(rng.randi_range(2, 5)):
			people.append({
				"name": NAMES[rng.randi_range(0, NAMES.size() - 1)],
				"offset": Vector2(rng.randf_range(-25.0, 25.0), rng.randf_range(-4.0, 3.0)),
				"phase": rng.randf_range(0.0, TAU)
			})
		towns.append({
			"pos": Vector2(x, surface_y(x)),
			"name": TOWNS[rng.randi_range(0, TOWNS.size() - 1)],
			"houses": rng.randi_range(2, 5),
			"people": people
		})


func make_deposits() -> void:
	var placed := 0
	var attempts := 0
	while placed < 92 and attempts < 6000:
		attempts += 1
		var face_id := rng.randi_range(0, faces.size() - 1)
		var face: Dictionary = faces[face_id]
		var depth: float = face["depth"]
		if face["resource"] != "" or depth < 150.0 or depth > 1850.0:
			continue
		face["resource"] = "ore" if rng.randf() < 0.66 else "oil"
		face["amount"] = rng.randi_range(1, 3)
		faces[face_id] = face
		placed += 1


func make_anomalies() -> void:
	var attempts := 0
	while anomalies.size() < 8 and attempts < 6000:
		attempts += 1
		var face_id := rng.randi_range(0, faces.size() - 1)
		var face: Dictionary = faces[face_id]
		if face["resource"] != "" or float(face["depth"]) < 500.0 or float(face["depth"]) > 2200.0:
			continue
		face["resource"] = "anomaly"
		faces[face_id] = face
		anomalies.append({
			"face_id": face_id, "pos": face["center"], "kind": rng.randi_range(0, 2),
			"phase": rng.randf_range(0.0, TAU), "exposed": false, "discovered": false
		})


func make_trees() -> void:
	for i in range(34):
		var x := rng.randf_range(30.0, WORLD_W - 30.0)
		var near_town := false
		for town in towns:
			if absf(x - town["pos"].x) < 115.0:
				near_town = true
				break
		if not near_town:
			trees.append({"pos": Vector2(x, surface_y(x)), "scale": rng.randf_range(0.7, 1.3), "shade": rng.randf_range(0.0, 1.0)})


func solid_at(p: Vector2) -> bool:
	if p.x < 0.0 or p.x >= WORLD_W:
		return true
	if p.y < surface_y(p.x) - 4.0:
		return false
	if p.y > WORLD_BOTTOM:
		return true
	var bx := clampi(int(floor(p.x / BUCKET_SIZE)), 0, BUCKET_COLS - 1)
	var by := clampi(int(floor(p.y / BUCKET_SIZE)), 0, BUCKET_ROWS - 1)
	for face_id in buckets[by * BUCKET_COLS + bx]:
		var face: Dictionary = faces[face_id]
		if not face["removed"] and point_in_triangle(p, face["points"]):
			return true
	return false


func body_solid(p: Vector2) -> bool:
	var offsets := [
		Vector2(-PLAYER_W + 1.0, -PLAYER_H + 2.0), Vector2(PLAYER_W - 1.0, -PLAYER_H + 2.0),
		Vector2(-PLAYER_W + 1.0, 0.0), Vector2(PLAYER_W - 1.0, 0.0),
		Vector2(-PLAYER_W + 1.0, PLAYER_H - 1.0), Vector2(PLAYER_W - 1.0, PLAYER_H - 1.0),
		Vector2(0.0, PLAYER_H - 1.0)
	]
	for offset in offsets:
		if solid_at(p + offset):
			return true
	return false


func point_in_triangle(p: Vector2, tri: PackedVector2Array) -> bool:
	var a: Vector2 = tri[0]
	var b: Vector2 = tri[1]
	var c: Vector2 = tri[2]
	var d1 := cross(p - a, b - a)
	var d2 := cross(p - b, c - b)
	var d3 := cross(p - c, a - c)
	var neg := d1 < -0.02 or d2 < -0.02 or d3 < -0.02
	var pos := d1 > 0.02 or d2 > 0.02 or d3 > 0.02
	return not (neg and pos)


func cross(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x


func nearest_point(p: Vector2, max_distance: float = 100000.0) -> int:
	var best := -1
	var best_d := max_distance
	for i in range(points.size()):
		if point_alive[i] == 0:
			continue
		var d := p.distance_to(points[i])
		if d < best_d:
			best_d = d
			best = i
	return best


func nearest_for_player() -> int:
	return nearest_point(player, 104.0 + float(drill_level - 1) * 16.0)


func edge_has_face(a: int, b: int) -> bool:
	for face_id in point_faces[a]:
		var face: Dictionary = faces[face_id]
		if face["removed"]:
			continue
		var ids: PackedInt32Array = face["vertices"]
		for id in ids:
			if id == b:
				return true
	return false


func erase_point_geometry(point_id: int) -> Array:
	var affected: Array = point_faces[point_id].duplicate()
	var edge_candidates: Array = []
	for face_id in affected:
		var face: Dictionary = faces[face_id]
		face["removed"] = true
		faces[face_id] = face
		var ids: PackedInt32Array = face["vertices"]
		for i in range(3):
			var a: int = ids[i]
			var b: int = ids[(i + 1) % 3]
			if a != point_id and b != point_id:
				edge_candidates.append(Vector2i(a, b))
			if a != point_id:
				point_faces[a].erase(face_id)
	for neighbor in point_links[point_id].duplicate():
		point_links[neighbor].erase(point_id)
	for edge in edge_candidates:
		if not edge_has_face(edge.x, edge.y):
			point_links[edge.x].erase(edge.y)
			point_links[edge.y].erase(edge.x)
	point_links[point_id].clear()
	point_faces[point_id].clear()
	point_alive[point_id] = 0
	if selected_point == point_id:
		selected_point = -1
	return affected


func new_contract() -> void:
	contract_type = "ore" if rng.randf() < 0.65 else "oil"
	contract_goal = rng.randi_range(5, 8)
	contract_progress = 0
	contract_reward = 45 + contract_goal * 10


func mine_nearest() -> void:
	var point_id := selected_point
	if point_id < 0 or point_id >= points.size() or point_alive[point_id] == 0:
		point_id = nearest_for_player()
	if point_id < 0:
		notice = "Подойди к вершине сетки и нажми E."
		return
	mine_point(point_id)


func mine_point(point_id: int) -> void:
	if point_id < 0 or point_id >= points.size() or point_alive[point_id] == 0:
		return
	var reach := 104.0 + float(drill_level - 1) * 16.0
	if player.distance_to(points[point_id]) > reach:
		selected_point = point_id
		move_target = clampf(points[point_id].x, 30.0, WORLD_W - 30.0)
		notice = "Подойди ближе к отмеченной вершине."
		return
	var affected: Array = point_faces[point_id].duplicate()
	if affected.is_empty():
		notice = "У этой точки больше нет связей с землёй."
		return
	var required := 1
	for face_id in affected:
		required = maxi(required, int(faces[face_id]["hardness"]))
	if required > drill_level:
		notice = "Связанные пласты слишком твёрдые. Нужен бур уровня %d." % required
		play_tone(135.0, 0.12)
		return
	if ore + oil >= 36:
		notice = "Рюкзак переполнен. Вернись к поселению и продай добычу."
		return

	var ore_gain := 0
	var oil_gain := 0
	var stone_gain := 0
	var exposed := 0
	for face_id in affected:
		var face: Dictionary = faces[face_id]
		match face["resource"]:
			"ore":
				ore_gain += int(face["amount"])
			"oil":
				oil_gain += int(face["amount"])
			"anomaly":
				exposed += 1
				for i in range(anomalies.size()):
					if int(anomalies[i]["face_id"]) == face_id:
						anomalies[i]["exposed"] = true
			_:
				stone_gain += 1

	ore += ore_gain
	oil += oil_gain
	stone += stone_gain
	if contract_type == "ore":
		contract_progress = mini(contract_goal, contract_progress + ore_gain)
	else:
		contract_progress = mini(contract_goal, contract_progress + oil_gain)
	var removed := affected.size()
	erase_point_geometry(point_id)
	dug_faces += removed

	if ore_gain > 0 or oil_gain > 0:
		notice = "Удалена точка и %d граней · руда +%d · нефть +%d." % [removed, ore_gain, oil_gain]
		play_tone(600.0 if ore_gain > 0 else 250.0, 0.2)
	elif exposed > 0:
		notice = "Точка удалена вместе с %d гранями. Открыта аномалия!" % removed
		play_tone(850.0, 0.24)
	else:
		notice = "Точка и %d связанных граней удалены. Земля осыпалась." % removed
		play_tone(390.0, 0.14)
	save_game()
	queue_redraw()


func scan_anomaly() -> void:
	var best := -1
	var best_d := 100000.0
	for i in range(anomalies.size()):
		if anomalies[i]["discovered"] or not anomalies[i]["exposed"]:
			continue
		var d: float = player.distance_to(anomalies[i]["pos"])
		if d < best_d:
			best_d = d
			best = i
	if best < 0 or best_d > 104.0:
		notice = "Сигналов рядом нет. Сначала вскрой светящийся пласт."
		return
	anomalies[best]["discovered"] = true
	relics += 1
	credits += 15
	notice = "Аномалия изучена: реликт %d/8 · +15 кредитов." % relics
	if relics >= anomalies.size():
		completed = true
		screen = "ending"
		menu_choice = 0
		credits += 250
		notice = "Сердце Терравена пробуждено. Тайна глубин раскрыта!"
		play_tone(1050.0, 0.45)
	else:
		play_tone(920.0, 0.28)
	save_game()
	queue_redraw()


func near_town() -> bool:
	for town in towns:
		if player.distance_to(town["pos"] + Vector2(0.0, -10.0)) < 100.0:
			return true
	return false


func trade() -> void:
	if not near_town():
		notice = "Торговля доступна наверху, рядом с домами."
		return
	if ore + oil <= 0:
		notice = "Пока нечего продавать. Прокопайся до руды или нефти."
		return
	var ore_price := 6 + int((seed_value % 5 + day) % 4)
	var oil_price := 9 + int((seed_value % 6 + day * 2) % 5)
	var total := ore * ore_price + oil * oil_price
	credits += total
	notice = "Продано: +%d кредитов · руда %d · нефть %d." % [total, ore_price, oil_price]
	ore = 0
	oil = 0
	if contract_progress >= contract_goal:
		credits += contract_reward
		notice += " Контракт выполнен: бонус +%d!" % contract_reward
		new_contract()
	play_tone(735.0, 0.22)
	save_game()


func upgrade() -> void:
	if not near_town():
		notice = "Улучшения доступны у мастерской в поселении."
		return
	if drill_level >= 3:
		notice = "Бур уже максимального уровня."
		return
	var cost := 90 * drill_level
	if credits < cost:
		notice = "Улучшение стоит %d кредитов." % cost
		return
	credits -= cost
	drill_level += 1
	notice = "Бур улучшен до уровня %d." % drill_level
	play_tone(810.0, 0.24)
	save_game()


func talk() -> void:
	var nearest: Dictionary = {}
	var nearest_d := 100000.0
	for town in towns:
		var d: float = player.distance_to(town["pos"])
		if d < nearest_d:
			nearest_d = d
			nearest = town
	if nearest.is_empty() or nearest_d > 95.0:
		notice = "Подойди к жителям поселения и нажми C."
		return
	var people: Array = nearest["people"]
	var person: Dictionary = people[rng.randi_range(0, people.size() - 1)]
	var lines := [
		"Под холмами есть старые туннели. Мы слышим там гул.",
		"Каждая вершина держит несколько треугольных пластов.",
		"Фиолетовый свет — след древней энергии.",
		"Не забывай возвращаться наверх и продавать добычу.",
		"В глубине треугольники становятся крепче."
	]
	notice = "%s из %s: «%s»" % [person["name"], nearest["name"], lines[rng.randi_range(0, lines.size() - 1)]]
	play_tone(510.0, 0.12)


func world_click(screen_pos: Vector2) -> void:
	var world_pos: Vector2 = screen_pos + camera
	for town in towns:
		var town_screen: Vector2 = town["pos"] - camera
		if screen_pos.distance_to(town_screen + Vector2(0.0, -25.0)) < 58.0:
			move_target = float(town["pos"].x)
			notice = "%s · дома: %d · жители: %d." % [town["name"], town["houses"], town["people"].size()]
			return

	# Mouse click and E use exactly the same rule: remove the closest live point to the player.
	var id := nearest_point(player, 104.0 + float(drill_level - 1) * 16.0)
	if id >= 0:
		selected_point = id
		mine_point(id)
	else:
		notice = "Рядом нет доступной вершины земли. Подойди ближе к грунту."


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: InputEventKey = event as InputEventKey
		if key.keycode == KEY_F11 or (key.keycode == KEY_ENTER and key.alt_pressed):
			toggle_fullscreen()
			return
		if screen != "game":
			menu_key(key.keycode)
			return
		match key.keycode:
			KEY_E:
				mine_nearest()
			KEY_F:
				scan_anomaly()
			KEY_T:
				trade()
			KEY_U:
				upgrade()
			KEY_C:
				talk()
			KEY_SPACE:
				if grounded:
					velocity.y = -JUMP
					grounded = false
			KEY_F1:
				new_world()
				new_contract()
				save_game()
			KEY_F5:
				save_game()
			KEY_ESCAPE:
				save_game()
				screen = "pause"
				menu_choice = 0
				queue_redraw()

	if event is InputEventMouseButton and event.pressed:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		var pos: Vector2 = mouse.position
		if screen != "game":
			if mouse.button_index == MOUSE_BUTTON_LEFT:
				menu_click(pos)
			return
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if Rect2(1120.0, 12.0, 120.0, 56.0).has_point(pos):
				toggle_fullscreen()
			elif Rect2(980.0, 12.0, 130.0, 56.0).has_point(pos):
				new_world()
				new_contract()
				save_game()
			elif Rect2(860.0, 12.0, 110.0, 56.0).has_point(pos):
				save_game()
			else:
				world_click(pos)
		elif mouse.button_index == MOUSE_BUTTON_RIGHT:
			var wp: Vector2 = pos + camera
			move_target = clampf(wp.x, 30.0, WORLD_W - 30.0)
			notice = "Путь проложен. Двигайся вдоль поверхности или прыгай через уступы."


func _draw() -> void:
	if screen == "title":
		draw_title()
		return
	if screen == "help" and menu_back == "title":
		draw_title_backdrop()
		draw_help()
		return
	draw_world()
	if screen == "pause":
		draw_pause()
	elif screen == "help":
		draw_help()
	elif screen == "ending":
		draw_ending()


func draw_world() -> void:
	draw_sky()
	draw_set_transform(-camera, 0.0, Vector2.ONE)
	draw_ridges()
	draw_terrain()
	draw_surface()
	draw_towns()
	draw_anomalies()
	draw_player()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_hud()


func draw_sky() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#667b8a"))
	draw_rect(Rect2(0.0, 0.0, VIEW.x, 250.0), Color("#f0ad76"))
	draw_rect(Rect2(0.0, 190.0, VIEW.x, 190.0), Color("#d88e70"))
	draw_circle(Vector2(1020.0, 180.0), 72.0, Color("#ffd18b"))
	draw_circle(Vector2(1020.0, 180.0), 93.0, alpha(Color("#ffcd84"), 0.12))
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, 300), Vector2(150, 178), Vector2(270, 280), Vector2(440, 145),
		Vector2(590, 290), Vector2(760, 168), Vector2(925, 290), Vector2(1100, 150),
		Vector2(1280, 294), Vector2(1280, 520), Vector2(0, 520)
	]), Color("#576477"))


func draw_ridges() -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, surface_y(0) + 100), Vector2(350, 280), Vector2(650, 310),
		Vector2(930, 270), Vector2(1300, 315), Vector2(1650, 264),
		Vector2(2050, 325), Vector2(WORLD_W, surface_y(WORLD_W) + 100),
		Vector2(WORLD_W, WORLD_BOTTOM), Vector2(0, WORLD_BOTTOM)
	]), Color("#31434b"))


func draw_terrain() -> void:
	var visible := Rect2(camera - Vector2(60.0, 60.0), VIEW + Vector2(120.0, 120.0))
	for face in faces:
		if face["removed"]:
			continue
		var center: Vector2 = face["center"]
		if not visible.has_point(center):
			continue
		var poly: PackedVector2Array = face["points"]
		draw_colored_polygon(poly, face["color"])
		draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[0]]), Color("#59402f"), 1.4)
		for speck in face["specks"]:
			var speck_color := Color("#e0b98b") if speck["light"] else Color("#654733")
			draw_circle(speck["pos"], float(speck["radius"]), alpha(speck_color, 0.56))
		if face["resource"] == "ore":
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -9), center + Vector2(7, 0),
				center + Vector2(1, 8), center + Vector2(-7, 3)
			]), Color("#9fe4df"))
		elif face["resource"] == "oil":
			draw_circle(center, 7.0, Color("#282735"))
			draw_circle(center, 3.0, Color("#8c86b2"))

	for id in range(points.size()):
		if point_alive[id] != 0 and visible.has_point(points[id]):
			draw_circle(points[id], 1.65, Color("#503a2c"))
	if selected_point >= 0 and selected_point < points.size() and point_alive[selected_point] != 0:
		draw_arc(points[selected_point], 12.0 + sin(anim * 7.0) * 1.2, 0.0, TAU, 30, Color("#fff1c8"), 1.8)


func draw_surface() -> void:
	# The visible grass lip follows the same top-edge vertices as the mesh.
	# When a surface vertex is mined, its grass segments disappear too.
	for i in range(surface.size() - 1):
		if i >= point_alive.size() - 1:
			break
		if point_alive[i] == 0 or point_alive[i + 1] == 0:
			continue
		if not point_links[i].has(i + 1):
			continue
		var a: Vector2 = surface[i] + Vector2(0.0, -1.0)
		var b: Vector2 = surface[i + 1] + Vector2(0.0, -1.0)
		draw_line(a, b, Color("#263f35"), 8.0)
		draw_line(a, b, Color("#81945e"), 4.0)
	for tree in trees:
		var p: Vector2 = tree["pos"]
		var scale: float = tree["scale"]
		var leaf := Color("#23483f").lerp(Color("#37644c"), float(tree["shade"]))
		draw_line(p, p + Vector2(0, -22.0 * scale), Color("#51453a"), 4.0 * scale)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0, -68.0 * scale), p + Vector2(22.0 * scale, -24.0 * scale),
			p + Vector2(-22.0 * scale, -24.0 * scale)
		]), leaf.darkened(0.08))
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0, -48.0 * scale), p + Vector2(27.0 * scale, -6.0 * scale),
			p + Vector2(-27.0 * scale, -6.0 * scale)
		]), leaf)


func draw_towns() -> void:
	for town in towns:
		var p: Vector2 = town["pos"]
		draw_line(p + Vector2(-72, 0), p + Vector2(72, 0), Color("#a58a61"), 3)
		for h in range(int(town["houses"])):
			var col := h % 3
			var row := int(h / 3)
			var hp := p + Vector2(float(col - 1) * 43.0 - 20.0, -15.0 - float(row) * 4.0)
			draw_rect(Rect2(hp, Vector2(34, 24)), Color("#e0c49a"))
			draw_colored_polygon(PackedVector2Array([
				hp + Vector2(-5, 2), hp + Vector2(17, -18), hp + Vector2(39, 2)
			]), Color("#a65d4b"))
			draw_rect(Rect2(hp + Vector2(7, 9), Vector2(7, 10)), Color("#f0b968"))
			draw_rect(Rect2(hp + Vector2(22, 10), Vector2(7, 14)), Color("#6a4f42"))
		for person in town["people"]:
			var bob := sin(anim * 2.5 + float(person["phase"])) * 1.4
			var vp: Vector2 = p + person["offset"] + Vector2(0, -7 + bob)
			draw_circle(vp + Vector2(0, 6), 7, Color("#3a3b3e"))
			draw_circle(vp, 5, Color("#f1d4aa"))
			draw_line(vp + Vector2(0, 4), vp + Vector2(0, 16), Color("#536d80"), 3)
		draw_string(ThemeDB.fallback_font, p + Vector2(-54, -91), town["name"], HORIZONTAL_ALIGNMENT_LEFT, 115, 13, Color("#fff0cf"))


func draw_anomalies() -> void:
	for anomaly in anomalies:
		if anomaly["discovered"] or not anomaly["exposed"]:
			continue
		var p: Vector2 = anomaly["pos"]
		var phase: float = anim * 1.8 + float(anomaly["phase"])
		var col: Color = ANOMALY_COLORS[int(anomaly["kind"])]
		var radius := 18.0 + sin(phase) * 3.0
		draw_circle(p, radius + 10, alpha(col, 0.08))
		draw_arc(p, radius, 0, TAU, 40, alpha(col, 0.82), 2)
		for k in range(4):
			var angle: float = phase + float(k) * TAU / 4.0
			draw_circle(p + Vector2(cos(angle), sin(angle)) * 29.0, 2.5, col)


func draw_player() -> void:
	var bob := sin(anim * 8.0) * (1.3 if grounded else 0.0)
	draw_circle(player + Vector2(0, 15), 12, alpha(Color("#111820"), 0.35))
	if move_target != NO_TARGET:
		draw_arc(Vector2(move_target, surface_y(move_target) - 8), 9, 0, TAU, 24, Color("#f2d89e"), 1.4)
	draw_colored_polygon(PackedVector2Array([
		player + Vector2(-8, -12 + bob), player + Vector2(8, -12 + bob),
		player + Vector2(9, 12 + bob), player + Vector2(-9, 12 + bob)
	]), Color("#bd895f"))
	draw_circle(player + Vector2(0, -18 + bob), 7, Color("#f0d0a6"))
	draw_arc(player + Vector2(0, -19 + bob), 7, PI, TAU, 16, Color("#394a53"), 2.5)


func draw_hud() -> void:
	draw_rect(Rect2(0, 0, VIEW.x, 82), Color("#151e2a"))
	draw_rect(Rect2(0, 80, VIEW.x, 2), Color("#59665f"))
	draw_string(ThemeDB.fallback_font, Vector2(30, 36), "TERAVEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color("#eadbbd"))
	draw_string(ThemeDB.fallback_font, Vector2(32, 59), "МИР ПОД НОГАМИ", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8fb0a2"))
	draw_string(ThemeDB.fallback_font, Vector2(255, 31), "ДЕНЬ %02d" % day, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#e4d7b8"))
	draw_string(ThemeDB.fallback_font, Vector2(255, 55), "ГЛУБИНА %.0f м" % deepest, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#91b9b1"))
	draw_string(ThemeDB.fallback_font, Vector2(430, 31), "РУДА %02d" % ore, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#d3e2d6"))
	draw_string(ThemeDB.fallback_font, Vector2(535, 31), "НЕФТЬ %02d" % oil, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#c7b9e8"))
	draw_string(ThemeDB.fallback_font, Vector2(650, 31), "РЕЛИКТЫ %d/8" % relics, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#87e3d8"))
	draw_string(ThemeDB.fallback_font, Vector2(650, 56), "КРЕДИТЫ %d" % credits, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#efce8c"))
	draw_string(ThemeDB.fallback_font, Vector2(790, 31), "БУР УР.%d" % drill_level, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#b3c9b4"))
	draw_string(ThemeDB.fallback_font, Vector2(790, 55), "ТОЧЕК %d" % points.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#b3c9b4"))
	button_draw(Rect2(860, 12, 110, 56), "СОХРАНИТЬ", Color("#334b4b"))
	button_draw(Rect2(980, 12, 130, 56), "НОВАЯ ДОЛИНА", Color("#675343"))
	button_draw(Rect2(1120, 12, 120, 56), "ЭКРАН F11", Color("#3f5260"))
	draw_rect(Rect2(0, 638, VIEW.x, 82), Color("#151e2a"))
	draw_rect(Rect2(0, 638, VIEW.x, 2), Color("#59665f"))
	var contract_text := "КОНТРАКТ: сдать %d ед. %s · %d/%d · награда %d" % [
		contract_goal, "руды" if contract_type == "ore" else "нефти", contract_progress, contract_goal, contract_reward
	]
	draw_string(ThemeDB.fallback_font, Vector2(30, 662), contract_text, HORIZONTAL_ALIGNMENT_LEFT, 590, 13, Color("#e8d8b8"))
	draw_string(ThemeDB.fallback_font, Vector2(30, 693), notice, HORIZONTAL_ALIGNMENT_LEFT, 770, 12, Color("#b8c9bd"))
	draw_string(ThemeDB.fallback_font, Vector2(815, 662), "A/D ИДТИ · ПРОБЕЛ ПРЫЖОК · ЛКМ УДАЛЯЕТ ТОЧКУ", HORIZONTAL_ALIGNMENT_LEFT, 450, 10, Color("#91b9b1"))
	draw_string(ThemeDB.fallback_font, Vector2(815, 686), "E КОПАТЬ · F СКАН · T ТОРГОВЛЯ · U БУР · ESC ПАУЗА", HORIZONTAL_ALIGNMENT_LEFT, 450, 10, Color("#91b9b1"))


func button_draw(rect: Rect2, label: String, color: Color) -> void:
	draw_rect(rect, color)
	draw_rect(rect, color.lightened(0.18), false, 1.2)
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(12, 34), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 20, 12, Color("#f2e7d0"))


func draw_title_backdrop() -> void:
	if title_art != null:
		draw_texture_rect(title_art, Rect2(Vector2.ZERO, VIEW), false)
	else:
		draw_sky()
	draw_rect(Rect2(Vector2.ZERO, VIEW), alpha(Color("#07111d"), 0.2))


func draw_title() -> void:
	draw_title_backdrop()
	draw_rect(Rect2(62, 72, 535, 584), alpha(Color("#111a27"), 0.90))
	draw_rect(Rect2(62, 72, 535, 584), alpha(Color("#eacb91"), 0.72), false, 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(108, 174), "TERAVEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 52, Color("#f0dfc0"))
	draw_string(ThemeDB.fallback_font, Vector2(110, 210), "ТЫ КОПАЕШЬ НЕ В БЛОКИ. ТЫ КОПАЕШЬ В МИР.", HORIZONTAL_ALIGNMENT_LEFT, 440, 13, Color("#a9d0c4"))
	draw_line(Vector2(110, 232), Vector2(545, 232), alpha(Color("#d4ad72"), 0.75), 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(110, 268), "Исследуй недра треугольной земли.", HORIZONTAL_ALIGNMENT_LEFT, 440, 16, Color("#d1d8ce"))
	var labels := ["НОВАЯ ЭКСПЕДИЦИЯ", "ПРОДОЛЖИТЬ", "УПРАВЛЕНИЕ", "ВЫЙТИ"]
	for i in range(4):
		menu_button(Rect2(115, 315 + float(i) * 68.0, 415, 54), labels[i], i == menu_choice, i == 1 and not has_save)
	draw_string(ThemeDB.fallback_font, Vector2(110, 612), "СЛУЧАЙНЫЕ ТОЧКИ · НЕРЕГУЛЯРНЫЕ ТРЕУГОЛЬНИКИ", HORIZONTAL_ALIGNMENT_LEFT, 450, 10, Color("#8ba79e"))
	draw_string(ThemeDB.fallback_font, Vector2(820, 660), "F11 / ALT+ENTER — ПОЛНЫЙ ЭКРАН", HORIZONTAL_ALIGNMENT_LEFT, 380, 13, Color("#f0dfc0"))


func draw_pause() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), alpha(Color("#07101a"), 0.66))
	draw_rect(Rect2(405, 165, 470, 410), Color("#17232c"))
	draw_rect(Rect2(405, 165, 470, 410), alpha(Color("#eacb91"), 0.75), false, 2)
	draw_string(ThemeDB.fallback_font, Vector2(530, 232), "ЭКСПЕДИЦИЯ НА ПАУЗЕ", HORIZONTAL_ALIGNMENT_LEFT, 280, 23, Color("#f0dfc0"))
	var labels := ["ПРОДОЛЖИТЬ", "НОВАЯ ДОЛИНА", "УПРАВЛЕНИЕ", "В ГЛАВНОЕ МЕНЮ"]
	for i in range(4):
		menu_button(Rect2(450, 267 + float(i) * 62.0, 380, 50), labels[i], i == menu_choice)


func draw_ending() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), alpha(Color("#07101a"), 0.76))
	draw_rect(Rect2(320, 160, 640, 430), Color("#17232c"))
	draw_rect(Rect2(320, 160, 640, 430), alpha(Color("#eacb91"), 0.82), false, 2)
	draw_circle(Vector2(640, 282), 74, alpha(Color("#39dacc"), 0.12))
	draw_arc(Vector2(640, 282), 55 + sin(anim * 2.0) * 4, 0, TAU, 64, Color("#6de9d9"), 3)
	draw_colored_polygon(PackedVector2Array([
		Vector2(640, 210), Vector2(681, 274), Vector2(663, 339),
		Vector2(640, 357), Vector2(617, 339), Vector2(599, 274)
	]), Color("#72e5d6"))
	draw_string(ThemeDB.fallback_font, Vector2(448, 395), "СЕРДЦЕ ДОЛИНЫ ПРОБУЖДЕНО", HORIZONTAL_ALIGNMENT_LEFT, 400, 22, Color("#f0dfc0"))
	draw_string(ThemeDB.fallback_font, Vector2(430, 425), "Восемь реликтов найдены. Тайна глубин раскрыта.", HORIZONTAL_ALIGNMENT_LEFT, 430, 14, Color("#c4d5ca"))
	menu_button(Rect2(450, 450, 380, 50), "НОВАЯ ЭКСПЕДИЦИЯ", menu_choice == 0)
	menu_button(Rect2(450, 514, 380, 50), "В ГЛАВНОЕ МЕНЮ", menu_choice == 1)


func draw_help() -> void:
	if menu_back == "title":
		draw_title_backdrop()
	else:
		draw_rect(Rect2(Vector2.ZERO, VIEW), alpha(Color("#07101a"), 0.68))
	draw_rect(Rect2(300, 100, 680, 525), Color("#17232c"))
	draw_rect(Rect2(300, 100, 680, 525), alpha(Color("#eacb91"), 0.75), false, 2)
	draw_string(ThemeDB.fallback_font, Vector2(390, 164), "УПРАВЛЕНИЕ И ПРАВИЛА", HORIZONTAL_ALIGNMENT_LEFT, 520, 27, Color("#f0dfc0"))
	var controls := [
		["A / D или стрелки", "Ходить влево и вправо"],
		["Пробел", "Прыгать через уступы и ямы"],
		["Левая кнопка мыши", "Удалить ближайшую точку и её связи"],
		["E", "Удалить ближайшую к персонажу точку"],
		["F", "Исследовать открытую аномалию"],
		["T / U", "Торговля / улучшение бура"],
		["C", "Поговорить с жителем"],
		["Правая кнопка мыши", "Идти вдоль поверхности"],
		["F11 / Alt+Enter", "Полноэкранный режим / окно"],
		["F5 / F1 / ESC", "Сохранить / новая долина / пауза"]
	]
	for i in range(controls.size()):
		var y := 207.0 + float(i) * 32.0
		draw_string(ThemeDB.fallback_font, Vector2(365, y), controls[i][0], HORIZONTAL_ALIGNMENT_LEFT, 205, 13, Color("#e8c58a"))
		draw_string(ThemeDB.fallback_font, Vector2(590, y), controls[i][1], HORIZONTAL_ALIGNMENT_LEFT, 340, 13, Color("#d1d8ce"))
	menu_button(Rect2(455, 562, 370, 48), "НАЗАД", true)


func menu_button(rect: Rect2, label: String, selected: bool, disabled: bool = false) -> void:
	var fill := Color("#6a543c") if selected else Color("#263743")
	if disabled:
		fill = Color("#283039")
	draw_rect(rect, fill)
	draw_rect(rect, alpha(Color("#eacb91"), 0.72 if selected else 0.35), false, 1.4)
	if selected:
		draw_rect(Rect2(rect.position.x + 7, rect.position.y + 7, 3, rect.size.y - 14), Color("#f0d39a"))
	var text_color := Color("#8e9692") if disabled else Color("#f3e5cd")
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(20, rect.size.y * 0.66), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 38, 15, text_color)


func menu_key(key: int) -> void:
	if screen == "help":
		if key == KEY_ESCAPE or key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			screen = menu_back
			menu_choice = 0
		return
	if screen == "ending":
		if key == KEY_UP or key == KEY_DOWN:
			menu_choice = 1 - menu_choice
		elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			activate_menu()
		return
	if key == KEY_ESCAPE and screen == "pause":
		screen = "game"
		return
	if key == KEY_UP:
		menu_choice = wrapi(menu_choice - 1, 0, 4)
	elif key == KEY_DOWN:
		menu_choice = wrapi(menu_choice + 1, 0, 4)
	elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
		activate_menu()


func activate_menu() -> void:
	if screen == "title":
		match menu_choice:
			0:
				start_game()
			1:
				if has_save:
					screen = "ending" if completed else "game"
			2:
				menu_back = "title"
				screen = "help"
			3:
				get_tree().quit()
	elif screen == "pause":
		match menu_choice:
			0:
				screen = "game"
			1:
				start_game()
			2:
				menu_back = "pause"
				screen = "help"
			3:
				save_game()
				screen = "title"
				menu_choice = 0
	elif screen == "ending":
		if menu_choice == 0:
			start_game()
		else:
			screen = "title"
			menu_choice = 0
	queue_redraw()


func start_game() -> void:
	new_world()
	new_contract()
	screen = "game"
	menu_choice = 0
	play_tone(680.0, 0.22)
	save_game()
	queue_redraw()


func menu_click(pos: Vector2) -> void:
	if screen == "help":
		if Rect2(455, 562, 370, 48).has_point(pos):
			screen = menu_back
			menu_choice = 0
		return
	if screen == "ending":
		for i in range(2):
			if Rect2(450, 450 + float(i) * 64.0, 380, 50).has_point(pos):
				menu_choice = i
				activate_menu()
				return
	var base_y := 315.0 if screen == "title" else 267.0
	for i in range(4):
		var rect := Rect2(115, base_y + float(i) * 68.0, 415, 54) if screen == "title" else Rect2(450, base_y + float(i) * 62.0, 380, 50)
		if rect.has_point(pos):
			menu_choice = i
			activate_menu()
			return


func alpha(c: Color, amount: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(amount, 0.0, 1.0))


func play_tone(freq: float, duration: float = 0.2) -> void:
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050
	stream.buffer_length = 0.4
	audio.stream = stream
	audio.play()
	var playback = audio.get_stream_playback()
	if playback is AudioStreamGeneratorPlayback:
		for i in range(int(22050.0 * duration)):
			var t := float(i) / 22050.0
			var envelope := exp(-t * 13.0)
			var sample := (sin(TAU * freq * t) * 0.78 + sin(TAU * freq * 2.01 * t) * 0.18) * envelope * 0.16
			playback.push_frame(Vector2(sample, sample))


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "seed", seed_value)
	cfg.set_value("game", "credits", credits)
	cfg.set_value("game", "ore", ore)
	cfg.set_value("game", "oil", oil)
	cfg.set_value("game", "stone", stone)
	cfg.set_value("game", "relics", relics)
	cfg.set_value("game", "completed", completed)
	cfg.set_value("game", "drill_level", drill_level)
	cfg.set_value("game", "day", day)
	cfg.set_value("game", "day_clock", day_clock)
	cfg.set_value("game", "contract_type", contract_type)
	cfg.set_value("game", "contract_goal", contract_goal)
	cfg.set_value("game", "contract_progress", contract_progress)
	cfg.set_value("game", "contract_reward", contract_reward)
	cfg.set_value("game", "dug_faces", dug_faces)
	cfg.set_value("game", "deepest", deepest)
	cfg.set_value("player", "position", player)
	var removed := PackedInt32Array()
	for i in range(point_alive.size()):
		if point_alive[i] == 0:
			removed.append(i)
	cfg.set_value("world", "removed_points", removed)
	var found := PackedInt32Array()
	for i in range(anomalies.size()):
		if anomalies[i]["discovered"]:
			found.append(i)
	cfg.set_value("world", "found_anomalies", found)
	var err := cfg.save(SAVE_PATH)
	if err == OK:
		has_save = true
	else:
		notice = "Не удалось записать сохранение (код %d)." % err
	queue_redraw()


func load_game() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	var saved_seed := int(cfg.get_value("game", "seed", -1))
	if saved_seed < 0:
		return false
	new_world(saved_seed)
	var removed: PackedInt32Array = cfg.get_value("world", "removed_points", PackedInt32Array())
	for id in removed:
		if id >= 0 and id < point_alive.size() and point_alive[id] != 0:
			erase_point_geometry(id)
	# Recompute exposed signals from the saved topology so the player can still scan them.
	for i in range(anomalies.size()):
		var anomaly_face: int = anomalies[i]["face_id"]
		if anomaly_face >= 0 and anomaly_face < faces.size() and faces[anomaly_face]["removed"]:
			anomalies[i]["exposed"] = true
	var found: PackedInt32Array = cfg.get_value("world", "found_anomalies", PackedInt32Array())
	for id in found:
		if id >= 0 and id < anomalies.size():
			anomalies[id]["discovered"] = true
	credits = int(cfg.get_value("game", "credits", credits))
	ore = int(cfg.get_value("game", "ore", 0))
	oil = int(cfg.get_value("game", "oil", 0))
	stone = int(cfg.get_value("game", "stone", 0))
	relics = int(cfg.get_value("game", "relics", 0))
	completed = bool(cfg.get_value("game", "completed", relics >= 8))
	drill_level = clampi(int(cfg.get_value("game", "drill_level", 1)), 1, 3)
	day = maxi(1, int(cfg.get_value("game", "day", 1)))
	day_clock = float(cfg.get_value("game", "day_clock", 0.0))
	contract_type = String(cfg.get_value("game", "contract_type", "ore"))
	contract_goal = int(cfg.get_value("game", "contract_goal", 6))
	contract_progress = int(cfg.get_value("game", "contract_progress", 0))
	contract_reward = int(cfg.get_value("game", "contract_reward", 55))
	dug_faces = int(cfg.get_value("game", "dug_faces", removed.size() * 4))
	deepest = float(cfg.get_value("game", "deepest", 0.0))
	player = cfg.get_value("player", "position", player)
	camera.x = clampf(player.x - VIEW.x * 0.5, 0.0, WORLD_W - VIEW.x)
	camera.y = clampf(player.y - 400.0, 0.0, WORLD_BOTTOM - VIEW.y + 100.0)
	notice = "Экспедиция загружена · удалено вершин: %d." % removed.size()
	return true
