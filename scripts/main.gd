extends Node2D
## TERAVEN — side-view excavation through a Delaunay mesh of random earth points.

const VIEW := Vector2(1280.0, 720.0)
const VERSION_LABEL := "BETA 1.1.3"
const WORLD_W := 8192.0
const WORLD_BOTTOM := 3600.0
const SURFACE_STEP := 8.0
const RANDOM_POINTS := 32000
const MIN_SPACING := 16.5
const POISSON_CELL := 24.0
const BUCKET_SIZE := 128.0
const BUCKET_COLS := 64
const BUCKET_ROWS := 29
const PLAYER_W := 9.0
const PLAYER_H := 17.0
const SPEED := 190.0
const GRAVITY := 1120.0
const JUMP := 390.0
const SAVE_PATH := "user://teraven_beta_112_save.cfg"
const NO_TARGET := -10000.0
const SOIL := Color("#9c704d")
const SOIL_DARK := Color("#6f503a")
const TURF_BAND_HEIGHT := 8.0
const TURF_SOIL_DEPTH := 18.0
const MINERAL_TYPES := ["copper", "iron", "silver", "gold", "cobalt", "quartz"]
const MINERAL_LABELS := {
	"copper": "Медь", "iron": "Железо", "silver": "Серебро",
	"gold": "Золото", "cobalt": "Кобальт", "quartz": "Кварц"
}
const MINERAL_COLORS := {
	"copper": Color("#a66f4c"), "iron": Color("#87929a"),
	"silver": Color("#b4bdbb"), "gold": Color("#c2a15c"),
	"cobalt": Color("#637d9d"), "quartz": Color("#9e8cae")
}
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
var face_draw_stamp := PackedInt32Array()
var draw_stamp := 0
var surface := PackedVector2Array()
var surface_heights: Array = []
var trees: Array = []
var grass_blades: Array = []
var grass_blades_by_point: Array = []
var minerals := {"copper": 0, "iron": 0, "silver": 0, "gold": 0, "cobalt": 0, "quartz": 0}
var mineral_gains := {"copper": 0, "iron": 0, "silver": 0, "gold": 0, "cobalt": 0, "quartz": 0}
var menu_redraw_clock := 0.0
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
var seed_input := ""
var seed_editing := false
var facing := 1.0
var aim_direction := Vector2.RIGHT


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
		menu_redraw_clock += delta
		if menu_redraw_clock >= 0.05:
			menu_redraw_clock = fmod(menu_redraw_clock, 0.05)
			queue_redraw()
		return
	day_clock += delta
	if day_clock >= 100.0:
		day_clock -= 100.0
		day += 1
		notice = "День %d. Цены на рынке обновились." % day
		save_game()
	var mouse_world := get_viewport().get_mouse_position() + camera
	var aim_delta := mouse_world - (player + Vector2(0.0, -9.0))
	if aim_delta.length_squared() > 4.0:
		aim_direction = aim_delta.normalized()
		if absf(aim_direction.x) > 0.12:
			facing = signf(aim_direction.x)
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
	grass_blades.clear()
	towns.clear()
	anomalies.clear()
	credits = 45
	ore = 0
	oil = 0
	stone = 0
	minerals = {"copper": 0, "iron": 0, "silver": 0, "gold": 0, "cobalt": 0, "quartz": 0}
	mineral_gains = {"copper": 0, "iron": 0, "silver": 0, "gold": 0, "cobalt": 0, "quartz": 0}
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
	camera = Vector2(clampf(player.x - VIEW.x * 0.5, 0.0, WORLD_W - VIEW.x), 0.0)
	seed_input = str(seed_value)
	notice = "Долина создана · seed %d · удаляй вершины, чтобы обрушать грани." % seed_value
	queue_redraw()


func make_surface() -> void:
	var noise_knots: Array = []
	for i in range(34):
		noise_knots.append(rng.randf_range(-1.0, 1.0))
	grass_blades_by_point.clear()
	var x := 0.0
	while x <= WORLD_W + 0.01:
		var knot_pos := x / (WORLD_W / 33.0)
		var knot_index := clampi(int(floor(knot_pos)), 0, 32)
		var blend := knot_pos - float(knot_index)
		var eased := blend * blend * (3.0 - 2.0 * blend)
		var noise := lerpf(float(noise_knots[knot_index]), float(noise_knots[knot_index + 1]), eased)
		var broad_hills := sin(x * 0.0041 + 0.5) * 28.0 + sin(x * 0.0085 + 2.0) * 11.0
		var fine := sin(x * 0.018 + 0.7) * 2.8 + sin(x * 0.035 + 1.2) * 0.9
		var y := 210.0 + broad_hills + fine + noise * 7.0
		var point := Vector2(x, y)
		surface.append(point)
		surface_heights.append(y)
		var point_id := surface.size() - 1
		var local_blades: Array = []
		if rng.randf() < 0.60:
			for blade_index in range(rng.randi_range(1, 2)):
				var blade := {
					"point_id": point_id,
					"pos": point + Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-0.2, 0.3)),
					"height": rng.randf_range(2.4, 4.0),
					"lean": rng.randf_range(-1.2, 1.2),
					"tone": rng.randf_range(0.0, 1.0)
				}
				local_blades.append(blade)
				grass_blades.append(blade)
		grass_blades_by_point.append(local_blades)
		x += SURFACE_STEP

func surface_angle(world_x: float) -> float:
	var delta := 18.0
	var left_y := surface_y(maxf(0.0, world_x - delta))
	var right_y := surface_y(minf(WORLD_W, world_x + delta))
	return atan((right_y - left_y) / maxf(1.0, 2.0 * delta))


func surface_y(world_x: float) -> float:
	if surface.size() < 2:
		return 210.0
	var x := clampf(world_x, 0.0, WORLD_W)
	var i := clampi(int(floor(x / SURFACE_STEP)), 0, surface.size() - 2)
	var fraction := (x - surface[i].x) / maxf(0.001, surface[i + 1].x - surface[i].x)
	return lerpf(surface[i].y, surface[i + 1].y, fraction)


