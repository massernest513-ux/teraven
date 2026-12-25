extends Node2D
## TERAVEN — side-view excavation through a Delaunay mesh of random earth points.

const VIEW := Vector2(1280.0, 720.0)
const VERSION_LABEL := "BETA 1.3.3"
const WORLD_W := 8192.0
const WORLD_BOTTOM := 3600.0
const SURFACE_STEP := 8.0
const RANDOM_POINTS := 32000
const MIN_SPACING := 16.5
const POISSON_CELL := 24.0
const BUCKET_SIZE := 128.0
const BUCKET_COLS := 64
const BUCKET_ROWS := 29
const FOG_PIXEL_WORLD := 8.0
const FOG_COLS := 1024
const FOG_ROWS := 450
const FOG_REVEAL_RADIUS := 260.0
const FOG_REVEAL_FEATHER := 112.0
const FOG_REVEAL_INTERVAL := 0.10
const MAX_SURFACE_GRADE := 0.95
const PLAYER_W := 6.5
const PLAYER_H := 17.0
const SPEED := 146.7
const GRAVITY := 1120.0
const JUMP := 304.1
const JUMP_BUFFER_DURATION := 0.16
const COYOTE_DURATION := 0.12
const CAMERA_PLAYER_SCREEN_Y := 428.0
const CAMERA_TOP_LIMIT := -340.0
const DAY_LENGTH := 600.0
const SURFACE_STEP_UP_LIMIT := 12.0
const CAVE_STEP_UP_LIMIT := 8.0
const SAVE_PATH := "user://teraven_beta_114_save.cfg"
const LEGACY_SAVE_PATH := "user://teraven_beta_112_save.cfg"
const NO_TARGET := -10000.0
const SOIL := Color("#9c704d")
const SOIL_DARK := Color("#6f503a")
const TURF_BAND_HEIGHT := 3.8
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
const ATLAS_CROWN := Rect2(0.0, 0.0, 232.0, 140.0)
const ATLAS_CLOUD := Rect2(0.0, 145.0, 454.0, 160.0)
const ATLAS_TRUNK_A := Rect2(8.0, 310.0, 84.0, 156.0)
const ATLAS_TRUNK_B := Rect2(190.0, 306.0, 94.0, 160.0)
const ATLAS_ROOTS_A := Rect2(430.0, 300.0, 40.0, 86.0)
const ATLAS_ROOTS_B := Rect2(468.0, 300.0, 42.0, 86.0)
const ATLAS_GRASS_BACK := Rect2(338.0, 350.0, 70.0, 76.0)
const ATLAS_GRASS_FRONT := Rect2(430.0, 365.0, 60.0, 66.0)
const PLAYER_BODY_OFFSETS := [
	Vector2(-PLAYER_W + 1.0, -PLAYER_H + 3.0),
	Vector2(PLAYER_W - 1.0, -PLAYER_H + 3.0),
	Vector2(-PLAYER_W + 1.0, 0.0),
	Vector2(PLAYER_W - 1.0, 0.0),
	Vector2(-PLAYER_W + 1.0, PLAYER_H - 1.0),
	Vector2(PLAYER_W - 1.0, PLAYER_H - 1.0)
]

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
var render_chunk_faces: Array = []
var revealed_face_ids: Array = []
var render_chunk_meshes: Array = []
var render_chunk_dirty := PackedByteArray()
var dirty_render_chunk_ids: Array = []
var fog_revealed := PackedByteArray()
var fog_base_alpha := PackedByteArray()
var fog_image: Image
var fog_texture: ImageTexture
var fog_discovery_dirty := false
var fog_autosave_timer := 0.0
var fog_reveal_timer := 0.0
var terrain_canvas_material: CanvasItemMaterial
var environment_atlas: Texture2D
var atlas_keyed_pixel_count := 0
var atlas_black_keyed_pixel_count := 0
var sky_gradient_texture: Texture2D
var sky_gradient_textures: Array = []
var sky_phase_index := -1
var sky_gradient_next_texture: Texture2D
var sky_gradient_blend := 0.0
var last_rendered_chunks := 0
var last_rendered_faces := 0
var draw_stamp := 0
var surface := PackedVector2Array()
var surface_heights: Array = []
var trees: Array = []
var grass_blades: Array = []
var grass_blades_by_point: Array = []
var grass_patches: Array = []
var minerals := {"copper": 0, "iron": 0, "silver": 0, "gold": 0, "cobalt": 0, "quartz": 0}
var mineral_gains := {"copper": 0, "iron": 0, "silver": 0, "gold": 0, "cobalt": 0, "quartz": 0}
var menu_redraw_clock := 0.0
var towns: Array = []
var anomalies: Array = []

var player := Vector2(1200.0, 170.0)
var velocity := Vector2.ZERO
var grounded := false
var jump_buffer_time := 0.0
var coyote_time := 0.0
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
var walk_phase := 0.0
var walk_weight := 0.0
var dig_timer := 0.0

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
	prepare_environment_art()
	terrain_canvas_material = CanvasItemMaterial.new()
	terrain_canvas_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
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


func prepare_environment_art() -> void:
	var source := load("res://cloud.png") as Texture2D
	if source != null:
		var atlas_image := source.get_image()
		if atlas_image != null and not atlas_image.is_empty():
			# cloud.png is RGB (no alpha channel). Convert before writing transparency;
			# otherwise keyed pixels become opaque black rectangles.
			atlas_image.convert(Image.FORMAT_RGBA8)
			# Key only background-colored regions connected to image borders.
			# This removes black/blue matte without erasing dark outlines or texture details.
			var image_w := atlas_image.get_width()
			var image_h := atlas_image.get_height()
			var visited := PackedByteArray()
			visited.resize(image_w * image_h)
			var flood := PackedInt32Array()
			for edge_x in range(image_w):
				flood.append(edge_x)
				flood.append((image_h - 1) * image_w + edge_x)
			for edge_y in range(1, image_h - 1):
				flood.append(edge_y * image_w)
				flood.append(edge_y * image_w + image_w - 1)
			var cursor := 0
			while cursor < flood.size():
				var pixel_id: int = flood[cursor]
				cursor += 1
				if visited[pixel_id] != 0:
					continue
				visited[pixel_id] = 1
				var px := pixel_id % image_w
				var py := int(pixel_id / image_w)
				var pixel := atlas_image.get_pixel(px, py)
				var is_blue_matte := pixel.a > 0.05 and pixel.b > 0.48 and pixel.b - maxf(pixel.r, pixel.g) > 0.18
				var is_black_matte := pixel.a > 0.05 and maxf(pixel.r, maxf(pixel.g, pixel.b)) < 0.16
				if not is_blue_matte and not is_black_matte:
					continue
				atlas_image.set_pixel(px, py, Color(pixel.r, pixel.g, pixel.b, 0.0))
				if is_blue_matte:
					atlas_keyed_pixel_count += 1
				else:
					atlas_black_keyed_pixel_count += 1
				if px > 0:
					flood.append(pixel_id - 1)
				if px + 1 < image_w:
					flood.append(pixel_id + 1)
				if py > 0:
					flood.append(pixel_id - image_w)
				if py + 1 < image_h:
					flood.append(pixel_id + image_w)
			# Extend neighboring sprite RGB under transparent pixels so linear filtering
			# cannot pull a dark matte color into the visible silhouette.
			var bleed_source := atlas_image.duplicate()
			for y in range(1, image_h - 1):
				for x in range(1, image_w - 1):
					if atlas_image.get_pixel(x, y).a > 0.01:
						continue
					var edge_color := Color.TRANSPARENT
					var found_edge := false
					for oy in range(-1, 2):
						if found_edge:
							break
						for ox in range(-1, 2):
							if ox == 0 and oy == 0:
								continue
							var neighbor: Color = bleed_source.get_pixel(x + ox, y + oy)
							if neighbor.a > 0.5:
								edge_color = Color(neighbor.r, neighbor.g, neighbor.b, 0.0)
								found_edge = true
								break
					if found_edge:
						atlas_image.set_pixel(x, y, edge_color)
			environment_atlas = ImageTexture.create_from_image(atlas_image)
	sky_gradient_textures.clear()
	for i in range(32):
		var palette := sky_palette_for_phase(float(i) / 32.0)
		var sky_image := Image.create(1, 64, false, Image.FORMAT_RGBA8)
		for y in range(64):
			var t := float(y) / 63.0
			var color: Color = palette[0].lerp(palette[1], smooth_curve(clampf(t / 0.58, 0.0, 1.0)))
			if t > 0.58:
				color = palette[1].lerp(palette[2], smooth_curve((t - 0.58) / 0.42))
			sky_image.set_pixel(0, y, color)
		sky_gradient_textures.append(ImageTexture.create_from_image(sky_image))
	sky_phase_index = -1
	update_sky_gradient()


func atlas_image_pixel_is_background(pixel: Color) -> bool:
	var blue_background := pixel.b > 0.72 and (pixel.b - maxf(pixel.r, pixel.g)) > 0.34
	var black_background := maxf(pixel.r, maxf(pixel.g, pixel.b)) < 0.045
	return blue_background or black_background


func sky_palette_for_phase(phase: float) -> Array:
	var stops: Array = [
		{"t": 0.0, "top": Color("#26364c"), "mid": Color("#786879"), "low": Color("#d99b80")},
		{"t": 0.18, "top": Color("#42677e"), "mid": Color("#9bb9bb"), "low": Color("#efd0a5")},
		{"t": 0.48, "top": Color("#42677e"), "mid": Color("#9bb9bb"), "low": Color("#efd0a5")},
		{"t": 0.64, "top": Color("#40364e"), "mid": Color("#9d606d"), "low": Color("#e49b6e")},
		{"t": 0.80, "top": Color("#091322"), "mid": Color("#1c2b43"), "low": Color("#354253")},
		{"t": 0.94, "top": Color("#091322"), "mid": Color("#1c2b43"), "low": Color("#354253")},
		{"t": 1.0, "top": Color("#26364c"), "mid": Color("#786879"), "low": Color("#d99b80")}
	]
	var index := stops.size() - 2
	for i in range(stops.size() - 1):
		if phase >= float(stops[i]["t"]) and phase <= float(stops[i + 1]["t"]):
			index = i
			break
	var a: Dictionary = stops[index]
	var b: Dictionary = stops[index + 1]
	var weight := clampf((phase - float(a["t"])) / maxf(0.001, float(b["t"]) - float(a["t"])), 0.0, 1.0)
	weight = weight * weight * (3.0 - 2.0 * weight)
	var top_a: Color = a["top"]
	var top_b: Color = b["top"]
	var mid_a: Color = a["mid"]
	var mid_b: Color = b["mid"]
	var low_a: Color = a["low"]
	var low_b: Color = b["low"]
	return [
		top_a.lerp(top_b, weight),
		mid_a.lerp(mid_b, weight),
		low_a.lerp(low_b, weight)
	]


