extends Node2D
## TERAVEN — original procedural 2D triangular terrain prototype.
## All visuals and procedural sounds are generated in code; no third-party assets.

const WORLD_W := 1120.0
const WORLD_H := 520.0
const TRI_SIZE := 42.0
const NAME_POOL := ["Ari", "Mira", "Tomas", "Edda", "Niko", "Lena", "Oren", "Vera", "Soren", "Ilya", "Kira", "Marek", "Dalia", "Runa", "Finn", "Alma", "Theo", "Juno", "Boris", "Elin"]
const TERRAIN_COLORS := [Color("#496b52"), Color("#65815a"), Color("#a18a62"), Color("#7d887d"), Color("#6a7f91"), Color("#b39a79"), Color("#506b69"), Color("#887b9a")]

var rng := RandomNumberGenerator.new()
var terrain := []
var resources := []
var settlements := []
var anomalies := []
var oil_count := 0
var ore_count := 0
var credits := 0
var seed_value := 0
var selected_message := "Нажми на залежь, чтобы добыть ресурс."
var hud_font_size := 18
var audio_player: AudioStreamPlayer
var sound_playing := false

func _ready() -> void:
	generate_world()
	make_audio()
	queue_redraw()

func generate_world() -> void:
	rng.randomize()
	seed_value = rng.randi()
	rng.seed = seed_value
	terrain.clear()
	resources.clear()
	settlements.clear()
	anomalies.clear()
	oil_count = 0
	ore_count = 0
	credits = 0
	# Triangular tessellation with gently rolling height; mountain border keeps
	# settlements and resource sites inside a naturally enclosed basin.
	var cols := int(WORLD_W / TRI_SIZE)
	var rows := int(WORLD_H / TRI_SIZE)
	for y in range(rows):
		for x in range(cols):
			var px := 70.0 + x * TRI_SIZE
			var py := 125.0 + y * TRI_SIZE
			var wobble := rng.randf_range(-8.0, 8.0)
			var a := Vector2(px + wobble, py + rng.randf_range(-6.0, 6.0))
			var b := Vector2(px + TRI_SIZE, py + rng.randf_range(-6.0, 6.0))
			var c := Vector2(px + TRI_SIZE * 0.5, py + TRI_SIZE + rng.randf_range(-7.0, 7.0))
			var center := (a + b + c) / 3.0
			var edge := min(min(center.x - 70.0, WORLD_W + 70.0 - center.x), min(center.y - 125.0, WORLD_H + 125.0 - center.y))
			var mountain := edge < 45.0 or rng.randf() < 0.055
			var color: Color = TERRAIN_COLORS[rng.randi_range(0, TERRAIN_COLORS.size() - 1)]
			if mountain:
				color = Color("#353d49") if rng.randf() < 0.6 else Color("#5b6570")
			terrain.append({"points": PackedVector2Array([a, b, c]), "color": color, "mountain": mountain, "center": center})
	# Resource clusters and oil pockets, avoiding mountain zones.
	for i in range(52):
		var p := Vector2(rng.randf_range(120, WORLD_W), rng.randf_range(160, WORLD_H + 80))
		if not near_mountain(p):
			resources.append({"pos": p, "type": "oil" if rng.randf() < 0.29 else "ore", "amount": rng.randi_range(2, 8), "active": true})
	for i in range(7):
		var p := Vector2(rng.randf_range(150, WORLD_W - 60), rng.randf_range(180, WORLD_H + 30))
		if not near_mountain(p):
			anomalies.append({"pos": p, "kind": rng.randi_range(0, 2), "phase": rng.randf_range(0, TAU)})
	# 2–5 small settlements, each with a few houses and named inhabitants.
	for s in range(rng.randi_range(2, 5)):
		var center := Vector2(rng.randf_range(180, WORLD_W - 100), rng.randf_range(190, WORLD_H + 35))
		if near_mountain(center):
			center.y = clampf(center.y, 205, WORLD_H + 40)
		var people := []
		for j in range(rng.randi_range(2, 5)):
			people.append(NAME_POOL[rng.randi_range(0, NAME_POOL.size() - 1)])
		var houses := rng.randi_range(2, 5)
		settlements.append({"pos": center, "houses": houses, "people": people, "name": ["Mosswell", "Amber Hollow", "Quiet Ridge", "Ferncross", "Lowhaven", "Duskfield"][rng.randi_range(0, 5)]})
	selected_message = "Мир создан · seed %d · кликай по руде и нефти" % seed_value

func near_mountain(p: Vector2) -> bool:
	for t in terrain:
		if t.mountain and t.center.distance_to(p) < 55.0:
			return true
	return false