func make_mesh() -> void:
	# A dense random point cloud is triangulated as one connected underground body.
	for p in surface:
		points.append(p)

	var y := surface_y(0.0) + 52.0
	while y < WORLD_BOTTOM - 20.0:
		points.append(Vector2(rng.randf_range(-1.5, 1.5), y))
		y += 58.0
	y = surface_y(WORLD_W) + 52.0
	while y < WORLD_BOTTOM - 20.0:
		points.append(Vector2(WORLD_W + rng.randf_range(-1.5, 1.5), y))
		y += 58.0

	var bottom_x := 34.0
	while bottom_x < WORLD_W - 20.0:
		points.append(Vector2(bottom_x + rng.randf_range(-4.0, 4.0), WORLD_BOTTOM + rng.randf_range(-2.0, 2.0)))
		bottom_x += 36.0

	# The Poisson distribution prevents clumps but has no rows, columns or repeating cells.
	var spatial: Dictionary = {}
	var accepted := 0
	var attempts := 0
	while accepted < RANDOM_POINTS and attempts < RANDOM_POINTS * 12:
		attempts += 1
		var x := rng.randf_range(10.0, WORLD_W - 10.0)
		var y_pos := rng.randf_range(surface_y(x) + 17.0, WORLD_BOTTOM - 16.0)
		var candidate := Vector2(x, y_pos)
		var cell := Vector2i(int(floor(x / POISSON_CELL)), int(floor(y_pos / POISSON_CELL)))
		var spacing := rng.randf_range(MIN_SPACING, MIN_SPACING + 2.0)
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
		if absf(cross(b - a, c - a)) < 4.0:
			continue
		add_face(a_id, b_id, c_id)
	face_draw_stamp.resize(faces.size())
	face_draw_stamp.fill(0)
	build_buckets()

func face_color(center: Vector2) -> Color:
	var depth := maxf(0.0, center.y - surface_y(center.x))
	var color := SOIL.lerp(SOIL_DARK, clampf(depth / 3900.0, 0.0, 0.22))
	var warmth := rng.randf_range(-0.026, 0.026)
	var mineral := rng.randf_range(-0.012, 0.012)
	return Color(
		clampf(color.r + warmth + mineral, 0.0, 1.0),
		clampf(color.g + warmth * 0.56, 0.0, 1.0),
		clampf(color.b + warmth * 0.12 - mineral * 0.4, 0.0, 1.0),
		1.0
	)

func random_triangle_point(a: Vector2, b: Vector2, c: Vector2) -> Vector2:
	var root_u := sqrt(rng.randf())
	var v := rng.randf()
	return a * (1.0 - root_u) + b * (root_u * (1.0 - v)) + c * (root_u * v)