func update_sky_gradient() -> void:
	if sky_gradient_textures.is_empty():
		return
	var phase := fposmod(day_clock, DAY_LENGTH) / DAY_LENGTH
	var scaled_phase := phase * float(sky_gradient_textures.size())
	var current_index := clampi(int(floor(scaled_phase)), 0, sky_gradient_textures.size() - 1)
	var next_index := (current_index + 1) % sky_gradient_textures.size()
	sky_gradient_blend = smooth_curve(scaled_phase - floor(scaled_phase))
	if current_index != sky_phase_index:
		sky_phase_index = current_index
		sky_gradient_texture = sky_gradient_textures[current_index]
	sky_gradient_next_texture = sky_gradient_textures[next_index]


func smooth_curve(value: float) -> float:
	var t := clampf(value, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func daylight_strength() -> float:
	var phase := fposmod(day_clock, DAY_LENGTH) / DAY_LENGTH
	if phase < 0.18:
		var dawn := phase / 0.18
		return lerpf(0.18, 1.0, dawn * dawn * (3.0 - 2.0 * dawn))
	if phase < 0.50:
		return 1.0
	if phase < 0.64:
		return lerpf(1.0, 0.30, smooth_curve((phase - 0.50) / 0.14))
	if phase < 0.80:
		return lerpf(0.30, 0.0, smooth_curve((phase - 0.64) / 0.16))
	if phase < 0.94:
		return 0.0
	return lerpf(0.0, 0.18, smooth_curve((phase - 0.94) / 0.06))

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
	if screen != "game":
		return
	anim += delta
	dig_timer = maxf(0.0, dig_timer - delta)
	jump_buffer_time = maxf(0.0, jump_buffer_time - delta)
	day_clock += delta
	while day_clock >= DAY_LENGTH:
		day_clock -= DAY_LENGTH
		day += 1
		notice = "День %d. Цены на рынке обновились." % day
		save_game()
	update_sky_gradient()
	var mouse_world := get_viewport().get_mouse_position() + camera
	var aim_delta := mouse_world - (player + Vector2(0.0, -9.0))
	if aim_delta.length_squared() > 4.0:
		aim_direction = aim_delta.normalized()
	var dir := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir += 1.0
	var speed := SPEED * (1.0 + float(drill_level - 1) * 0.055)
	move_target = NO_TARGET
	if dir != 0.0:
		velocity.x = dir * speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 7.0 * delta)
	_physics(delta)
	update_character_facing(velocity.x if grounded else 0.0)
	var moving := grounded and absf(velocity.x) > 8.0 and absf(velocity.y) < 18.0
	walk_weight = move_toward(walk_weight, 1.0 if moving else 0.0, delta * 4.2)
	if moving:
		walk_phase += delta * clampf(absf(velocity.x) * 0.026, 1.1, 4.5)
	player.x = clampf(player.x, PLAYER_W, WORLD_W - PLAYER_W)
	player.y = clampf(player.y, 100.0, WORLD_BOTTOM)
	fog_reveal_timer += delta
	if fog_reveal_timer >= FOG_REVEAL_INTERVAL:
		fog_reveal_timer = fposmod(fog_reveal_timer, FOG_REVEAL_INTERVAL)
		if update_fog_reveal():
			fog_discovery_dirty = true
			fog_autosave_timer = 0.0
	if fog_discovery_dirty:
		fog_autosave_timer += delta
		if fog_autosave_timer >= 3.0:
			save_fog_discovery()
	deepest = maxf(deepest, maxf(0.0, player.y - surface_y(player.x)))
	update_camera()
	queue_redraw()


func update_camera() -> void:
	camera.x = clampf(player.x - VIEW.x * 0.5, 0.0, WORLD_W - VIEW.x)
	camera.y = clampf(player.y - CAMERA_PLAYER_SCREEN_Y, CAMERA_TOP_LIMIT, WORLD_BOTTOM - VIEW.y + 100.0)

func ground_contact_probe(p: Vector2) -> bool:
	var surface_feet_y := surface_y(p.x) - float(PLAYER_H - 1)
	if surface_supported(p.x) and absf(p.y - surface_feet_y) <= 3.5:
		return true
	var probe_y := p.y + PLAYER_H + 1.8
	for offset in [-PLAYER_W * 0.62, 0.0, PLAYER_W * 0.62]:
		if solid_at(Vector2(p.x + offset, probe_y)):
			return true
	return false


func update_character_facing(horizontal_speed: float) -> void:
	# During a stride, the explorer faces the travel direction. When still,
	# the head and body return to following the mouse aim.
	if absf(horizontal_speed) > 8.0:
		facing = signf(horizontal_speed)
	elif absf(aim_direction.x) > 0.12:
		facing = signf(aim_direction.x)


func surface_step_is_walkable(from_x: float, to_x: float) -> bool:
	var run := absf(to_x - from_x)
	if run < 0.001:
		return true
	var rise := surface_y(from_x) - surface_y(to_x)
	if rise <= 0.0:
		return true
	return rise / run <= MAX_SURFACE_GRADE


func resolve_body_overlap() -> bool:
	if not body_solid(player):
		return true
	var away_x := -signf(velocity.x) if absf(velocity.x) > 0.1 else -signf(facing)
	var directions: Array[Vector2] = [
		Vector2(0.0, -1.0),
		Vector2(away_x, 0.0),
		Vector2(away_x, -1.0).normalized(),
		Vector2(-away_x, 0.0),
		Vector2(-away_x, -1.0).normalized(),
		Vector2(0.0, 1.0),
		Vector2(away_x, 1.0).normalized(),
		Vector2(-away_x, 1.0).normalized()
	]
	for distance in range(1, 49):
		for direction in directions:
			var candidate := player + direction * float(distance)
			if not body_solid(candidate):
				player = candidate
				if direction.x != 0.0:
					velocity.x = 0.0
				if direction.y != 0.0:
					velocity.y = 0.0
				grounded = direction.y < 0.0 or ground_contact_probe(player)
				return true
	return false


func _physics(delta: float) -> void:
	if not grounded and body_solid(player):
		resolve_body_overlap()
	var jump_started := false
	var can_jump := grounded or coyote_time > 0.0 or ground_contact_probe(player)
	if jump_buffer_time > 0.0 and can_jump:
		velocity.y = -JUMP
		player.y -= 2.5
		grounded = false
		coyote_time = 0.0
		jump_buffer_time = 0.0
		jump_started = true

	var horizontal_delta := velocity.x * delta
	var current_ground_y := surface_y(player.x) - float(PLAYER_H - 1)
	var surface_contact := velocity.y >= 0.0 and surface_supported(player.x) and absf(player.y - current_ground_y) <= 8.0
	if absf(horizontal_delta) > 0.001:
		if surface_contact:
			var steps := maxi(1, int(ceil(absf(horizontal_delta) / 1.5)))
			var step_delta := horizontal_delta / float(steps)
			for step_index in range(steps):
				var sample_x := clampf(player.x + step_delta, PLAYER_W, WORLD_W - PLAYER_W)
				if surface_supported(sample_x):
					var sample_ground_y := surface_y(sample_x) - float(PLAYER_H - 1)
					var vertical_change := sample_ground_y - player.y
					if not surface_step_is_walkable(player.x, sample_x):
						velocity.x = 0.0
						break
					if vertical_change > 26.0:
						player.x = sample_x
						grounded = false
						break
					player.x = sample_x
					player.y = sample_ground_y
					velocity.y = 0.0
					grounded = true
				else:
					var candidate := Vector2(sample_x, player.y)
					if body_solid(candidate):
						velocity.x = 0.0
						move_target = NO_TARGET
						break
					player.x = sample_x
					grounded = false
		else:
			var steps := maxi(1, int(ceil(absf(horizontal_delta) / 1.75)))
			var step_delta := horizontal_delta / float(steps)
			for step_index in range(steps):
				var candidate := Vector2(player.x + step_delta, player.y)
				if body_solid(candidate):
					var stepped := false
					if grounded or ground_contact_probe(player):
						for lift in [2.0, 4.0, 6.0, CAVE_STEP_UP_LIMIT]:
							var raised := Vector2(candidate.x, player.y - lift)
							if not body_solid(raised) and ground_contact_probe(raised):
								player = raised
								stepped = true
								break
					if not stepped:
						velocity.x = 0.0
						break
				else:
					player = candidate

	var target_ground_y := surface_y(player.x) - float(PLAYER_H - 1)
	if not jump_started and velocity.y >= 0.0 and surface_supported(player.x) and absf(player.y - target_ground_y) <= 8.0:
		player.y = target_ground_y
		velocity.y = 0.0
		grounded = true
	elif not jump_started and velocity.y >= 0.0 and ground_contact_probe(player):
		velocity.y = 0.0
		grounded = true
	else:
		velocity.y = minf(velocity.y + GRAVITY * delta, 720.0)
		var vertical_delta := velocity.y * delta
		var vertical_steps := maxi(1, int(ceil(absf(vertical_delta) / 1.25)))
		var vertical_step := vertical_delta / float(vertical_steps)
		grounded = false
		for step_index in range(vertical_steps):
			var candidate := Vector2(player.x, player.y + vertical_step)
			if body_solid(candidate):
				if vertical_step > 0.0:
					grounded = true
				velocity.y = 0.0
				break
			player = candidate
		if not grounded and velocity.y >= 0.0 and ground_contact_probe(player):
			grounded = true
			velocity.y = 0.0
	if not grounded and body_solid(player):
		resolve_body_overlap()
	if grounded:
		coyote_time = COYOTE_DURATION
	else:
		coyote_time = maxf(0.0, coyote_time - delta)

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
	render_chunk_faces.clear()
	revealed_face_ids.clear()
	render_chunk_meshes.clear()
	render_chunk_dirty = PackedByteArray()
	dirty_render_chunk_ids.clear()
	fog_revealed = PackedByteArray()
	fog_base_alpha = PackedByteArray()
	fog_image = null
	fog_texture = null
	fog_discovery_dirty = false
	fog_autosave_timer = 0.0
	fog_reveal_timer = 0.0
	surface = PackedVector2Array()
	surface_heights.clear()
	trees.clear()
	grass_blades.clear()
	grass_patches.clear()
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
	day_clock = 150.0
	contract_progress = 0
	completed = false
	selected_point = -1
	move_target = NO_TARGET
	velocity = Vector2.ZERO
	grounded = false
	jump_buffer_time = 0.0
	coyote_time = 0.0
	walk_phase = 0.0
	walk_weight = 0.0
	dig_timer = 0.0
	anim = 0.0
	make_surface()
	prepare_fog_texture()
	make_mesh()
	make_towns()
	make_deposits()
	make_anomalies()
	make_trees()
	player = Vector2(WORLD_W * 0.5, surface_y(WORLD_W * 0.5) - float(PLAYER_H - 1))
	update_camera()
	update_sky_gradient()
	seed_input = str(seed_value)
	notice = "Долина создана · seed %d · вырабатывай пласты, чтобы открывать шахты." % seed_value
	queue_redraw()