func _draw() -> void:
	# Header and paper-like backdrop.
	draw_rect(Rect2(0, 0, 1280, 720), Color("#17212a"))
	draw_rect(Rect2(40, 100, 1200, 590), Color("#27353b"))
	for t in terrain:
		draw_colored_polygon(t.points, t.color)
		draw_polyline(PackedVector2Array([t.points[0], t.points[1], t.points[2], t.points[0]]), Color("#263b38"), 1.1)
		if t.mountain:
			draw_line(t.points[0], t.points[2], Color("#85909b").with_alpha(0.5), 2.0)
	# Atmospheric anomalies: rings, glowing shards and drifting-looking dots.
	for a in anomalies:
		var p: Vector2 = a.pos
		var phase: float = a.phase + Time.get_ticks_msec() / 1200.0
		var col := [Color("#73e5d4"), Color("#b58cff"), Color("#e8cb73")][a.kind]
		draw_circle(p, 18 + sin(phase) * 3, col.with_alpha(0.10))
		draw_arc(p, 22 + sin(phase) * 4, 0, TAU, 48, col.with_alpha(0.65), 2.0)
		for k in range(5):
			var q := p + Vector2(cos(phase + k * TAU / 5), sin(phase + k * TAU / 5)) * (30 + sin(phase * 2 + k) * 5)
			draw_circle(q, 2.2, col)
	# Settlements with tiny houses and villagers.
	for s in settlements:
		var p: Vector2 = s.pos
		draw_circle(p, 24, Color("#24332c").with_alpha(0.45))
		for h in range(s.houses):
			var hp := p + Vector2((h % 3) * 17 - 16, int(h / 3) * 17 - 7)
			draw_rect(Rect2(hp, Vector2(12, 10)), Color("#e0c49a"))
			draw_colored_polygon(PackedVector2Array([hp + Vector2(-2, 1), hp + Vector2(6, -7), hp + Vector2(14, 1)]), Color("#a75e4c"))
		for n in range(s.people.size()):
			var vp := p + Vector2(-13 + n * 7, 27)
			draw_circle(vp, 3.2, Color("#f1d5a5"))
			draw_line(vp, vp + Vector2(0, 6), Color("#354c68"), 2)
		draw_string(ThemeDB.fallback_font, p + Vector2(-28, -34), s.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#fff0cf"))
	# Resource markers.
	for r in resources:
		if not r.active:
			continue
		var p: Vector2 = r.pos
		if r.type == "oil":
			draw_circle(p, 8, Color("#24232d"))
			draw_circle(p, 4, Color("#b0a5d7"))
			draw_arc(p, 11, 0, TAU, 20, Color("#8177a8"), 1.5)
		else:
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 1), p + Vector2(3, 8), p + Vector2(-6, 5), p + Vector2(-8, -2)]), Color("#d4c7a2"))
			draw_line(p + Vector2(-3, 1), p + Vector2(3, -2), Color("#8d9b9d"), 2)
	# HUD
	draw_rect(Rect2(0, 0, 1280, 88), Color("#111a21"))
	draw_string(ThemeDB.fallback_font, Vector2(42, 42), "TERAVEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("#d8e6d1"))
	draw_string(ThemeDB.fallback_font, Vector2(42, 67), "TRIANGULAR WORLD / FIELD SURVEY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#829a91"))
	draw_string(ThemeDB.fallback_font, Vector2(870, 37), "ORE  %03d     OIL  %03d     CREDITS  %03d" % [ore_count, oil_count, credits], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("#e3d2b0"))
	draw_string(ThemeDB.fallback_font, Vector2(870, 63), "F1 — NEW WORLD     CLICK — EXTRACT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#91b9b1"))
	draw_rect(Rect2(42, 650, 1196, 30), Color("#111a21").with_alpha(0.82))
	draw_string(ThemeDB.fallback_font, Vector2(54, 670), selected_message, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#d2ded2"))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		generate_world()
		play_tone(520.0)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p := event.position
		for r in resources:
			if r.active and p.distance_to(r.pos) < 18:
				r.amount -= 1
				credits += 5
				if r.type == "oil":
					oil_count += 1
					selected_message = "Нефть добыта! +5 кредитов · осталось в залежи: %d" % r.amount
					play_tone(220.0)
				else:
				ore_count += 1
				selected_message = "Минерал добыт! +5 кредитов · осталось в залежи: %d" % r.amount
				play_tone(660.0)
				if r.amount <= 0:
					r.active = false
					selected_message = "Залежь исчерпана. Исследуй другие участки."
				queue_redraw()
				return
		for a in anomalies:
			if p.distance_to(a.pos) < 35:
				selected_message = "Аномалия сканируется… энергия нестабильна."
				play_tone(880.0)
				queue_redraw()
				return

func make_audio() -> void:
	audio_player = AudioStreamPlayer.new()
	add_child(audio_player)

func play_tone(freq: float) -> void:
	# Small original procedural chime. AudioStreamGenerator avoids external audio assets.
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050
	stream.buffer_length = 0.16
	audio_player.stream = stream
	audio_player.play()
	var playback = audio_player.get_stream_playback()
	if playback is AudioStreamGeneratorPlayback:
		for i in range(2500):
			var t := float(i) / 22050.0
			var envelope := exp(-t * 18.0)
			var sample := sin(TAU * freq * t) * envelope * 0.18
			playback.push_frame(Vector2(sample, sample))