func add_face(a_id: int, b_id: int, c_id: int) -> void:
	var a: Vector2 = points[a_id]
	var b: Vector2 = points[b_id]
	var c: Vector2 = points[c_id]
	var tri_points := PackedVector2Array([a, b, c])
	var center := (a + b + c) / 3.0
	var depth := maxf(0.0, center.y - surface_y(center.x))
	var hardness := 1
	if depth > 620.0:
		hardness = 2
	if depth > 1750.0:
		hardness = 3

	var face_id := faces.size()
	var specks := PackedVector2Array()
	var grain_lines: Array = []
	if face_id % 5 == 0:
		specks.append(random_triangle_point(a, b, c))
	if face_id % 13 == 0:
		var grain_start := random_triangle_point(a, b, c)
		var grain_end := grain_start + Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-1.4, 1.4))
		grain_lines.append({"a": grain_start, "b": grain_end, "light": rng.randf() < 0.5})

	var ids := PackedInt32Array([a_id, b_id, c_id])
	faces.append({
		"id": face_id,
		"vertices": ids,
		"points": tri_points,
		"center": center,
		"color": face_color(center),
		"depth": depth,
		"hardness": hardness,
		"removed": false,
		"resource": "",
		"resource_variant": "",
		"revealed": false,
		"amount": 0,
		"specks": specks,
		"grain_lines": grain_lines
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
	for town_x in [WORLD_W * 0.18, WORLD_W * 0.50, WORLD_W * 0.82]:
		var x := float(town_x) + rng.randf_range(-180.0, 180.0)
		var people: Array = []
		for i in range(rng.randi_range(3, 6)):
			people.append({
				"name": NAMES[rng.randi_range(0, NAMES.size() - 1)],
				"offset": Vector2(rng.randf_range(-60.0, 60.0), 0.0),
				"phase": rng.randf_range(0.0, TAU),
				"coat": rng.randf_range(0.0, 1.0)
			})
		towns.append({
			"pos": Vector2(x, surface_y(x)),
			"name": TOWNS[rng.randi_range(0, TOWNS.size() - 1)],
			"houses": rng.randi_range(3, 5),
			"people": people
		})

func make_deposits() -> void:
	var placed := 0
	var attempts := 0
	while placed < 1550 and attempts < 60000:
		attempts += 1
		var face_id := rng.randi_range(0, faces.size() - 1)
		var face: Dictionary = faces[face_id]
		var depth: float = face["depth"]
		if face["resource"] != "" or depth < 150.0 or depth > 2750.0:
			continue
		if rng.randf() < 0.78:
			face["resource"] = "ore"
			var roll := rng.randi_range(0, 999)
			var variant := "copper"
			if roll >= 410 and roll < 720:
				variant = "iron"
			elif roll >= 720 and roll < 855:
				variant = "quartz"
			elif roll >= 855 and roll < 940:
				variant = "cobalt"
			elif roll >= 940 and roll < 985:
				variant = "silver"
			elif roll >= 985:
				variant = "gold"
			face["resource_variant"] = variant
			face["amount"] = rng.randi_range(1, 2) if variant in ["silver", "gold"] else rng.randi_range(1, 3)
		else:
			face["resource"] = "oil"
			face["amount"] = rng.randi_range(1, 2)
		face["revealed"] = false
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
	for i in range(155):
		var x := rng.randf_range(30.0, WORLD_W - 30.0)
		var near_town := false
		for town in towns:
			if absf(x - town["pos"].x) < 190.0:
				near_town = true
				break
		if not near_town:
			trees.append({
				"pos": Vector2(x, surface_y(x)),
				"scale": rng.randf_range(0.72, 1.42),
				"shade": rng.randf_range(0.0, 1.0),
				"lean": rng.randf_range(-0.12, 0.12),
				"seed": rng.randi()
			})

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


func point_in_aim_direction(max_distance: float) -> int:
	var origin := player + Vector2(0.0, -9.0)
	var best_id := -1
	var best_score := INF
	for id in range(points.size()):
		if point_alive[id] == 0:
			continue
		var delta: Vector2 = points[id] - origin
		var distance := delta.length()
		if distance < 3.0 or distance > max_distance:
			continue
		var alignment := aim_direction.dot(delta / distance)
		if alignment < 0.62:
			continue
		var score := distance + (1.0 - alignment) * 90.0
		if score < best_score:
			best_score = score
			best_id = id
	return best_id


func mine_nearest() -> void:
	var point_id := point_in_aim_direction(132.0 + float(drill_level - 1) * 16.0)
	if point_id < 0:
		notice = "Наведи взгляд на грунт поблизости, чтобы выбрать вершину."
		return
	selected_point = point_id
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
	mineral_gains = {"copper": 0, "iron": 0, "silver": 0, "gold": 0, "cobalt": 0, "quartz": 0}
	for face_id in affected:
		var face: Dictionary = faces[face_id]
		match face["resource"]:
			"ore":
				var variant := String(face.get("resource_variant", "iron"))
				var amount := int(face["amount"])
				ore_gain += amount
				mineral_gains[variant] = int(mineral_gains.get(variant, 0)) + amount
				minerals[variant] = int(minerals.get(variant, 0)) + amount
			"oil":
				oil_gain += int(face["amount"])
			"anomaly":
				exposed += 1
				for i in range(anomalies.size()):
					if int(anomalies[i]["face_id"]) == face_id:
						anomalies[i]["exposed"] = true
			_:
				stone_gain += 1

	# The newly cut boundary can reveal deposits in adjacent, still-solid faces.
	for neighbor in point_links[point_id].duplicate():
		for face_id in point_faces[neighbor]:
			var adjacent_face: Dictionary = faces[face_id]
			if adjacent_face["removed"] or adjacent_face["resource"] == "":
				continue
			if adjacent_face["center"].distance_to(points[point_id]) <= 64.0:
				adjacent_face["revealed"] = true
				faces[face_id] = adjacent_face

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

	var mineral_parts := PackedStringArray()
	for variant in MINERAL_TYPES:
		var found_amount: int = int(mineral_gains.get(variant, 0))
		if found_amount > 0:
			mineral_parts.append("%s +%d" % [MINERAL_LABELS[variant], found_amount])
	if ore_gain > 0 or oil_gain > 0:
		var loot_text := ", ".join(mineral_parts)
		if oil_gain > 0:
			loot_text += (" · " if not loot_text.is_empty() else "") + "нефть +%d" % oil_gain
		notice = "Добыча: %s · удалено граней: %d." % [loot_text, removed]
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
	notice = "Продано: +%d кредитов · металлы %d · нефть %d." % [total, ore_price, oil_price]
	ore = 0
	oil = 0
	minerals = {"copper": 0, "iron": 0, "silver": 0, "gold": 0, "cobalt": 0, "quartz": 0}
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

	var direction_delta := world_pos - (player + Vector2(0.0, -9.0))
	if direction_delta.length_squared() > 4.0:
		aim_direction = direction_delta.normalized()
		if absf(aim_direction.x) > 0.12:
			facing = signf(aim_direction.x)
	var id := point_in_aim_direction(150.0 + float(drill_level - 1) * 16.0)
	if id >= 0:
		selected_point = id
		mine_point(id)
	else:
		notice = "Наведи курсор на участок грунта в пределах досягаемости."


func seed_caret_x() -> float:
	return 238.0 + ThemeDB.fallback_font.get_string_size(seed_input, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 2.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and screen == "title":
		var pointer: InputEventMouseMotion = event as InputEventMouseMotion
		if Rect2(225.0, 276.0, 305.0, 32.0).has_point(pointer.position):
			Input.set_default_cursor_shape(Input.CURSOR_IBEAM)
		else:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	if event is InputEventKey and event.pressed and not event.echo:
		var key: InputEventKey = event as InputEventKey
		if key.keycode == KEY_F11 or (key.keycode == KEY_ENTER and key.alt_pressed):
			toggle_fullscreen()
			return
		if screen == "title" and seed_editing:
			if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
				var chosen_seed := int(seed_input) if not seed_input.is_empty() else seed_value
				new_world(chosen_seed)
				new_contract()
				seed_editing = false
			elif key.keycode == KEY_ESCAPE:
				seed_editing = false
			elif key.keycode == KEY_BACKSPACE or key.keycode == KEY_DELETE:
				seed_input = seed_input.left(maxi(0, seed_input.length() - 1))
			elif key.ctrl_pressed and key.keycode == KEY_A:
				seed_input = ""
			elif key.unicode >= 48 and key.unicode <= 57 and seed_input.length() < 10:
				seed_input += char(key.unicode)
			queue_redraw()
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
			if Rect2(1150.0, 12.0, 120.0, 56.0).has_point(pos):
				toggle_fullscreen()
			elif Rect2(1010.0, 12.0, 130.0, 56.0).has_point(pos):
				new_world()
				new_contract()
				save_game()
			elif Rect2(890.0, 12.0, 110.0, 56.0).has_point(pos):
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
	draw_towns()
	# The soil lip is in the foreground, so it naturally buries the lower part of houses on slopes.
	draw_surface()
	draw_anomalies()
	draw_player()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_hud()

func draw_sky() -> void:
	var sky_top := Color("#34485b")
	var sky_mid := Color("#bd8978")
	var sky_low := Color("#efbd87")
	for band in range(60):
		var y := float(band) * 12.0
		var t := y / 720.0
		var color := sky_top.lerp(sky_mid, clampf(t / 0.55, 0.0, 1.0))
		if t > 0.55:
			color = sky_mid.lerp(sky_low, (t - 0.55) / 0.45)
		draw_rect(Rect2(0.0, y, VIEW.x, 13.0), color)

	# Soft, hand-drawn cloud banks made entirely from layered translucent ellipses.
	for cloud in [
		[170.0, 155.0, 1.0], [510.0, 105.0, 0.72],
		[880.0, 168.0, 0.84], [1160.0, 118.0, 0.66]
	]:
		var center := Vector2(float(cloud[0]), float(cloud[1]))
		var scale := float(cloud[2])
		var cloud_color := alpha(Color("#fff0d9"), 0.075)
		draw_circle(center, 43.0 * scale, cloud_color)
		draw_circle(center + Vector2(30.0, -9.0) * scale, 33.0 * scale, cloud_color)
		draw_circle(center + Vector2(-30.0, 2.0) * scale, 29.0 * scale, cloud_color)
		draw_circle(center + Vector2(0.0, 9.0) * scale, 36.0 * scale, alpha(Color("#fff4e2"), 0.055))

	draw_circle(Vector2(1020.0, 180.0), 72.0, Color("#ffdba0"))
	draw_circle(Vector2(1020.0, 180.0), 112.0, alpha(Color("#ffc98d"), 0.08))

func draw_ridges() -> void:
	var ridge_far := PackedVector2Array([
		Vector2(0.0, 370.0), Vector2(WORLD_W * 0.08, 250.0),
		Vector2(WORLD_W * 0.17, 342.0), Vector2(WORLD_W * 0.29, 206.0),
		Vector2(WORLD_W * 0.40, 330.0), Vector2(WORLD_W * 0.53, 220.0),
		Vector2(WORLD_W * 0.65, 346.0), Vector2(WORLD_W * 0.78, 195.0),
		Vector2(WORLD_W * 0.89, 332.0), Vector2(WORLD_W, 230.0),
		Vector2(WORLD_W, WORLD_BOTTOM), Vector2(0.0, WORLD_BOTTOM)
	])
	draw_colored_polygon(ridge_far, Color("#51606a"))
	draw_polyline(PackedVector2Array([
		Vector2(0.0, 370.0), Vector2(WORLD_W * 0.08, 250.0),
		Vector2(WORLD_W * 0.17, 342.0), Vector2(WORLD_W * 0.29, 206.0),
		Vector2(WORLD_W * 0.40, 330.0), Vector2(WORLD_W * 0.53, 220.0),
		Vector2(WORLD_W * 0.65, 346.0), Vector2(WORLD_W * 0.78, 195.0),
		Vector2(WORLD_W * 0.89, 332.0), Vector2(WORLD_W, 230.0)
	]), alpha(Color("#d6aa91"), 0.17), 3.0)

	draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, 430.0), Vector2(WORLD_W * 0.13, 325.0),
		Vector2(WORLD_W * 0.24, 408.0), Vector2(WORLD_W * 0.37, 296.0),
		Vector2(WORLD_W * 0.50, 414.0), Vector2(WORLD_W * 0.63, 310.0),
		Vector2(WORLD_W * 0.76, 424.0), Vector2(WORLD_W * 0.88, 300.0),
		Vector2(WORLD_W, 425.0), Vector2(WORLD_W, WORLD_BOTTOM),
		Vector2(0.0, WORLD_BOTTOM)
	]), Color("#455957"))