func make_surface() -> void:
	var noise_knots: Array = []
	for i in range(34):
		noise_knots.append(rng.randf_range(-1.0, 1.0))
	grass_blades_by_point.clear()
	grass_blades.clear()
	grass_patches.clear()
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
		if rng.randf() < 0.88:
			for blade_index in range(rng.randi_range(2, 4)):
				var blade := {
					"point_id": point_id,
					"pos": point + Vector2(rng.randf_range(-3.2, 3.2), rng.randf_range(-0.3, 0.4)),
					"height": rng.randf_range(5.5, 10.5),
					"lean": rng.randf_range(-3.1, 3.1),
					"tone": rng.randf_range(0.0, 1.0),
					"width": rng.randf_range(0.75, 1.35)
				}
				local_blades.append(blade)
				grass_blades.append(blade)
		grass_blades_by_point.append(local_blades)
		if point_id % 4 == 0 and rng.randf() < 0.76:
			grass_patches.append({
				"pos": point + Vector2(rng.randf_range(-6.0, 6.0), 0.0),
				"scale": rng.randf_range(0.78, 1.22),
				"variant": rng.randi_range(0, 1),
				"roots": rng.randf() < 0.52
			})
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
		"mined": false,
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
	render_chunk_faces.clear()
	render_chunk_meshes.clear()
	render_chunk_dirty.resize(BUCKET_COLS * BUCKET_ROWS)
	render_chunk_dirty.fill(0)
	dirty_render_chunk_ids.clear()
	for i in range(BUCKET_COLS * BUCKET_ROWS):
		buckets.append([])
		render_chunk_faces.append([])
		render_chunk_meshes.append(null)
	for face in faces:
		var face_points: PackedVector2Array = face["points"]
		var min_x := minf(face_points[0].x, minf(face_points[1].x, face_points[2].x))
		var max_x := maxf(face_points[0].x, maxf(face_points[1].x, face_points[2].x))
		var min_y := minf(face_points[0].y, minf(face_points[1].y, face_points[2].y))
		var max_y := maxf(face_points[0].y, maxf(face_points[1].y, face_points[2].y))
		var x0 := clampi(int(floor(min_x / BUCKET_SIZE)), 0, BUCKET_COLS - 1)
		var x1 := clampi(int(floor(max_x / BUCKET_SIZE)), 0, BUCKET_COLS - 1)
		var y0 := clampi(int(floor(min_y / BUCKET_SIZE)), 0, BUCKET_ROWS - 1)
		var y1 := clampi(int(floor(max_y / BUCKET_SIZE)), 0, BUCKET_ROWS - 1)
		for by in range(y0, y1 + 1):
			for bx in range(x0, x1 + 1):
				buckets[by * BUCKET_COLS + bx].append(int(face["id"]))
		var center: Vector2 = face["center"]
		var render_bx := clampi(int(floor(center.x / BUCKET_SIZE)), 0, BUCKET_COLS - 1)
		var render_by := clampi(int(floor(center.y / BUCKET_SIZE)), 0, BUCKET_ROWS - 1)
		render_chunk_faces[render_by * BUCKET_COLS + render_bx].append(int(face["id"]))
	for chunk_id in range(render_chunk_faces.size()):
		rebuild_render_chunk(chunk_id)


func rebuild_render_chunk(chunk_id: int) -> void:
	if chunk_id < 0 or chunk_id >= render_chunk_faces.size():
		return
	var face_ids: Array = render_chunk_faces[chunk_id]
	render_chunk_dirty[chunk_id] = 0
	if face_ids.is_empty():
		render_chunk_meshes[chunk_id] = null
		return
	var chunk_x := chunk_id % BUCKET_COLS
	var chunk_y := int(chunk_id / BUCKET_COLS)
	var origin := Vector2(float(chunk_x) * BUCKET_SIZE, float(chunk_y) * BUCKET_SIZE)
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	vertices.resize(face_ids.size() * 3)
	colors.resize(face_ids.size() * 3)
	var vertex_index := 0
	for face_id in face_ids:
		var face: Dictionary = faces[face_id]
		var polygon: PackedVector2Array = face["points"]
		var color: Color = mined_face_color(face) if face["mined"] else face["color"]
		for point in polygon:
			vertices[vertex_index] = Vector3(point.x - origin.x, point.y - origin.y, 0.0)
			colors[vertex_index] = color
			vertex_index += 1
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if mesh.get_surface_count() > 0 and terrain_canvas_material != null:
		mesh.surface_set_material(0, terrain_canvas_material)
	render_chunk_meshes[chunk_id] = mesh


func mark_render_chunk_dirty(face_id: int) -> void:
	if face_id < 0 or face_id >= faces.size():
		return
	var center: Vector2 = faces[face_id]["center"]
	var bx := clampi(int(floor(center.x / BUCKET_SIZE)), 0, BUCKET_COLS - 1)
	var by := clampi(int(floor(center.y / BUCKET_SIZE)), 0, BUCKET_ROWS - 1)
	var chunk_id := by * BUCKET_COLS + bx
	if chunk_id < render_chunk_dirty.size() and render_chunk_dirty[chunk_id] == 0:
		render_chunk_dirty[chunk_id] = 1
		dirty_render_chunk_ids.append(chunk_id)


func rebuild_dirty_render_chunks() -> void:
	for chunk_id in dirty_render_chunk_ids:
		rebuild_render_chunk(int(chunk_id))
	dirty_render_chunk_ids.clear()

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
				"seed": rng.randi(),
				"trunk_variant": rng.randi_range(0, 1)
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
		if not face["mined"] and point_in_triangle(p, face["points"]):
			return true
	return false


func body_solid(p: Vector2) -> bool:
	for offset in PLAYER_BODY_OFFSETS:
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
		if face["mined"]:
			continue
		var ids: PackedInt32Array = face["vertices"]
		for id in ids:
			if id == b:
				return true
	return false


func mark_point_geometry_mined(point_id: int) -> Array:
	if point_id < 0 or point_id >= point_faces.size():
		return []
	var affected: Array = []
	for face_id in point_faces[point_id]:
		var face: Dictionary = faces[face_id]
		if not face["mined"]:
			face["mined"] = true
			faces[face_id] = face
			mark_render_chunk_dirty(face_id)
			affected.append(face_id)
	# Keep every vertex, edge and triangle in the mesh. Mined faces become passable,
	# slate-grey cave surfaces instead of disappearing and exposing the sky.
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
		var has_mineable_face := false
		for face_id in point_faces[id]:
			if not faces[face_id]["mined"]:
				has_mineable_face = true
				break
		if not has_mineable_face:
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
		move_target = NO_TARGET
		notice = "Участок вне досягаемости · подойди к нему вручную."
		return
	var affected: Array = []
	var required := 1
	for face_id in point_faces[point_id]:
		var face: Dictionary = faces[face_id]
		if face["mined"]:
			continue
		affected.append(face_id)
		required = maxi(required, int(face["hardness"]))
	if affected.is_empty():
		notice = "Этот участок уже выработан."
		return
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

	# A mined face exposes nearby deposits, but the original topology is preserved.
	for neighbor in point_links[point_id]:
		for face_id in point_faces[neighbor]:
			var adjacent_face: Dictionary = faces[face_id]
			if adjacent_face["mined"] or adjacent_face["resource"] == "":
				continue
			if adjacent_face["center"].distance_to(points[point_id]) <= 64.0:
				if not adjacent_face["revealed"]:
					revealed_face_ids.append(face_id)
				adjacent_face["revealed"] = true
				faces[face_id] = adjacent_face

	ore += ore_gain
	oil += oil_gain
	stone += stone_gain
	if contract_type == "ore":
		contract_progress = mini(contract_goal, contract_progress + ore_gain)
	else:
		contract_progress = mini(contract_goal, contract_progress + oil_gain)
	var mined_count := affected.size()
	for face_id in affected:
		var face: Dictionary = faces[face_id]
		face["mined"] = true
		faces[face_id] = face
		mark_render_chunk_dirty(face_id)
	rebuild_dirty_render_chunks()
	dug_faces += mined_count
	dig_timer = 0.32
	selected_point = -1

	var mineral_parts := PackedStringArray()
	for variant in MINERAL_TYPES:
		var found_amount: int = int(mineral_gains.get(variant, 0))
		if found_amount > 0:
			mineral_parts.append("%s +%d" % [MINERAL_LABELS[variant], found_amount])
	if ore_gain > 0 or oil_gain > 0:
		var loot_text := ", ".join(mineral_parts)
		if oil_gain > 0:
			loot_text += (" · " if not loot_text.is_empty() else "") + "нефть +%d" % oil_gain
		notice = "Пласт выработан: %s · открыто граней: %d." % [loot_text, mined_count]
		play_tone(600.0 if ore_gain > 0 else 250.0, 0.2)
	elif exposed > 0:
		notice = "Пласт выработан · открыта аномалия!"
		play_tone(850.0, 0.24)
	else:
		notice = "Грунт выработан · проявилась тёмная порода."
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
			move_target = NO_TARGET
			notice = "%s · подойди самостоятельно · дома: %d · жители: %d." % [town["name"], town["houses"], town["people"].size()]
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
				jump_buffer_time = JUMP_BUFFER_DURATION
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
			move_target = NO_TARGET
			notice = "Автоматическое движение отключено · используй A / D."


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
	draw_underground_backdrop()
	draw_terrain()
	draw_fog_of_war()
	draw_cave_lantern()
	draw_towns()
	draw_surface()
	draw_anomalies()
	draw_player()
	var night_overlay := (1.0 - daylight_strength()) * 0.28
	if night_overlay > 0.005:
		draw_rect(Rect2(camera, VIEW), alpha(Color("#08111f"), night_overlay))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_hud()

