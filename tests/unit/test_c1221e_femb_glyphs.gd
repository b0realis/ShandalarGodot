extends GutTest
## THE HUNDRED GLYPHS (campaign 2026-12-21, femb; the owner: "100 different
## pictures", style C, "the glyph becomes colored in that mana"): a hundred
## different motifs, each named once, each drawn by code at the size it is
## shown (20, 28 and 64 pixels) in the color chosen, on a dark neutral round
## ground with a thin gold rim — never a colored disc with a dark glyph,
## which is how a mana symbol is made. The same picture every time; no
## screen named.

const SIZES: Array[int] = [20, 28, 64]
const COLORS: Array[String] = ["W", "U", "B", "R", "G"]


func test_a_hundred_glyphs_each_named_once() -> void:
	assert_eq(EmblemArt.COUNT, 100)
	assert_eq(EmblemArt.GLYPHS.size(), 100)
	var ids := {}
	var words := {}
	for i in EmblemArt.GLYPHS.size():
		var id := String(EmblemArt.GLYPHS[i][0])
		var word := String(EmblemArt.GLYPHS[i][1])
		assert_false(ids.has(id), "%s once" % id)
		assert_false(words.has(word.to_lower()), "%s once" % word)
		ids[id] = true
		words[word.to_lower()] = true
		assert_eq(PlayerProfiles.clean_mark(id), id, "%s is a mark the players file keeps" % id)
		assert_true(EmblemArt.has(id))
		assert_eq(EmblemArt.position_of(id), i + 1, "the first glyph is 1")
		assert_eq(EmblemArt.mark_at(i + 1), id)
		assert_eq(EmblemArt.words_of(id), word)
		assert_ne(word, "")
	assert_eq(EmblemArt.mark_at(0), "", "0: no glyph, the mana symbol")
	assert_eq(EmblemArt.position_of(""), 0)
	assert_eq(EmblemArt.position_of("no_such_glyph"), 0)
	assert_false(EmblemArt.has("no_such_glyph"))
	assert_false(EmblemArt.has(""))
	assert_eq(EmblemArt.mark_at(101), "")
	assert_eq(EmblemArt.mark_at(-1), "")


## The glyph's own pixels: those near the ink of [param color].
func _inked(img: Image, color: String) -> int:
	var lit: Color = EmblemArt.INKS[color][0]
	var dark: Color = EmblemArt.INKS[color][1]
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.9: continue
			var near := minf(_distance(c, lit), _distance(c, dark))
			var t := clampf((c.v - dark.v) / maxf(0.01, lit.v - dark.v), 0.0, 1.0)
			near = minf(near, _distance(c, dark.lerp(lit, t)))
			if near < 0.12: n += 1
	return n


## The pixels clearly lighter than the ground: the glyph, whatever its
## edges' blend.
func _lit(img: Image) -> int:
	var ground := (EmblemArt.GROUND[0] as Color).get_luminance()
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var inside := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(img.get_width(), img.get_height()) / 2.0) \
				< img.get_width() * EmblemArt.DISC - 1.0
			if inside and c.get_luminance() >= ground + 0.25: n += 1
	return n


static func _distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func test_each_glyph_draws_at_twenty_twenty_eight_and_sixty_four() -> void:
	for entry in EmblemArt.GLYPHS:
		var id := String(entry[0])
		for px in SIZES:
			var img := EmblemArt.image(id, "W", px)
			assert_eq(img.get_size(), Vector2i(px, px), "%s at %d" % [id, px])
			assert_eq(img.get_pixel(0, 0).a, 0.0, "%s at %d: round, the corner clear" % [id, px])
			var middle := img.get_pixel(px / 2, px / 2)
			assert_eq(middle.a, 1.0, "%s at %d: solid in the middle" % [id, px])
			var shown := _lit(img)
			# At least a twentieth of the picture stands clear of the ground.
			assert_gte(shown, int(px * px * 0.05), "%s at %d: the glyph shows (%d pixels)" % [id, px, shown])