func draw_terrain() -> void:
	var bx0 := clampi(int(floor(camera.x / BUCKET_SIZE)) - 1, 0, BUCKET_COLS - 1)
	var bx1 := clampi(int(floor((camera.x + VIEW.x) / BUCKET_SIZE)) + 1, 0, BUCKET_COLS - 1)
	var by0 := clampi(int(floor(camera.y / BUCKET_SIZE)) - 1, 0, BUCKET_ROWS - 1)
	var by1 := clampi(int(floor((camera.y + VIEW.y) / BUCKET_SIZE)) + 1, 0, BUCKET_ROWS - 1)
	draw_stamp += 1
	if draw_stamp >= 2000000000:
		draw_stamp = 1
		face_draw_stamp.fill(0)

	for by in range(by0, by1 + 1):
		for bx in range(bx0, bx1 + 1):
			for face_id in buckets[by * BUCKET_COLS + bx]:
				if face_draw_stamp[face_id] == draw_stamp:
					continue
				face_draw_stamp[face_id] = draw_stamp
				var face: Dictionary = faces[face_id]
				if face["removed"]:
					continue
				var poly: PackedVector2Array = face["points"]
				draw_colored_polygon(poly, face["color"])

				if (int(face_id) % 5) == 0:
					var specks: PackedVector2Array = face["specks"]
					for speck_pos in specks:
						draw_circle(speck_pos, 0.48, alpha(Color("#ead0a5"), 0.28))
				if (int(face_id) % 13) == 0:
					for grain in face["grain_lines"]:
						var grain_color := Color("#d8ad7b") if grain["light"] else Color("#5d402c")
						draw_line(grain["a"], grain["b"], alpha(grain_color, 0.18), 0.38)

				# Deposits stay invisible until excavation opens a nearby face.
				if face["revealed"]:
					var center: Vector2 = face["center"]
					if face["resource"] == "ore":
						var variant := String(face["resource_variant"])
						var mineral_color: Color = MINERAL_COLORS.get(variant, Color("#888477"))
						draw_line(center + Vector2(-3.0, 1.0), center + Vector2(3.0, -1.0), alpha(mineral_color, 0.32), 1.0)
						draw_circle(center, 0.8, alpha(mineral_color.lightened(0.2), 0.36))
					elif face["resource"] == "oil":
						draw_line(center + Vector2(-2.5, 0.5), center + Vector2(2.5, -0.5), alpha(Color("#282735"), 0.38), 1.0)

	if selected_point >= 0 and selected_point < points.size() and point_alive[selected_point] != 0:
		draw_arc(points[selected_point], 7.0 + sin(anim * 7.0) * 0.8, 0.0, TAU, 24, Color("#fff1c8"), 1.1)