func draw_sky() -> void:
	if sky_gradient_texture != null:
		draw_texture_rect(sky_gradient_texture, Rect2(Vector2.ZERO, VIEW), false)
		if sky_gradient_next_texture != null and sky_gradient_blend > 0.001:
			draw_texture_rect(sky_gradient_next_texture, Rect2(Vector2.ZERO, VIEW), false, Color(1.0, 1.0, 1.0, sky_gradient_blend))
	else:
		draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#52616b"))
	var phase := fposmod(day_clock, DAY_LENGTH) / DAY_LENGTH
	var light := daylight_strength()
	if phase < 0.64:
		var sun_progress := clampf(phase / 0.64, 0.0, 1.0)
		var sun_x := lerpf(-80.0, 1360.0, sun_progress)
		var sun_y := 280.0 - sin(sun_progress * PI) * 198.0
		draw_circle(Vector2(sun_x, sun_y), 68.0, alpha(Color("#f0c98e"), 0.10 + light * 0.05))
		draw_circle(Vector2(sun_x, sun_y), 43.0, Color("#f0c98e").lerp(Color("#d79a79"), 1.0 - light))
	else:
		var moon_progress := clampf((phase - 0.64) / 0.36, 0.0, 1.0)
		var moon_x := lerpf(1360.0, -80.0, moon_progress)
		var moon_y := 270.0 - sin(moon_progress * PI) * 142.0
		draw_circle(Vector2(moon_x, moon_y), 33.0, alpha(Color("#cbd9dc"), 0.10))
		draw_circle(Vector2(moon_x, moon_y), 22.0, Color("#cbd9dc"))
		draw_circle(Vector2(moon_x + 7.0, moon_y - 4.0), 19.0, Color("#1c2b43"))
		var star_alpha := 1.0 - light
		for i in range(28):
			var star_x := float((i * 197 + 53) % 1260) + 10.0
			var star_y := float((i * 83 + 29) % 330) + 18.0
			draw_circle(Vector2(star_x, star_y), 0.7 if i % 3 else 1.1, alpha(Color("#d8e2dd"), star_alpha * 0.68))
	if environment_atlas != null:
		var cloud_modulate := Color("#7d899d").lerp(Color.WHITE, light)
		draw_texture_rect_region(environment_atlas, Rect2(65.0, 126.0, 360.0, 126.0), ATLAS_CLOUD, cloud_modulate * Color(1.0, 1.0, 1.0, 0.90))
		draw_texture_rect_region(environment_atlas, Rect2(510.0, 90.0, 250.0, 88.0), ATLAS_CLOUD, cloud_modulate * Color(1.0, 1.0, 1.0, 0.72))
		draw_texture_rect_region(environment_atlas, Rect2(875.0, 142.0, 330.0, 116.0), ATLAS_CLOUD, cloud_modulate * Color(1.0, 1.0, 1.0, 0.82))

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
	last_rendered_chunks = 0
	last_rendered_faces = 0
	for by in range(by0, by1 + 1):
		for bx in range(bx0, bx1 + 1):
			var chunk_id := by * BUCKET_COLS + bx
			var mesh: ArrayMesh = render_chunk_meshes[chunk_id]
			if mesh == null:
				continue
			var origin := Vector2(float(bx) * BUCKET_SIZE, float(by) * BUCKET_SIZE)
			draw_mesh(mesh, null, Transform2D(0.0, origin))
			last_rendered_chunks += 1
			last_rendered_faces += render_chunk_faces[chunk_id].size()
	# Revealed resources are sparse, so iterate their compact list rather than
	# revisiting every collision bucket on every rendered frame.
	for face_id in revealed_face_ids:
		var face: Dictionary = faces[face_id]
		if face["mined"]:
			continue
		var center: Vector2 = face["center"]
		if center.x < camera.x - 12.0 or center.x > camera.x + VIEW.x + 12.0:
			continue
		if center.y < camera.y - 12.0 or center.y > camera.y + VIEW.y + 12.0:
			continue
		if face["resource"] == "ore":
			var variant := String(face["resource_variant"])
			var mineral_color: Color = MINERAL_COLORS.get(variant, Color("#888477"))
			draw_line(center + Vector2(-3.0, 1.0), center + Vector2(3.0, -1.0), alpha(mineral_color, 0.42), 1.1)
			draw_circle(center, 1.0, alpha(mineral_color.lightened(0.2), 0.48))
		elif face["resource"] == "oil":
			draw_line(center + Vector2(-2.5, 0.5), center + Vector2(2.5, -0.5), alpha(Color("#282735"), 0.44), 1.0)
	if selected_point >= 0 and selected_point < points.size() and point_alive[selected_point] != 0:
		draw_arc(points[selected_point], 7.0, 0.0, TAU, 24, Color("#f3d9a0"), 1.1)

func draw_turf_run(top_points: PackedVector2Array, bottom_points: PackedVector2Array) -> void:
	if top_points.size() < 2 or bottom_points.size() != top_points.size():
		return
	var turf_polygon := PackedVector2Array()
	for p in top_points:
		turf_polygon.append(p)
	for i in range(bottom_points.size() - 1, -1, -1):
		turf_polygon.append(bottom_points[i])
	draw_colored_polygon(turf_polygon, Color("#354c37"))
	var shadow_edge := PackedVector2Array()
	for p in top_points:
		shadow_edge.append(p + Vector2(0.0, 1.7))
	draw_polyline(shadow_edge, Color("#26382d"), 1.2)
	draw_polyline(top_points, Color("#8da35d"), 1.25)
	var moss_line := PackedVector2Array()
	for i in range(top_points.size()):
		if i % 3 == 0:
			moss_line.append(top_points[i] + Vector2(0.0, 2.1))
	if moss_line.size() > 1:
		draw_polyline(moss_line, alpha(Color("#b0b875"), 0.38), 0.65)

func draw_surface() -> void:
	var first := clampi(int(floor((camera.x - 24.0) / SURFACE_STEP)), 0, surface.size() - 2)
	var last := clampi(int(ceil((camera.x + VIEW.x + 24.0) / SURFACE_STEP)), first + 1, surface.size() - 1)
	var turf_top := PackedVector2Array()
	var turf_bottom := PackedVector2Array()
	for i in range(first, last + 1):
		var mid_x := (surface[i].x + surface[min(i + 1, last)].x) * 0.5
		var connected: bool = i < last and point_links[i].has(i + 1) and surface_supported(mid_x)
		if connected:
			var a: Vector2 = surface[i]
			var b: Vector2 = surface[i + 1]
			if turf_top.is_empty():
				turf_top.append(a + Vector2(0.0, -0.8))
				turf_bottom.append(a + Vector2(0.0, TURF_BAND_HEIGHT))
			turf_top.append(b + Vector2(0.0, -0.8))
			turf_bottom.append(b + Vector2(0.0, TURF_BAND_HEIGHT))
		else:
			draw_turf_run(turf_top, turf_bottom)
			turf_top = PackedVector2Array()
			turf_bottom = PackedVector2Array()
	draw_turf_run(turf_top, turf_bottom)

	if environment_atlas == null:
		for i in range(first, last + 1):
			if i < grass_blades_by_point.size() and surface_supported(surface[i].x):
				for blade in grass_blades_by_point[i]:
					draw_grass_blade(blade)
		return

	# Draw the atlas roots and both trunk variants only while the root still has soil.
	for tree in trees:
		var p: Vector2 = tree["pos"]
		if p.x < camera.x - 130.0 or p.x > camera.x + VIEW.x + 130.0:
			continue
		if not tree_is_grounded(tree):
			continue
		var scale: float = float(tree["scale"])
		var trunk_variant := int(tree["trunk_variant"])
		var root_region: Rect2 = ATLAS_ROOTS_A if trunk_variant == 0 else ATLAS_ROOTS_B
		var trunk_region: Rect2 = ATLAS_TRUNK_A if trunk_variant == 0 else ATLAS_TRUNK_B
		var root_rect := Rect2(p.x - 20.0 * scale, p.y - 0.5, 40.0 * scale, 29.0 * scale)
		var trunk_rect := Rect2(p.x - 18.0 * scale, p.y - 82.0 * scale, 36.0 * scale, 83.0 * scale)
		var crown_rect := Rect2(p.x - 59.0 * scale, p.y - 124.0 * scale, 118.0 * scale, 76.0 * scale)
		draw_texture_rect_region(environment_atlas, root_rect, root_region, Color("#b49b7c"))
		draw_texture_rect_region(environment_atlas, trunk_rect, trunk_region)
		draw_texture_rect_region(environment_atlas, crown_rect, ATLAS_CROWN)

	# Back and front grass sprites are paired with slight offset and scale variation.
	for patch in grass_patches:
		var p: Vector2 = patch["pos"]
		if p.x < camera.x - 65.0 or p.x > camera.x + VIEW.x + 65.0:
			continue
		if not surface_supported(p.x):
			continue
		var scale: float = float(patch["scale"])
		var shift := 2.5 if int(patch["variant"]) == 0 else -2.5
		var back_rect := Rect2(p.x - 22.0 * scale, p.y - 14.0 * scale, 44.0 * scale, 25.0 * scale)
		var front_rect := Rect2(p.x - 18.0 * scale + shift, p.y - 18.0 * scale, 36.0 * scale, 22.0 * scale)
		draw_texture_rect_region(environment_atlas, back_rect, ATLAS_GRASS_BACK)
		if bool(patch["roots"]):
			var root_region: Rect2 = ATLAS_ROOTS_A if int(patch["variant"]) == 0 else ATLAS_ROOTS_B
			var root_rect := Rect2(p.x - 8.0 * scale, p.y + 1.0, 16.0 * scale, 18.0 * scale)
			draw_texture_rect_region(environment_atlas, root_rect, root_region, Color("#b6a48c"))
		draw_texture_rect_region(environment_atlas, front_rect, ATLAS_GRASS_FRONT)

func mined_face_color(face: Dictionary) -> Color:
	var depth := clampf(float(face["depth"]) / 3100.0, 0.0, 1.0)
	var base := Color("#687276").lerp(Color("#343f44"), depth * 0.78)
	var variation := float(int(face["id"]) % 7) * 0.006
	return Color(base.r + variation, base.g + variation, base.b + variation * 1.08, 1.0)


func surface_supported(world_x: float) -> bool:
	if surface.is_empty() or point_faces.is_empty():
		return false
	var x := clampf(world_x, 0.0, WORLD_W)
	var surface_id := clampi(int(round(x / SURFACE_STEP)), 0, surface.size() - 1)
	var local_surface_y := surface_y(x)
	for face_id in point_faces[surface_id]:
		var face: Dictionary = faces[face_id]
		if not face["mined"] and float(face["center"].y) >= local_surface_y - 5.0:
			return true
	return false

func tree_is_grounded(tree: Dictionary) -> bool:
	# Trees keep their original root anchor even when the soil faces beneath
	# them are excavated. The trunk and roots remain visible as part of the world.
	var p: Vector2 = tree["pos"]
	return absf(p.y - surface_y(p.x)) <= 10.0

func draw_grass_blade(blade: Dictionary) -> void:
	var root: Vector2 = blade["pos"]
	var height: float = float(blade["height"])
	var lean: float = float(blade["lean"])
	var tone: float = float(blade["tone"])
	var width: float = float(blade.get("width", 1.0))
	var tip := root + Vector2(lean, -height)
	var middle := root.lerp(tip, 0.62) + Vector2(lean * 0.12, -0.3)
	var base_left := root + Vector2(-width, 0.2)
	var base_right := root + Vector2(width, 0.2)
	var mid_left := middle + Vector2(-width * 0.54, 0.0)
	var mid_right := middle + Vector2(width * 0.54, 0.0)
	var dark := Color("#31533a").lerp(Color("#526e3e"), tone * 0.34)
	var light := Color("#83a65a").lerp(Color("#bac27a"), tone * 0.26)
	draw_colored_polygon(PackedVector2Array([base_left, mid_left, tip, mid_right, base_right]), dark)
	draw_line(root + Vector2(0.0, -0.2), middle + Vector2(0.0, -0.15), alpha(light, 0.68), 0.65)
	draw_line(middle + Vector2(0.0, -0.15), tip, alpha(light, 0.44), 0.45)