func test_the_hundred_are_different_pictures() -> void:
	var looks: Array[PackedFloat32Array] = []
	for entry in EmblemArt.GLYPHS:
		var img := EmblemArt.image(String(entry[0]), "W", 28)
		var look := PackedFloat32Array()
		look.resize(28 * 28)
		for y in 28:
			for x in 28: look[y * 28 + x] = img.get_pixel(x, y).get_luminance()
		looks.append(look)
	var least := 1 << 30
	var pair := ""
	var pairs: Array = []
	for i in looks.size():
		for j in range(i + 1, looks.size()):
			var apart := 0
			for k in looks[i].size():
				if absf(looks[i][k] - looks[j][k]) > 0.3: apart += 1
			pairs.append([apart, "%s / %s" % [EmblemArt.GLYPHS[i][0], EmblemArt.GLYPHS[j][0]]])
			if apart < least:
				least = apart
				pair = "%s / %s" % [EmblemArt.GLYPHS[i][0], EmblemArt.GLYPHS[j][0]]
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	print("femb: the closest pairs at 28 px: %s" % [pairs.slice(0, 6)])
	# 30: an eighth of the glyph's own box (16 x 16 pixels at 28). Clearly
	# different pictures of the same mass measured 33 to 36 (a cauldron and
	# an apple, a turtle and a sheaf of wheat, 2026-12-21); the measure counts
	# shape, not color — one glyph in two colors counts none (below).
	var white := EmblemArt.image("owl", "W", 28)
	var blue := EmblemArt.image("owl", "U", 28)
	var same := 0
	for y in 28:
		for x in 28:
			if absf(white.get_pixel(x, y).get_luminance() - blue.get_pixel(x, y).get_luminance()) > 0.3: same += 1
	assert_lt(same, 10, "the same glyph in another color is the same picture to this measure (%d)" % same)
	assert_gte(least, 30, "every two glyphs differ in at least 30 of 784 pixels at 28 px (closest: %s)" % pair)


func test_the_glyph_wears_the_color_chosen() -> void:
	for color in COLORS:
		var img := EmblemArt.image("owl", color, 64)
		assert_gte(_inked(img, color), 300, "an owl in %s" % color)
		for other in COLORS:
			if other == color: continue
			assert_lt(_inked(img, other), _inked(img, color), "%s is not drawn in %s" % [color, other])


func test_the_ground_is_dark_and_neutral_with_a_gold_rim() -> void:
	# A mana symbol is a disc of its color with a dark glyph; an emblem is a
	# glyph of its color on a dark neutral ground: never the other way.
	for color in COLORS:
		var img := EmblemArt.image("key", color, 64)
		var ground := img.get_pixel(32, 7)   # inside the rim, above the key
		assert_lt(ground.v, 0.35, "%s: a dark ground" % color)
		assert_lt(ground.s, 0.35, "%s: a neutral ground" % color)
		var rim := img.get_pixel(32, 2)
		assert_gt(rim.r, rim.b + 0.15, "%s: a gold rim" % color)


func test_drawn_the_same_every_time_and_kept() -> void:
	for id in ["tower", "kraken", "hedgehog"]:
		assert_eq(EmblemArt.image(id, "R", 28).get_data(), EmblemArt.image(id, "R", 28).get_data(), id)
	var kept := EmblemArt.texture("owl", "U", 24)
	assert_same(EmblemArt.texture("owl", "U", 24), kept, "the texture is kept")
	assert_eq(kept.get_size(), Vector2(24, 24))
	assert_ne(EmblemArt.texture("owl", "G", 24), kept, "another color, another picture")


func test_the_art_names_no_screen() -> void:
	# The title compiles the players' pieces (hwhole-1); the art they draw
	# must not pull a screen in with it.
	var screens := ["SgDuelView", "SgLobby", "WorldScreen", "GauntletScreen", "MatchScreen", "PastGamesScreen",
		"DuelScreen", "SetupScreen", "MainScreen", "PlayersWindow"]
	var source := FileAccess.get_file_as_string("res://game/profiles/emblem_art.gd")
	assert_ne(source, "")
	for screen in screens:
		assert_false(RegEx.create_from_string("\\b%s\\b" % screen).search(source) != null, "names %s" % screen)