func draw_turf_run(top_points: PackedVector2Array, bottom_points: PackedVector2Array) -> void:
	if top_points.size() < 2 or bottom_points.size() != top_points.size():
		return
	var turf_polygon := PackedVector2Array()
	for p in top_points:
		turf_polygon.append(p)
	for i in range(bottom_points.size() - 1, -1, -1):
		turf_polygon.append(bottom_points[i])
	draw_colored_polygon(turf_polygon, Color("#304b35"))
	var shadow_edge := PackedVector2Array()
	for p in top_points:
		shadow_edge.append(p + Vector2(0.0, 2.2))
	draw_polyline(shadow_edge, Color("#213b2d"), 2.6)
	draw_polyline(top_points, Color("#6f8950"), 1.7)
	var moss_line := PackedVector2Array()
	for i in range(top_points.size()):
		if i % 2 == 0:
			moss_line.append(top_points[i] + Vector2(0.0, 3.2))
	if moss_line.size() > 1:
		draw_polyline(moss_line, alpha(Color("#91a65d"), 0.45), 1.0)


func draw_surface() -> void:
	var first := clampi(int(floor((camera.x - 24.0) / SURFACE_STEP)), 0, surface.size() - 2)
	var last := clampi(int(ceil((camera.x + VIEW.x + 24.0) / SURFACE_STEP)), first + 1, surface.size() - 1)
	var turf_top := PackedVector2Array()
	var turf_bottom := PackedVector2Array()

	for i in range(first, last + 1):
		var connected: bool = i < last and point_alive[i] != 0 and point_alive[i + 1] != 0 and point_links[i].has(i + 1)
		if connected:
			var a: Vector2 = surface[i]
			var b: Vector2 = surface[i + 1]
						if turf_top.is_empty():
				turf_top.append(a + Vector2(0.0, -1.3))
				turf_bottom.append(a + Vector2(0.0, TURF_BAND_HEIGHT))
			turf_top.append(b + Vector2(0.0, -1.3))
			turf_bottom.append(b + Vector2(0.0, TURF_BAND_HEIGHT))
		else:
			draw_turf_run(turf_top, turf_bottom)
			turf_top = PackedVector2Array()
			turf_bottom = PackedVector2Array()

	draw_turf_run(turf_top, turf_bottom)

	# Fibers are rendered above the filled mat, so they read as texture rather than detached triangles.
	for i in range(first, last + 1):
		if i >= grass_blades_by_point.size() or point_alive[i] == 0:
			continue
		for blade in grass_blades_by_point[i]:
			var p: Vector2 = blade["pos"]
			var h: float = blade["height"]
			var lean: float = blade["lean"]
			var tone: float = blade["tone"]
			var blade_color := Color("#48633d").lerp(Color("#91a45b"), tone * 0.45)
			draw_line(p, p + Vector2(lean, -h), alpha(blade_color, 0.48), 0.7)

	for tree in trees:
		var p: Vector2 = tree["pos"]
		if p.x < camera.x - 100.0 or p.x > camera.x + VIEW.x + 100.0:
			continue
		var scale: float = tree["scale"]
		var shade: float = tree["shade"]
		var lean: float = tree["lean"]
		var bark := Color("#554235").lerp(Color("#846249"), shade * 0.35)
		var leaf_dark := Color("#1e3c33").lerp(Color("#2e5542"), shade * 0.35)
		var leaf_mid := Color("#315942").lerp(Color("#55794c"), shade * 0.55)
		var leaf_light := Color("#5d7548").lerp(Color("#94a45d"), shade * 0.35)
		var top := p + Vector2(lean * 22.0 * scale, -65.0 * scale)
		draw_line(p, top, bark, 4.0 * scale)
		draw_line(p + Vector2(0.0, -18.0 * scale), p + Vector2(-13.0 * scale, -40.0 * scale), bark, 2.2 * scale)
		draw_line(p + Vector2(lean * 9.0 * scale, -35.0 * scale), p + Vector2(13.0 * scale, -51.0 * scale), bark, 2.0 * scale)
		draw_line(p + Vector2(-1.0 * scale, -23.0 * scale), p + Vector2(1.0 * scale, -49.0 * scale), alpha(Color("#d1a174"), 0.52), 0.8 * scale)
		draw_circle(top + Vector2(0.0, -4.0 * scale), 17.0 * scale, leaf_dark)
		draw_circle(top + Vector2(-15.0 * scale, 7.0 * scale), 16.0 * scale, leaf_mid)
		draw_circle(top + Vector2(15.0 * scale, 7.0 * scale), 17.0 * scale, leaf_mid)
		draw_circle(top + Vector2(0.0, 16.0 * scale), 18.0 * scale, leaf_dark)
		draw_circle(top + Vector2(-7.0 * scale, -3.0 * scale), 9.0 * scale, leaf_light)
		draw_circle(top + Vector2(11.0 * scale, 2.0 * scale), 7.0 * scale, alpha(leaf_light, 0.82))
		draw_circle(top + Vector2(-20.0 * scale, 12.0 * scale), 2.0 * scale, alpha(Color("#b1b879"), 0.62))
		draw_circle(top + Vector2(16.0 * scale, -8.0 * scale), 2.2 * scale, alpha(Color("#b1b879"), 0.54))