func draw_leaf_mass(center: Vector2, rx: float, ry: float, dark: Color, mid: Color, light: Color, seed: int) -> void:
	var silhouette := PackedVector2Array()
	var phase := float(posmod(seed, 997)) * 0.037
	for i in range(22):
		var angle := TAU * float(i) / 22.0
		var wobble := 1.0 + 0.11 * sin(angle * 3.0 + phase) + 0.055 * cos(angle * 7.0 - phase * 0.7)
		silhouette.append(center + Vector2(cos(angle) * rx * wobble, sin(angle) * ry * wobble))
	draw_colored_polygon(silhouette, dark)
	draw_polyline(PackedVector2Array([silhouette[0], silhouette[1], silhouette[2], silhouette[3], silhouette[4], silhouette[5], silhouette[6], silhouette[7], silhouette[8], silhouette[9], silhouette[10], silhouette[11], silhouette[12], silhouette[13], silhouette[14], silhouette[15], silhouette[16], silhouette[17], silhouette[18], silhouette[19], silhouette[20], silhouette[21], silhouette[0]]), alpha(dark.lightened(0.42), 0.55), 0.8)
	for i in range(8):
		var angle := phase + float(i) * 2.399963
		var axis := Vector2(cos(angle), sin(angle))
		var leaf_center := center + Vector2(axis.x * rx * 0.48, axis.y * ry * 0.48)
		var length := 3.8 + float((seed + i * 13) % 5) * 0.55
		var side := Vector2(-axis.y, axis.x) * length * 0.30
		var tip := leaf_center + axis * length
		var leaf_color := mid if i % 3 != 0 else light
		draw_colored_polygon(PackedVector2Array([
			leaf_center - side, leaf_center + side, tip
		]), leaf_color)
		draw_line(leaf_center, tip, alpha(Color("#d0d39a"), 0.36), 0.45)


func draw_cloud_mass(center: Vector2, width: float, height: float, seed: int) -> void:
	var phase := float(seed) * 0.41
	var shadow := PackedVector2Array()
	var cloud := PackedVector2Array()
	for i in range(24):
		var angle := TAU * float(i) / 24.0
		var wobble := 1.0 + 0.10 * sin(angle * 3.0 + phase) + 0.045 * cos(angle * 7.0 - phase)
		var p := Vector2(cos(angle) * width * 0.5 * wobble, sin(angle) * height * 0.5 * wobble)
		cloud.append(center + p)
		shadow.append(center + p + Vector2(2.0, 8.0))
	draw_colored_polygon(shadow, alpha(Color("#35434a"), 0.22))
	draw_colored_polygon(cloud, alpha(Color("#d9d4c5"), 0.12))
	draw_polyline(cloud, alpha(Color("#f0e5ce"), 0.24), 1.1)
	for i in range(6):
		var x := center.x - width * 0.34 + float(i) * width * 0.13
		var y := center.y + sin(float(i) * 1.7 + phase) * height * 0.15
		draw_line(Vector2(x, y), Vector2(x + width * 0.07, y - 2.0), alpha(Color("#f0e5ce"), 0.14), 0.7)



func fog_cell_id(col: int, row: int) -> int:
	return row * FOG_COLS + col


func prepare_fog_texture() -> void:
	# A single seamless fog-of-war texture covers the whole underground. Its
	# warped multi-octave noise creates broad cloud banks with soft contours.
	fog_revealed.resize(FOG_COLS * FOG_ROWS)
	fog_revealed.fill(0)
	fog_base_alpha.resize(FOG_COLS * FOG_ROWS)
	fog_base_alpha.fill(0)
	fog_image = Image.create(FOG_COLS, FOG_ROWS, false, Image.FORMAT_RGBA8)
	var broad_noise := FastNoiseLite.new()
	broad_noise.seed = seed_value ^ 0x31A5
	broad_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	broad_noise.frequency = 0.0038
	broad_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	broad_noise.fractal_octaves = 4
	broad_noise.fractal_gain = 0.52
	var detail_noise := FastNoiseLite.new()
	detail_noise.seed = seed_value ^ 0x5C27
	detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detail_noise.frequency = 0.011
	detail_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	detail_noise.fractal_octaves = 2
	detail_noise.fractal_gain = 0.48
	for y in range(FOG_ROWS):
		var world_y := (float(y) + 0.5) * FOG_PIXEL_WORLD
		for x in range(FOG_COLS):
			var world_x := (float(x) + 0.5) * FOG_PIXEL_WORLD
			var id := fog_cell_id(x, y)
			if world_y < surface_y(world_x) + 3.0:
				fog_image.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				continue
			var warp_x := detail_noise.get_noise_2d(world_x + 1900.0, world_y - 700.0) * 62.0
			var warp_y := detail_noise.get_noise_2d(world_x - 440.0, world_y + 2300.0) * 48.0
			var broad := broad_noise.get_noise_2d(world_x + warp_x, world_y + warp_y)
			var detail := detail_noise.get_noise_2d(world_x + 8700.0, world_y - 4100.0)
			var cloud_field := broad * 0.82 + detail * 0.18
			var cloud_density := smooth_curve(clampf((cloud_field + 0.58) / 1.12, 0.0, 1.0))
			var fog_alpha := 0.58 + cloud_density * 0.36
			var alpha_byte := int(round(fog_alpha * 255.0))
			fog_base_alpha[id] = alpha_byte
			fog_image.set_pixel(x, y, Color(0.68, 0.77, 0.84, float(alpha_byte) / 255.0))
	fog_texture = ImageTexture.create_from_image(fog_image)


func restore_fog_texture() -> void:
	if fog_image == null or fog_base_alpha.size() != FOG_COLS * FOG_ROWS:
		return
	for id in range(fog_revealed.size()):
		var base_alpha: int = fog_base_alpha[id]
		var reveal: int = fog_revealed[id]
		if base_alpha <= 0 or reveal <= 0:
			continue
		var remaining := float(base_alpha) * (1.0 - float(reveal) / 255.0)
		var x := id % FOG_COLS
		var y := int(id / FOG_COLS)
		fog_image.set_pixel(x, y, Color(0.68, 0.77, 0.84, remaining / 255.0))
	if fog_texture != null:
		fog_texture.update(fog_image)


func update_fog_reveal() -> bool:
	if fog_texture == null or fog_revealed.size() != FOG_COLS * FOG_ROWS:
		return false
	var min_col := clampi(int(floor((player.x - FOG_REVEAL_RADIUS - FOG_REVEAL_FEATHER) / FOG_PIXEL_WORLD)), 0, FOG_COLS - 1)
	var max_col := clampi(int(ceil((player.x + FOG_REVEAL_RADIUS + FOG_REVEAL_FEATHER) / FOG_PIXEL_WORLD)), 0, FOG_COLS - 1)
	var min_row := clampi(int(floor((player.y - FOG_REVEAL_RADIUS - FOG_REVEAL_FEATHER) / FOG_PIXEL_WORLD)), 0, FOG_ROWS - 1)
	var max_row := clampi(int(ceil((player.y + FOG_REVEAL_RADIUS + FOG_REVEAL_FEATHER) / FOG_PIXEL_WORLD)), 0, FOG_ROWS - 1)
	var inner_radius := FOG_REVEAL_RADIUS - FOG_REVEAL_FEATHER
	var outer_radius := FOG_REVEAL_RADIUS + FOG_REVEAL_FEATHER
	var changed := false
	for row in range(min_row, max_row + 1):
		var world_y := (float(row) + 0.5) * FOG_PIXEL_WORLD
		for col in range(min_col, max_col + 1):
			var id := fog_cell_id(col, row)
			if fog_base_alpha[id] == 0:
				continue
			var world_x := (float(col) + 0.5) * FOG_PIXEL_WORLD
			var distance := Vector2(world_x, world_y).distance_to(player)
			# Warp the reveal edge with slow world-scale contours, so it is not
			# a mathematically perfect circle around the explorer.
			var edge_warp := sin(world_x * 0.018 + float(seed_value % 997) * 0.01) * 17.0
			edge_warp += cos(world_y * 0.021 - float(seed_value % 619) * 0.013) * 13.0
			edge_warp += sin((world_x + world_y) * 0.010) * 9.0
			distance += edge_warp
			if distance >= outer_radius:
				continue
			var reveal_amount := 1.0 - smooth_curve(clampf((distance - inner_radius) / maxf(1.0, outer_radius - inner_radius), 0.0, 1.0))
			var reveal_byte := int(round(reveal_amount * 255.0))
			if reveal_byte <= int(fog_revealed[id]):
				continue
			fog_revealed[id] = reveal_byte
			var remaining := float(fog_base_alpha[id]) * (1.0 - float(reveal_byte) / 255.0)
			fog_image.set_pixel(col, row, Color(0.68, 0.77, 0.84, remaining / 255.0))
			changed = true
	if changed:
		fog_texture.update(fog_image)
	return changed


func draw_fog_of_war() -> void:
	if fog_texture == null:
		return
	draw_texture_rect(fog_texture, Rect2(0.0, 0.0, WORLD_W, WORLD_BOTTOM), false, Color.WHITE)


func save_fog_discovery() -> void:
	var cfg := ConfigFile.new()
	var load_error := cfg.load(SAVE_PATH)
	if load_error != OK:
		fog_autosave_timer = 0.0
		return
	cfg.set_value("world", "revealed_fog_cells", fog_revealed)
	if cfg.save(SAVE_PATH) == OK:
		fog_discovery_dirty = false
		fog_autosave_timer = 0.0


func draw_cave_lantern() -> void:
	if player.y <= surface_y(player.x) + 52.0:
		return
	var light_center := player + Vector2(0.0, -8.0)
	# Layered low-opacity circles approximate a soft lantern falloff on cave walls.
	draw_circle(light_center, 176.0, Color(0.67, 0.66, 0.52, 0.025))
	draw_circle(light_center, 132.0, Color(0.73, 0.72, 0.59, 0.030))
	draw_circle(light_center, 88.0, Color(0.80, 0.78, 0.65, 0.035))
	draw_circle(light_center, 46.0, Color(0.87, 0.83, 0.68, 0.045))
	draw_circle(light_center + aim_direction * 8.0, 9.0, Color(0.91, 0.86, 0.70, 0.035))