func draw_towns() -> void:
	for town in towns:
		var base: Vector2 = town["pos"]
		var house_count: int = int(town["houses"])
		for h in range(house_count):
			var offset_x := (float(h) - float(house_count - 1) * 0.5) * 51.0
			var house_x := clampf(base.x + offset_x, 20.0, WORLD_W - 20.0)
			var ground_y := surface_y(house_x)
			var house_pos := Vector2(house_x, ground_y)
			var angle := surface_angle(house_x)
			var wall := Color("#b58c63").lerp(Color("#d4b58a"), float((h * 7 + int(seed_value)) % 10) / 18.0)
			var roof := Color("#563e36").lerp(Color("#785044"), float((h * 3 + int(seed_value)) % 8) / 15.0)

			# Transform each house to the local slope tangent, so foundations follow the hillside.
			draw_set_transform(house_pos - camera, angle, Vector2.ONE)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-27.0, -1.0), Vector2(27.0, -1.0),
				Vector2(22.0, 4.0), Vector2(-22.0, 4.0)
			]), alpha(Color("#1b2722"), 0.25))
			draw_polygon(PackedVector2Array([
				Vector2(-21.0, -34.0), Vector2(21.0, -34.0),
				Vector2(19.0, 0.0), Vector2(-19.0, 0.0)
			]), PackedColorArray([
				wall.lightened(0.10), wall, wall.darkened(0.22), wall.darkened(0.08)
			]))
			# Timber frame and horizontal weatherboard lines.
			draw_line(Vector2(-19.0, -31.0), Vector2(-19.0, -2.0), Color("#604637"), 2.0)
			draw_line(Vector2(19.0, -31.0), Vector2(19.0, -2.0), Color("#604637"), 2.0)
			for board_y in [-25.0, -18.0, -11.0, -4.0]:
				draw_line(Vector2(-17.0, board_y), Vector2(17.0, board_y), alpha(Color("#6d4d39"), 0.42), 0.8)
			# Roof plane, ridge highlight and individual shingle seams.
			draw_polygon(PackedVector2Array([
				Vector2(-26.0, -32.0), Vector2(0.0, -53.0),
				Vector2(26.0, -32.0), Vector2(20.0, -28.0),
				Vector2(0.0, -45.0), Vector2(-20.0, -28.0)
			]), PackedColorArray([
				roof.lightened(0.18), roof.lightened(0.04), roof.darkened(0.24),
				roof.darkened(0.12), roof, roof.darkened(0.08)
			]))
			draw_line(Vector2(-24.0, -32.0), Vector2(0.0, -53.0), alpha(Color("#c49a77"), 0.60), 1.3)
			draw_line(Vector2(0.0, -53.0), Vector2(24.0, -32.0), alpha(Color("#261f20"), 0.62), 1.3)
			for shingle in range(4):
				var sy := -43.0 + float(shingle) * 3.6
				draw_line(Vector2(-16.0 + float(shingle) * 4.0, sy), Vector2(16.0 - float(shingle) * 4.0, sy + 1.0), alpha(Color("#d2ab81"), 0.25), 0.7)
			# Warm windows with a cool glass edge, shutters and a recessed door.
			draw_rect(Rect2(-14.0, -26.0, 7.0, 9.0), Color("#5f5547"))
			draw_rect(Rect2(-13.0, -25.0, 5.0, 7.0), Color("#dfbd83"))
			draw_line(Vector2(-10.5, -25.0), Vector2(-10.5, -18.0), Color("#75563f"), 0.7)
			draw_line(Vector2(-13.0, -21.5), Vector2(-8.0, -21.5), Color("#75563f"), 0.7)
			draw_rect(Rect2(7.0, -26.0, 7.0, 9.0), Color("#5f5547"))
			draw_rect(Rect2(8.0, -25.0, 5.0, 7.0), Color("#9ab6b0"))
			draw_rect(Rect2(-3.5, -19.0, 8.0, 19.0), Color("#5d4435"))
			draw_rect(Rect2(-2.0, -17.5, 5.0, 16.0), Color("#876247"))
			draw_circle(Vector2(1.7, -9.0), 0.8, Color("#d9b778"))
			# Chimney and a small stone base.
			draw_rect(Rect2(12.0, -54.0, 6.0, 13.0), Color("#755247"))
			draw_rect(Rect2(11.0, -55.0, 8.0, 2.5), Color("#9a6b55"))
			draw_line(Vector2(-22.0, -1.0), Vector2(22.0, -1.0), Color("#5e493a"), 2.1)
			draw_set_transform(-camera, 0.0, Vector2.ONE)

		# Residents stand along the same contour rather than on a flat town-wide baseline.
		for person in town["people"]:
			var x := clampf(base.x + float(person["offset"].x), 12.0, WORLD_W - 12.0)
			var p := Vector2(x, surface_y(x))
			var bob := sin(anim * 2.2 + float(person["phase"])) * 1.0
			var tone := float(person["coat"])
			var coat := Color("#526a68").lerp(Color("#987353"), tone)
			var slope := surface_angle(x)
			var foot := p + Vector2(0.0, -1.0)
			draw_set_transform(foot - camera, slope, Vector2.ONE)
			draw_circle(Vector2(0.0, -2.0 + bob), 5.5, alpha(Color("#1d2626"), 0.35))
			draw_colored_polygon(PackedVector2Array([
				Vector2(-4.2, -15.0 + bob), Vector2(4.2, -15.0 + bob),
				Vector2(5.0, -3.0 + bob), Vector2(-5.0, -3.0 + bob)
			]), coat)
			draw_circle(Vector2(0.0, -20.0 + bob), 4.0, Color("#e0c29f"))
			draw_arc(Vector2(0.0, -21.0 + bob), 4.0, PI, TAU, 12, Color("#59483b"), 1.4)
			draw_line(Vector2(-2.0, -7.0 + bob), Vector2(-4.0, -1.0), Color("#433c34"), 1.4)
			draw_line(Vector2(2.0, -7.0 + bob), Vector2(4.0, -1.0), Color("#433c34"), 1.4)
			draw_set_transform(-camera, 0.0, Vector2.ONE)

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


func draw_ellipse_shadow(center: Vector2, radius: Vector2, color: Color) -> void:
	var ellipse := PackedVector2Array()
	for i in range(13):
		var angle := TAU * float(i) / 12.0
		ellipse.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	draw_colored_polygon(ellipse, color)


func draw_player() -> void:
	# Compact hand-drawn explorer: layered coat, limbs, gloves, hood and a directional lantern visor.
	var bob := sin(anim * 8.0) * (0.65 if grounded else 0.0)
	var lean := facing
	var foot_y := 8.0 + bob
	draw_ellipse_shadow(player + Vector2(0, 12), Vector2(8.0, 2.4), alpha(Color("#101a20"), 0.34))
	if move_target != NO_TARGET:
		draw_arc(Vector2(move_target, surface_y(move_target) - 6), 7, 0, TAU, 20, Color("#d7c18b"), 1.0)
	# Back leg and boot
	draw_line(player + Vector2(-2.0, 1.0 + bob), player + Vector2(-4.0, foot_y), Color("#35434a"), 2.5)
	draw_line(player + Vector2(-4.0, foot_y), player + Vector2(-6.0, foot_y + 1.0), Color("#202b32"), 3.0)
	# Forward leg
	draw_line(player + Vector2(2.0, 1.0 + bob), player + Vector2(4.0, foot_y), Color("#52605a"), 2.4)
	draw_line(player + Vector2(4.0, foot_y), player + Vector2(6.0, foot_y + 1.0), Color("#202b32"), 3.0)
	# Backpack silhouette
	draw_colored_polygon(PackedVector2Array([
		player + Vector2(-5.0, -9.0 + bob), player + Vector2(-8.0, -7.0 + bob),
		player + Vector2(-7.0, 0.0 + bob), player + Vector2(-3.0, 1.0 + bob)
	]), Color("#70513a"))
	draw_line(player + Vector2(-6.0, -6.0 + bob), player + Vector2(-6.0, -1.0 + bob), Color("#b18a58"), 0.8)
	# Torso and coat hem
	draw_colored_polygon(PackedVector2Array([
		player + Vector2(-4.0, -11.0 + bob), player + Vector2(3.0, -11.0 + bob),
		player + Vector2(5.0, -2.0 + bob), player + Vector2(3.0, 2.0 + bob),
		player + Vector2(-4.0, 2.0 + bob), player + Vector2(-5.0, -2.0 + bob)
	]), Color("#496b68"))
	draw_line(player + Vector2(-3.0, -8.0 + bob), player + Vector2(-2.0, -1.0 + bob), Color("#8ba18a"), 0.8)
	draw_line(player + Vector2(3.0, -8.0 + bob), player + Vector2(4.0, -2.0 + bob), Color("#293f43"), 0.8)
	# Belt and small brass buckle
	draw_line(player + Vector2(-4.0, -1.0 + bob), player + Vector2(4.0, -1.0 + bob), Color("#b28a58"), 1.0)
	draw_rect(Rect2(player + Vector2(-0.7, -2.0 + bob), Vector2(1.5, 2.0)), Color("#dfc17c"))
	# Arms, sleeves and hands
	draw_line(player + Vector2(-3.0, -9.0 + bob), player + Vector2(-6.0, -3.0 + bob), Color("#344f51"), 2.3)
	draw_circle(player + Vector2(-6.0, -3.0 + bob), 1.3, Color("#c59b72"))
	draw_line(player + Vector2(3.0, -9.0 + bob), player + Vector2(6.0 * lean, -4.0 + bob), Color("#587a72"), 2.3)
	draw_circle(player + Vector2(6.0 * lean, -4.0 + bob), 1.3, Color("#c59b72"))
	# Head, hood and face profile
	draw_circle(player + Vector2(0.0, -15.0 + bob), 4.1, Color("#bd9675"))
	draw_arc(player + Vector2(0.0, -15.0 + bob), 4.5, PI, TAU, 18, Color("#293d42"), 1.8)
	draw_colored_polygon(PackedVector2Array([
		player + Vector2(-5.0, -16.0 + bob), player + Vector2(-3.5, -21.0 + bob),
		player + Vector2(2.5, -21.0 + bob), player + Vector2(5.0, -17.0 + bob),
		player + Vector2(3.0, -18.0 + bob), player + Vector2(-3.0, -18.0 + bob)
	]), Color("#849b7b"))
	draw_line(player + Vector2(2.0 * lean, -15.0 + bob), player + Vector2(4.0 * lean, -15.0 + bob), Color("#77e2d3"), 1.3)
	draw_circle(player + Vector2(-3.2, -20.0 + bob), 0.8, Color("#d5c58e"))
	# Aim marker subtly indicates where the explorer is looking.
	var eye := player + Vector2(4.0 * lean, -15.0 + bob)
	draw_line(eye, eye + aim_direction * 5.0, alpha(Color("#8ce5d8"), 0.65), 0.8)