func draw_underground_backdrop() -> void:
	if surface.size() < 2:
		return
	var first := clampi(int(floor((camera.x - 24.0) / SURFACE_STEP)), 0, surface.size() - 2)
	var last := clampi(int(ceil((camera.x + VIEW.x + 24.0) / SURFACE_STEP)), first + 1, surface.size() - 1)
	var cave := PackedVector2Array()
	for i in range(first, last + 1):
		cave.append(surface[i])
	cave.append(Vector2(surface[last].x, WORLD_BOTTOM))
	cave.append(Vector2(surface[first].x, WORLD_BOTTOM))
	draw_colored_polygon(cave, Color("#253136"))
	for layer in range(1, 9):
		var seam := PackedVector2Array()
		for i in range(first, last + 1, 8):
			var x := surface[i].x
			var depth := 40.0 + float(layer) * 92.0
			var wave := sin(x * 0.006 + float(layer) * 1.31) * 4.0 + sin(x * 0.018 - float(layer)) * 1.7
			seam.append(Vector2(x, surface[i].y + depth + wave))
		if seam.size() > 1:
			var seam_color := Color("#637074") if layer % 3 == 0 else Color("#141f24")
			draw_polyline(seam, alpha(seam_color, 0.13), 0.75 if layer % 3 == 0 else 0.5)

func draw_towns(animate_people: bool = true) -> void:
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
			draw_set_transform(house_pos - camera, angle, Vector2.ONE)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-27.0, -1.0), Vector2(27.0, -1.0), Vector2(22.0, 4.0), Vector2(-22.0, 4.0)
			]), alpha(Color("#1b2722"), 0.25))
			draw_polygon(PackedVector2Array([
				Vector2(-21.0, -34.0), Vector2(21.0, -34.0), Vector2(19.0, 0.0), Vector2(-19.0, 0.0)
			]), PackedColorArray([wall.lightened(0.10), wall, wall.darkened(0.22), wall.darkened(0.08)]))
			draw_line(Vector2(-19.0, -31.0), Vector2(-19.0, -2.0), Color("#604637"), 2.0)
			draw_line(Vector2(19.0, -31.0), Vector2(19.0, -2.0), Color("#604637"), 2.0)
			for board_y in [-25.0, -18.0, -11.0, -4.0]:
				draw_line(Vector2(-17.0, board_y), Vector2(17.0, board_y), alpha(Color("#6d4d39"), 0.42), 0.8)
			draw_polygon(PackedVector2Array([
				Vector2(-26.0, -32.0), Vector2(0.0, -53.0), Vector2(26.0, -32.0),
				Vector2(20.0, -28.0), Vector2(0.0, -45.0), Vector2(-20.0, -28.0)
			]), PackedColorArray([roof.lightened(0.18), roof.lightened(0.04), roof.darkened(0.24), roof.darkened(0.12), roof, roof.darkened(0.08)]))
			draw_line(Vector2(-24.0, -32.0), Vector2(0.0, -53.0), alpha(Color("#c49a77"), 0.60), 1.3)
			draw_line(Vector2(0.0, -53.0), Vector2(24.0, -32.0), alpha(Color("#261f20"), 0.62), 1.3)
			for shingle in range(4):
				var sy := -43.0 + float(shingle) * 3.6
				draw_line(Vector2(-16.0 + float(shingle) * 4.0, sy), Vector2(16.0 - float(shingle) * 4.0, sy + 1.0), alpha(Color("#d2ab81"), 0.25), 0.7)
			draw_rect(Rect2(-14.0, -26.0, 7.0, 9.0), Color("#5f5547"))
			draw_rect(Rect2(-13.0, -25.0, 5.0, 7.0), Color("#dfbd83"))
			draw_line(Vector2(-10.5, -25.0), Vector2(-10.5, -18.0), Color("#75563f"), 0.7)
			draw_line(Vector2(-13.0, -21.5), Vector2(-8.0, -21.5), Color("#75563f"), 0.7)
			draw_rect(Rect2(7.0, -26.0, 7.0, 9.0), Color("#5f5547"))
			draw_rect(Rect2(8.0, -25.0, 5.0, 7.0), Color("#9ab6b0"))
			draw_rect(Rect2(-3.5, -19.0, 8.0, 19.0), Color("#5d4435"))
			draw_rect(Rect2(-2.0, -17.5, 5.0, 16.0), Color("#876247"))
			draw_circle(Vector2(1.7, -9.0), 0.8, Color("#d9b778"))
			draw_rect(Rect2(12.0, -54.0, 6.0, 13.0), Color("#755247"))
			draw_rect(Rect2(11.0, -55.0, 8.0, 2.5), Color("#9a6b55"))
			draw_line(Vector2(-22.0, -1.0), Vector2(22.0, -1.0), Color("#5e493a"), 2.1)
			draw_set_transform(-camera, 0.0, Vector2.ONE)
		for person in town["people"]:
			var x := clampf(base.x + float(person["offset"].x), 12.0, WORLD_W - 12.0)
			var p := Vector2(x, surface_y(x))
			var bob := sin(anim * 2.2 + float(person["phase"])) * 0.8 if animate_people else 0.0
			var tone := float(person["coat"])
			var coat := Color("#526a68").lerp(Color("#987353"), tone)
			var slope := surface_angle(x)
			draw_set_transform(p - camera, slope, Vector2.ONE)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-4.0, -14.0 + bob), Vector2(4.0, -14.0 + bob),
				Vector2(4.8, -3.0 + bob), Vector2(-4.8, -3.0 + bob)
			]), coat)
			draw_circle(Vector2(0.0, -19.0 + bob), 3.7, Color("#e0c29f"))
			draw_arc(Vector2(0.0, -20.0 + bob), 3.8, PI, TAU, 12, Color("#59483b"), 1.2)
			draw_line(Vector2(-2.0, -6.0 + bob), Vector2(-3.5, -0.5), Color("#433c34"), 1.4)
			draw_line(Vector2(2.0, -6.0 + bob), Vector2(3.5, -0.5), Color("#433c34"), 1.4)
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


func draw_player() -> void:
	# Feet are anchored to the collision body. Only limbs and the torso animate; the
	# character never bobs upward or casts a detached oval shadow.
	var stride := sin(walk_phase) * 3.8 * walk_weight
	var lift := maxf(0.0, cos(walk_phase)) * 2.1 * walk_weight
	var breath := sin(anim * 1.35) * 0.12
	var body_sway := sin(walk_phase * 2.0) * 0.35 * walk_weight
	var facing_dir := 1.0 if facing >= 0.0 else -1.0
	var in_air_pose := not grounded and absf(velocity.y) > 35.0
	if in_air_pose:
		stride = 0.0
		lift = 0.0
	if move_target != NO_TARGET:
		draw_arc(Vector2(move_target, surface_y(move_target) - 6.0), 6.0, 0.0, TAU, 20, Color("#e2ca91"), 1.0)
	var torso_offset := Vector2(body_sway, breath)
	var hip := player + Vector2(0.0, 1.0) + torso_offset
	var knee_bend := absf(sin(walk_phase)) * 1.1 * walk_weight
	var back_knee := hip + Vector2(-3.0 - stride * 0.45, 7.0 - lift * 0.4 - knee_bend)
	var front_knee := hip + Vector2(3.0 + stride * 0.45, 7.0 - lift - knee_bend * 0.35)
	var back_foot := player + Vector2(-5.0 - stride, 16.0)
	var front_foot := player + Vector2(5.0 + stride, 16.0 - lift)
	if in_air_pose:
		var air_weight := clampf(absf(velocity.y) / 520.0, 0.25, 1.0)
		back_knee = player + Vector2(-4.0, 5.0 - air_weight * 1.8)
		front_knee = player + Vector2(4.0, 3.0 + air_weight * 1.5)
		back_foot = player + Vector2(-8.0, 12.0 - air_weight * 2.0)
		front_foot = player + Vector2(8.0, 13.0 - air_weight * 1.4)
	# Rear leg, wrapped trousers and boot.
	draw_line(hip + Vector2(-2.0, 0.0), back_knee, Color("#35454a"), 3.0)
	draw_line(back_knee, back_foot, Color("#53605a"), 2.6)
	draw_line(back_foot, back_foot + Vector2(3.0 * facing_dir, 0.8), Color("#202b30"), 3.0)
	# Front leg.
	draw_line(hip + Vector2(2.0, 0.0), front_knee, Color("#52665e"), 3.0)
	draw_line(front_knee, front_foot, Color("#71816b"), 2.6)
	draw_line(front_foot, front_foot + Vector2(3.5 * facing_dir, 0.5), Color("#202b30"), 3.1)
	# Backpack and bedroll.
	var pack := player + Vector2(-5.5 * facing_dir, -10.0) + torso_offset
	draw_colored_polygon(PackedVector2Array([
		pack + Vector2(-2.6, -1.0), pack + Vector2(2.7, -2.0),
		pack + Vector2(3.4, 6.5), pack + Vector2(-2.3, 7.0)
	]), Color("#70523b"))
	draw_line(pack + Vector2(-1.4, 1.0), pack + Vector2(0.0, 5.5), Color("#c09a62"), 1.0)
	draw_line(pack + Vector2(2.0, 0.0), pack + Vector2(3.0, 5.0), Color("#392f2a"), 0.8)
	# Coat silhouette with a readable waist and split hem.
	var chest := player + Vector2(0.0, -8.0) + torso_offset
	draw_colored_polygon(PackedVector2Array([
		chest + Vector2(-4.6, -3.0), chest + Vector2(-2.2, -5.0),
		chest + Vector2(2.8, -4.8), chest + Vector2(4.4, -1.0),
		chest + Vector2(4.0, 8.2), chest + Vector2(1.0, 10.0),
		chest + Vector2(-4.2, 8.4), chest + Vector2(-5.0, 1.0)
	]), Color("#405e5c"))
	draw_colored_polygon(PackedVector2Array([
		chest + Vector2(-3.0, 4.0), chest + Vector2(0.0, 5.0),
		chest + Vector2(1.0, 10.0), chest + Vector2(-4.0, 8.0)
	]), Color("#293f42"))
	draw_line(chest + Vector2(-2.5, -2.0), chest + Vector2(-1.8, 6.0), Color("#91a28a"), 0.85)
	draw_line(chest + Vector2(3.0, -1.0), chest + Vector2(3.1, 5.0), Color("#263d40"), 0.85)
	draw_line(chest + Vector2(-4.0, 5.5), chest + Vector2(4.0, 5.5), Color("#b38a58"), 1.0)
	draw_rect(Rect2(chest + Vector2(-0.8, 4.4), Vector2(1.7, 2.0)), Color("#e0c58a"))
	# Back arm counter-swings while walking.
	var arm_swing := stride * 0.72
	var back_shoulder := chest + Vector2(-3.0 * facing_dir, -1.0)
	var back_hand := back_shoulder + Vector2(-2.0 * facing_dir + arm_swing, 8.0)
	if in_air_pose:
		back_hand = back_shoulder + Vector2(-4.0 * facing_dir, -4.5)
	draw_line(back_shoulder, (back_shoulder + back_hand) * 0.5 + Vector2(-1.0, 3.0), Color("#384e4c"), 2.8)
	draw_line((back_shoulder + back_hand) * 0.5 + Vector2(-1.0, 3.0), back_hand, Color("#b38e70"), 2.0)
	# Front arm holds the pick. The pick swings on a separate short action animation.
	var shoulder := chest + Vector2(3.2 * facing_dir, -1.0)
	var hand := shoulder + Vector2(3.0 * facing_dir + arm_swing * 0.55, 6.5)
	if in_air_pose:
		hand = shoulder + Vector2(4.0 * facing_dir, -5.0)
	if dig_timer > 0.0:
		var swing_t := 1.0 - dig_timer / 0.32
		hand = shoulder + Vector2((5.0 - swing_t * 8.0) * facing_dir, 3.0 + sin(swing_t * PI) * 2.0)
	draw_line(shoulder, (shoulder + hand) * 0.5 + Vector2(1.0 * facing_dir, 2.6), Color("#58766d"), 2.8)
	draw_line((shoulder + hand) * 0.5 + Vector2(1.0 * facing_dir, 2.6), hand, Color("#c39a78"), 2.0)
	# Head, hood, face and the illuminated visor.
	var head := player + Vector2(0.0, -16.0) + torso_offset
	draw_circle(head, 4.25, Color("#c49c7a"))
	draw_colored_polygon(PackedVector2Array([
		head + Vector2(-5.2, 0.0), head + Vector2(-4.0, -4.6),
		head + Vector2(-1.8, -7.1), head + Vector2(3.0, -6.0),
		head + Vector2(5.1, -1.5), head + Vector2(2.5, -2.3),
		head + Vector2(-2.5, -2.2)
	]), Color("#829879"))
	draw_arc(head + Vector2(0.0, -0.2), 4.55, PI, TAU, 18, Color("#263a3c"), 1.55)
	draw_line(head + Vector2(2.1 * facing_dir, 0.1), head + Vector2(4.1 * facing_dir, 0.2), Color("#8ce6d6"), 1.35)
	draw_circle(head + Vector2(3.0 * facing_dir, 0.2), 0.9, Color("#c6f3dd"))
	# Pick head and haft, visible at the end of the digging motion.
	var pick_end := hand + Vector2(3.2 * facing_dir, -5.0)
	draw_line(hand, pick_end, Color("#8b6749"), 1.7)
	draw_line(pick_end + Vector2(-3.0, 1.2), pick_end + Vector2(3.0, -1.2), Color("#b9c3bd"), 2.0)
	draw_line(pick_end + Vector2(-2.0, 1.2), pick_end + Vector2(2.0, -0.4), Color("#e0d9c2"), 0.8)