func draw_hud() -> void:
	draw_rect(Rect2(0, 0, VIEW.x, 82), Color("#101d24"))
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
	button_draw(Rect2(890, 12, 110, 56), "СОХРАНИТЬ", Color("#334b4b"))
	button_draw(Rect2(1010, 12, 130, 56), "НОВАЯ ДОЛИНА", Color("#675343"))
	button_draw(Rect2(1150, 12, 120, 56), "ЭКРАН F11", Color("#3f5260"))
	draw_rect(Rect2(0, 638, VIEW.x, 82), Color("#101d24"))
	draw_rect(Rect2(0, 638, VIEW.x, 2), Color("#59665f"))
	var contract_text := "КОНТРАКТ: сдать %d ед. %s · %d/%d · награда %d" % [
		contract_goal, "руды" if contract_type == "ore" else "нефти", contract_progress, contract_goal, contract_reward
	]
	draw_string(ThemeDB.fallback_font, Vector2(30, 662), contract_text, HORIZONTAL_ALIGNMENT_LEFT, 590, 13, Color("#e8d8b8"))
	draw_string(ThemeDB.fallback_font, Vector2(30, 693), notice, HORIZONTAL_ALIGNMENT_LEFT, 770, 12, Color("#b8c9bd"))
	draw_string(ThemeDB.fallback_font, Vector2(815, 662), "A/D ИДТИ · ПРОБЕЛ ПРЫЖОК · ЛКМ УДАЛЯЕТ ТОЧКУ", HORIZONTAL_ALIGNMENT_LEFT, 450, 10, Color("#91b9b1"))
	draw_string(ThemeDB.fallback_font, Vector2(815, 686), "E КОПАТЬ · F СКАН · T ТОРГОВЛЯ · U БУР · ESC ПАУЗА", HORIZONTAL_ALIGNMENT_LEFT, 450, 10, Color("#91b9b1"))
	draw_string(ThemeDB.fallback_font, Vector2(1150, 709), VERSION_LABEL, HORIZONTAL_ALIGNMENT_LEFT, 120, 9, Color("#9cb7aa"))


func button_draw(rect: Rect2, label: String, color: Color) -> void:
	draw_rect(rect.grow(2.0), alpha(Color("#0b1118"), 0.65))
	draw_rect(rect, Color("#182b31").lerp(color, 0.55))
	draw_rect(rect, Color("#a6c4a0").lerp(Color("#d8bd83"), 0.45), false, 1.0)
	draw_line(rect.position + Vector2(5, 4), rect.position + Vector2(rect.size.x - 5, 4), alpha(Color("#b8d2ae"), 0.35), 1.0)
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(12, 34), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 20, 12, Color("#e6e2c9"))


func draw_title_backdrop() -> void:
	draw_sky()
	draw_set_transform(-camera, 0.0, Vector2.ONE)
	draw_ridges()
	draw_terrain()
	draw_towns()
	draw_surface()
	draw_anomalies()
	draw_player()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_rect(Rect2(Vector2.ZERO, VIEW), alpha(Color("#07111d"), 0.28))


func draw_title() -> void:
	draw_title_backdrop()
	draw_rect(Rect2(62, 72, 535, 584), alpha(Color("#111a27"), 0.90))
	draw_rect(Rect2(62, 72, 535, 584), alpha(Color("#eacb91"), 0.72), false, 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(108, 174), "TERAVEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 52, Color("#f0dfc0"))
	draw_string(ThemeDB.fallback_font, Vector2(110, 210), "ТЫ КОПАЕШЬ НЕ В БЛОКИ. ТЫ КОПАЕШЬ В МИР.", HORIZONTAL_ALIGNMENT_LEFT, 440, 13, Color("#a9d0c4"))
	draw_line(Vector2(110, 232), Vector2(545, 232), alpha(Color("#d4ad72"), 0.75), 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(110, 268), "Исследуй недра треугольной земли.", HORIZONTAL_ALIGNMENT_LEFT, 440, 16, Color("#d1d8ce"))
	draw_string(ThemeDB.fallback_font, Vector2(115, 294), "SEED МИРА", HORIZONTAL_ALIGNMENT_LEFT, 110, 12, Color("#e8c58a"))
	draw_rect(Rect2(225, 276, 305, 32), Color("#263743"))
	draw_rect(Rect2(225, 276, 305, 32), alpha(Color("#eacb91"), 0.7 if seed_editing else 0.3), false, 1.0)
	var seed_display := seed_input if seed_editing else str(seed_value)
	draw_string(ThemeDB.fallback_font, Vector2(238, 298), seed_display, HORIZONTAL_ALIGNMENT_LEFT, 275, 16, Color("#f3e5cd"))
	if seed_editing and fmod(anim, 1.0) < 0.56:
		var caret_x := seed_caret_x()
		draw_line(Vector2(caret_x, 282), Vector2(caret_x, 300), Color("#fff2d6"), 1.8)
		var labels := ["НОВАЯ ЭКСПЕДИЦИЯ", "ПРОДОЛЖИТЬ", "УПРАВЛЕНИЕ", "ВЫЙТИ"]
	for i in range(4):
		menu_button(Rect2(115, 338 + float(i) * 62.0, 415, 48), labels[i], i == menu_choice, i == 1 and not has_save)
	draw_string(ThemeDB.fallback_font, Vector2(110, 626), "ПРОЦЕДУРНАЯ ДОЛИНА · ТРЕУГОЛЬНАЯ ГЕОЛОГИЯ", HORIZONTAL_ALIGNMENT_LEFT, 450, 10, Color("#8ba79e"))
	draw_string(ThemeDB.fallback_font, Vector2(110, 646), VERSION_LABEL, HORIZONTAL_ALIGNMENT_LEFT, 220, 12, Color("#e8c58a"))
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
	var chosen_seed := seed_value
	if seed_input.is_valid_int():
		chosen_seed = int(seed_input)
	new_world(chosen_seed)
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
	if screen == "title" and Rect2(225, 276, 305, 32).has_point(pos):
		seed_editing = true
		seed_input = str(seed_value)
		Input.set_default_cursor_shape(Input.CURSOR_IBEAM)
		return
	if screen == "title":
		seed_editing = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	var base_y := 338.0 if screen == "title" else 267.0
	for i in range(4):
		var rect := Rect2(115, base_y + float(i) * 62.0, 415, 48) if screen == "title" else Rect2(450, base_y + float(i) * 62.0, 380, 50)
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
	cfg.set_value("game", "minerals", minerals)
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
	minerals = cfg.get_value("game", "minerals", minerals)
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