func draw_ui_text(position: Vector2, value: String, font_size: int, width: float = -1.0, alignment: int = HORIZONTAL_ALIGNMENT_LEFT, color: Color = Color.WHITE) -> void:
	var font := ThemeDB.fallback_font
	var outline_size := 3 if font_size >= 12 else 2
	draw_string_outline(font, position, value, alignment, width, font_size, outline_size, Color("#050609", 1.0))
	draw_string(font, position, value, alignment, width, font_size, Color.WHITE)


func draw_hud() -> void:
	var edge := Color("#34465c")
	var white := Color("#ffffff")
	var soft_white := Color("#f3f6fa")
	var muted_white := Color("#dce5ed")
	# No filled HUD slabs: the game world remains visible behind every label.

	# Brand mark.
	draw_colored_polygon(PackedVector2Array([Vector2(28, 17), Vector2(38, 11), Vector2(48, 17), Vector2(48, 31), Vector2(38, 37), Vector2(28, 31)]), Color("#395b57"))
	draw_line(Vector2(32, 24), Vector2(38, 15), Color("#d3bd85"), 1.3)
	draw_line(Vector2(38, 15), Vector2(44, 25), Color("#d3bd85"), 1.3)
	draw_line(Vector2(44, 25), Vector2(38, 32), Color("#d3bd85"), 1.3)
	draw_ui_text(Vector2(58, 31), "TERAVEN", 21, -1, HORIZONTAL_ALIGNMENT_LEFT, white)
	draw_ui_text(Vector2(59, 52), "ПОЛЕВОЙ ЖУРНАЛ  /  01", 9, -1, HORIZONTAL_ALIGNMENT_LEFT, soft_white)
	draw_line(Vector2(224, 13), Vector2(224, 68), alpha(edge, 0.55), 1.0)
	draw_ui_text(Vector2(246, 28), "ДЕНЬ %02d" % day, 14, -1, HORIZONTAL_ALIGNMENT_LEFT, white)
	draw_ui_text(Vector2(246, 51), "ГЛУБИНА  %.0f м" % deepest, 11, -1, HORIZONTAL_ALIGNMENT_LEFT, muted_white)
	# Resource counters.
	draw_line(Vector2(390, 13), Vector2(390, 68), alpha(edge, 0.55), 1.0)
	draw_circle(Vector2(414, 26), 4.0, Color("#c78d61"))
	draw_ui_text(Vector2(427, 30), "РУДА  %02d" % ore, 13, 86, HORIZONTAL_ALIGNMENT_LEFT, white)
	draw_circle(Vector2(526, 26), 4.0, Color("#9b9db6"))
	draw_ui_text(Vector2(539, 30), "НЕФТЬ  %02d" % oil, 13, 94, HORIZONTAL_ALIGNMENT_LEFT, white)
	draw_circle(Vector2(653, 26), 4.0, Color("#83d8c8"))
	draw_ui_text(Vector2(666, 30), "РЕЛИКТЫ  %d/8" % relics, 13, 112, HORIZONTAL_ALIGNMENT_LEFT, white)
	draw_ui_text(Vector2(427, 54), "КРЕДИТЫ  %d" % credits, 11, 110, HORIZONTAL_ALIGNMENT_LEFT, white)
	draw_ui_text(Vector2(566, 54), "БУР  %d" % drill_level, 11, 75, HORIZONTAL_ALIGNMENT_LEFT, muted_white)
	draw_ui_text(Vector2(666, 54), "ВЕРШИНЫ  %d" % points.size(), 11, 120, HORIZONTAL_ALIGNMENT_LEFT, muted_white)
	button_draw(Rect2(890, 12, 110, 56), "СОХРАНИТЬ", Color("#b8c8d7"))
	button_draw(Rect2(1010, 12, 130, 56), "НОВАЯ ДОЛИНА", Color("#b8c8d7"))
	button_draw(Rect2(1150, 12, 120, 56), "ЭКРАН  F11", Color("#b8c8d7"))
	# Compact expedition footer with no opaque panel.

	var contract_text := "ЗАДАНИЕ  /  СДАТЬ %d ЕД. %s  ·  НАГРАДА %d" % [
		contract_goal, "РУДЫ" if contract_type == "ore" else "НЕФТИ", contract_reward
	]
	draw_ui_text(Vector2(30, 660), contract_text, 11, 570, HORIZONTAL_ALIGNMENT_LEFT, white)
	draw_rect(Rect2(30, 668, 410, 4), Color("#34465c", 0.60), false, 1.0)
	draw_rect(Rect2(30, 668, 410.0 * clampf(float(contract_progress) / maxf(1.0, float(contract_goal)), 0.0, 1.0), 4), Color("#b5d7cb"))
	draw_ui_text(Vector2(30, 700), notice, 11, 680, HORIZONTAL_ALIGNMENT_LEFT, muted_white)
	draw_ui_text(Vector2(760, 660), "A / D  ДВИЖЕНИЕ     ПРОБЕЛ  ПРЫЖОК     ЛКМ  ДОБЫЧА", 10, 490, HORIZONTAL_ALIGNMENT_LEFT, white)
	draw_ui_text(Vector2(760, 686), "E  ДОБЫЧА   ·   F  СКАН   ·   T  ТОРГ   ·   U  БУР   ·   ESC  ПАУЗА", 9, 490, HORIZONTAL_ALIGNMENT_LEFT, muted_white)
	draw_ui_text(Vector2(1160, 709), VERSION_LABEL, 8, 100, HORIZONTAL_ALIGNMENT_LEFT, muted_white)


func button_draw(rect: Rect2, label: String, color: Color) -> void:
	# Outlined, transparent button: never paints a rectangle over the world.
	draw_rect(rect, Color("#34465c", 0.95), false, 1.4)
	draw_rect(rect.grow(-3.0), Color("#ffffff", 0.34), false, 1.0)
	draw_line(rect.position + Vector2(8.0, 4.0), rect.position + Vector2(rect.size.x - 8.0, 4.0), alpha(color, 0.95), 1.2)
	draw_ui_text(rect.position + Vector2(9.0, rect.size.y * 0.59), label, 10, rect.size.x - 18.0, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)

func draw_title_backdrop() -> void:
	draw_sky()
	draw_set_transform(-camera, 0.0, Vector2.ONE)
	draw_ridges()
	draw_underground_backdrop()
	draw_terrain()
	draw_towns(false)
	draw_surface()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_rect(Rect2(Vector2.ZERO, VIEW), alpha(Color("#07131c"), 0.34))
	draw_rect(Rect2(Vector2.ZERO, VIEW), alpha(Color("#07131c"), 0.18))
	# Cinematic edge shade, all static while the title menu is open.
	draw_rect(Rect2(0.0, 0.0, VIEW.x, 82.0), alpha(Color("#07111a"), 0.16))
	draw_rect(Rect2(0.0, 638.0, VIEW.x, 82.0), alpha(Color("#07111a"), 0.24))

func draw_title() -> void:
	draw_title_backdrop()
	# Transparent menu frame; only its outlines and text sit over the world.
	draw_rect(Rect2(62, 72, 535, 584), Color("#34465c", 0.92), false, 1.6)
	draw_rect(Rect2(72, 82, 4, 564), Color("#d8e6f0"))
	draw_colored_polygon(PackedVector2Array([Vector2(106, 111), Vector2(124, 101), Vector2(142, 111), Vector2(142, 135), Vector2(124, 145), Vector2(106, 135)]), Color("#31534e"))
	draw_line(Vector2(112, 124), Vector2(124, 108), Color("#dcc38d"), 1.8)
	draw_line(Vector2(124, 108), Vector2(136, 128), Color("#dcc38d"), 1.8)
	draw_line(Vector2(136, 128), Vector2(124, 139), Color("#dcc38d"), 1.8)
	draw_ui_text(Vector2(160, 139), "TERAVEN", 46, -1, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	draw_ui_text(Vector2(110, 174), "FIELD NOTES  /  THE WORLD BELOW", 10, 420, HORIZONTAL_ALIGNMENT_LEFT, Color("#f2f6fa"))
	draw_ui_text(Vector2(110, 210), "ТЫ КОПАЕШЬ НЕ В БЛОКИ. ТЫ КОПАЕШЬ В МИР.", 12, 440, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	draw_line(Vector2(110, 232), Vector2(545, 232), alpha(Color("#34465c"), 0.7), 1.0)
	draw_ui_text(Vector2(110, 268), "Создай экспедицию и найди путь в глубину.", 14, 440, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	draw_ui_text(Vector2(115, 294), "SEED МИРА", 11, 110, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	draw_rect(Rect2(225, 276, 305, 32), Color("#34465c", 0.85), false, 1.1)
	var seed_display := seed_input if seed_editing else str(seed_value)
	draw_ui_text(Vector2(238, 298), seed_display, 16, 275, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	if seed_editing:
		var caret_x := seed_caret_x()
		draw_line(Vector2(caret_x, 282), Vector2(caret_x, 300), Color("#ffffff"), 1.8)
	var labels := ["НОВАЯ ЭКСПЕДИЦИЯ", "ПРОДОЛЖИТЬ", "УПРАВЛЕНИЕ", "ВЫЙТИ"]
	for i in range(4):
		menu_button(Rect2(115, 338 + float(i) * 62.0, 415, 48), labels[i], i == menu_choice, i == 1 and not has_save)
	draw_line(Vector2(110, 610), Vector2(545, 610), alpha(Color("#34465c"), 0.5), 1.0)
	draw_ui_text(Vector2(110, 634), "ПРОЦЕДУРНАЯ ГЕОЛОГИЯ  ·  БЕСКОНЕЧНЫЕ СЕМЕНА", 9, 450, HORIZONTAL_ALIGNMENT_LEFT, Color("#f0f4f8"))
	draw_ui_text(Vector2(110, 654), VERSION_LABEL, 11, 220, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	draw_ui_text(Vector2(820, 660), "F11 / ALT+ENTER — ПОЛНЫЙ ЭКРАН", 11, 380, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)


func draw_pause() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), alpha(Color("#07101a"), 0.50))
	draw_rect(Rect2(405, 165, 470, 410), Color("#dce7f0", 0.95), false, 1.6)
	draw_ui_text(Vector2(530, 232), "ЭКСПЕДИЦИЯ НА ПАУЗЕ", 23, 280, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	var labels := ["ПРОДОЛЖИТЬ", "НОВАЯ ДОЛИНА", "УПРАВЛЕНИЕ", "В ГЛАВНОЕ МЕНЮ"]
	for i in range(4):
		menu_button(Rect2(450, 267 + float(i) * 62.0, 380, 50), labels[i], i == menu_choice)


func draw_ending() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), alpha(Color("#07101a"), 0.58))
	draw_rect(Rect2(320, 160, 640, 430), Color("#dce7f0", 0.95), false, 1.6)
	draw_circle(Vector2(640, 282), 74, alpha(Color("#39dacc"), 0.12))
	draw_arc(Vector2(640, 282), 55 + sin(anim * 2.0) * 4, 0, TAU, 64, Color("#6de9d9"), 3)
	draw_colored_polygon(PackedVector2Array([
		Vector2(640, 210), Vector2(681, 274), Vector2(663, 339),
		Vector2(640, 357), Vector2(617, 339), Vector2(599, 274)
	]), Color("#72e5d6"))
	draw_ui_text(Vector2(448, 395), "СЕРДЦЕ ДОЛИНЫ ПРОБУЖДЕНО", 22, 400, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	draw_ui_text(Vector2(430, 425), "Восемь реликтов найдены. Тайна глубин раскрыта.", 14, 430, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	menu_button(Rect2(450, 450, 380, 50), "НОВАЯ ЭКСПЕДИЦИЯ", menu_choice == 0)
	menu_button(Rect2(450, 514, 380, 50), "В ГЛАВНОЕ МЕНЮ", menu_choice == 1)


func draw_help() -> void:
	if menu_back == "title":
		draw_title_backdrop()
	else:
		draw_rect(Rect2(Vector2.ZERO, VIEW), alpha(Color("#07101a"), 0.46))
	draw_rect(Rect2(300, 100, 680, 525), Color("#dce7f0", 0.95), false, 1.6)
	draw_rect(Rect2(316, 116, 3, 490), Color("#d8e6f0"))
	draw_ui_text(Vector2(390, 164), "УПРАВЛЕНИЕ И ПРАВИЛА", 24, 520, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	var controls := [
		["A / D или стрелки", "Ходить влево и вправо"],
		["Пробел", "Прыгать через уступы"],
		["Левая кнопка мыши", "Выработать пласт перед персонажем"],
		["E", "Добыть пласт по направлению взгляда"],
		["F", "Исследовать открытую аномалию"],
		["T / U", "Торговля / улучшение бура"],
		["C", "Поговорить с жителем"],
		["Правая кнопка мыши", "Автоматическое движение отключено"],
		["F11 / Alt+Enter", "Полноэкранный режим / окно"],
		["F5 / F1 / ESC", "Сохранить / новая долина / пауза"]
	]
	for i in range(controls.size()):
		var y := 207.0 + float(i) * 32.0
		draw_ui_text(Vector2(365, y), controls[i][0], 12, 205, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
		draw_ui_text(Vector2(590, y), controls[i][1], 12, 340, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	menu_button(Rect2(455, 562, 370, 48), "НАЗАД", true)


func menu_button(rect: Rect2, label: String, selected: bool, disabled: bool = false) -> void:
	# No opaque fill; the thin blue-grey frame is the only button decoration.
	var edge_color := Color("#24364c", 0.98 if selected else 0.74)
	draw_rect(rect, edge_color, false, 1.6 if selected else 1.0)
	if selected:
		draw_rect(rect.grow(-3.0), Color("#ffffff", 0.70), false, 1.0)
		draw_line(rect.position + Vector2(8.0, 4.0), rect.position + Vector2(rect.size.x - 8.0, 4.0), Color("#ffffff", 0.9), 1.0)
	var text_color := Color("#c8d4df") if disabled else Color.WHITE
	draw_ui_text(rect.position + Vector2(20.0, rect.size.y * 0.66), label, 14, rect.size.x - 38.0, HORIZONTAL_ALIGNMENT_LEFT, text_color)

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
	cfg.set_value("game", "clock_length", DAY_LENGTH)
	cfg.set_value("game", "contract_type", contract_type)
	cfg.set_value("game", "contract_goal", contract_goal)
	cfg.set_value("game", "contract_progress", contract_progress)
	cfg.set_value("game", "contract_reward", contract_reward)
	cfg.set_value("game", "dug_faces", dug_faces)
	cfg.set_value("game", "deepest", deepest)
	cfg.set_value("player", "position", player)
	var mined_faces := PackedInt32Array()
	for i in range(faces.size()):
		if faces[i]["mined"]:
			mined_faces.append(i)
	cfg.set_value("world", "mined_faces", mined_faces)
	var found := PackedInt32Array()
	for i in range(anomalies.size()):
		if anomalies[i]["discovered"]:
			found.append(i)
	cfg.set_value("world", "found_anomalies", found)
	cfg.set_value("world", "revealed_fog_cells", fog_revealed)
	var err := cfg.save(SAVE_PATH)
	if err == OK:
		has_save = true
		fog_discovery_dirty = false
		fog_autosave_timer = 0.0
	else:
		notice = "Не удалось записать сохранение (код %d)." % err
	queue_redraw()

func load_game() -> bool:
	var cfg := ConfigFile.new()
	var legacy_format := false
	var load_error := cfg.load(SAVE_PATH)
	if load_error != OK:
		load_error = cfg.load(LEGACY_SAVE_PATH)
		if load_error != OK:
			return false
		legacy_format = true
	var saved_seed := int(cfg.get_value("game", "seed", -1))
	if saved_seed < 0:
		return false
	new_world(saved_seed)
	var saved_fog: PackedByteArray = cfg.get_value("world", "revealed_fog_cells", PackedByteArray())
	if saved_fog.size() == FOG_COLS * FOG_ROWS:
		fog_revealed = saved_fog.duplicate()
	elif saved_fog.size() == 86 * 38:
		# Migrate former coarse 96px discoveries into soft circular patches.
		for old_row in range(38):
			for old_col in range(86):
				if saved_fog[old_row * 86 + old_col] == 0:
					continue
				var center := Vector2((float(old_col) + 0.5) * 96.0, (float(old_row) + 0.5) * 96.0)
				var min_x := clampi(int(floor((center.x - 70.0) / FOG_PIXEL_WORLD)), 0, FOG_COLS - 1)
				var max_x := clampi(int(ceil((center.x + 70.0) / FOG_PIXEL_WORLD)), 0, FOG_COLS - 1)
				var min_y := clampi(int(floor((center.y - 70.0) / FOG_PIXEL_WORLD)), 0, FOG_ROWS - 1)
				var max_y := clampi(int(ceil((center.y + 70.0) / FOG_PIXEL_WORLD)), 0, FOG_ROWS - 1)
				for fy in range(min_y, max_y + 1):
					for fx in range(min_x, max_x + 1):
						var sample := Vector2((float(fx) + 0.5) * FOG_PIXEL_WORLD, (float(fy) + 0.5) * FOG_PIXEL_WORLD)
						var d := sample.distance_to(center)
						if d < 70.0:
							fog_revealed[fog_cell_id(fx, fy)] = int(round(255.0 * (1.0 - smooth_curve(d / 70.0))))
	restore_fog_texture()
	if legacy_format:
		# Older saves removed vertices and their incident faces. Rebuild the old
		# excavation as grey, passable faces while keeping the new mesh intact.
		var old_removed_points: PackedInt32Array = cfg.get_value("world", "removed_points", PackedInt32Array())
		for point_id in old_removed_points:
			if point_id >= 0 and point_id < point_faces.size():
				mark_point_geometry_mined(point_id)
	else:
		var mined_faces: PackedInt32Array = cfg.get_value("world", "mined_faces", PackedInt32Array())
		for face_id in mined_faces:
			if face_id >= 0 and face_id < faces.size():
				var face: Dictionary = faces[face_id]
				face["mined"] = true
				faces[face_id] = face
				mark_render_chunk_dirty(face_id)
	rebuild_dirty_render_chunks()
	# Exposed anomaly state can be reconstructed from excavated anomaly faces.
	for i in range(anomalies.size()):
		var anomaly_face: int = anomalies[i]["face_id"]
		if anomaly_face >= 0 and anomaly_face < faces.size() and faces[anomaly_face]["mined"]:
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
	var saved_clock_length := maxf(1.0, float(cfg.get_value("game", "clock_length", 100.0)))
	day_clock = float(cfg.get_value("game", "day_clock", 0.0)) * DAY_LENGTH / saved_clock_length
	update_sky_gradient()
	contract_type = String(cfg.get_value("game", "contract_type", "ore"))
	contract_goal = int(cfg.get_value("game", "contract_goal", 6))
	contract_progress = int(cfg.get_value("game", "contract_progress", 0))
	contract_reward = int(cfg.get_value("game", "contract_reward", 55))
	dug_faces = int(cfg.get_value("game", "dug_faces", 0))
	deepest = float(cfg.get_value("game", "deepest", 0.0))
	player = cfg.get_value("player", "position", player)
	update_camera()
	if legacy_format:
		notice = "Старая экспедиция преобразована · шахты сохранены."
		save_game()
	else:
		notice = "Экспедиция загружена · выработано граней: %d." % dug_faces
	return true

